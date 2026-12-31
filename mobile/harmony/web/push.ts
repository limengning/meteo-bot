import { botAccessRequestIdOfNotice } from '../../../src/shared/bots/access/bot-access-request'
import { BRIDGE_MAX_ROUTE_PARAM_CHARS } from '../../src/mobile-web-shell/bridge/protocol/bridge-caps'
import { getNotificationNavigationTarget } from '../../src/notifications/navigation/notification-routing'
import { deriveHostFingerprint } from '../../src/notifications/payload-identity/push-host-fingerprint'
import { readOrcaPushPayload } from '../../src/notifications/payload-identity/push-payload'
import {
  DEFAULT_NOTIFICATION_DELIVERY,
  notificationPreferencesFilter
} from '../../src/notifications/delivery-policy/notification-delivery-preferences'
import {
  pushRouteRegister,
  sendUnregister
} from '../../src/notifications/push-registration/mobile-push-registration-operations'
import type { RpcClient } from '../../src/transport/rpc/rpc-client-contract'
import { waitForRpcClientReconnected } from '../../src/transport/rpc/rpc-client-reconnect-wait'
import type { Computer } from './pairing'
import { openConnection } from './connection'
import { native } from './native'
import { computerNamespace, computerStorageKey } from './device-state'
import { phoneAccount } from './account'

const REQUEST_TIMEOUT_MS = 5_000
const DIAL_TIMEOUT_MS = 8_000
const chains = new Map<string, Promise<boolean>>()

const preferenceKey = (computer: Computer) =>
  computerStorageKey(computer, `orca:harmony-push:${computer.id}`)
const registrationKey = (computer: Computer) =>
  computerStorageKey(computer, `orca:harmony-push-registration:${computer.id}`)
const preference = (computer: Computer) => localStorage.getItem(preferenceKey(computer))

export function pushOptedIn(computer: Computer): boolean {
  return preference(computer) === 'on'
}

function enqueue(id: string, operation: () => Promise<boolean>): Promise<boolean> {
  const pending = (chains.get(id) ?? Promise.resolve()).then(operation).catch(() => false)
  chains.set(id, pending)
  void pending.then(() => {
    if (chains.get(id) === pending) {
      chains.delete(id)
    }
  })
  return pending
}

function readToken(ask = false): Promise<string> {
  let timer: ReturnType<typeof setTimeout>
  return Promise.race([
    native('push.token', ask ? 'enable' : ''),
    new Promise<string>((_, reject) => {
      timer = setTimeout(
        () => reject(new Error('Push token unavailable')),
        ask ? 30_000 : DIAL_TIMEOUT_MS
      )
    })
  ]).finally(() => clearTimeout(timer))
}

async function reconcile(
  computer: Computer,
  client: RpcClient,
  isCurrent: () => boolean,
  token?: string
): Promise<boolean> {
  const intent = preference(computer)
  if (!intent || !isCurrent()) {
    return false
  }
  const currentToken = intent === 'on' ? (token ?? (await readToken())) : ''
  if (!isCurrent() || preference(computer) !== intent) {
    return false
  }
  if (!currentToken) {
    const removed = await sendUnregister(client, REQUEST_TIMEOUT_MS)
    if (removed && preference(computer) === intent) {
      localStorage.removeItem(registrationKey(computer))
      if (intent === 'off') {
        localStorage.removeItem(preferenceKey(computer))
      }
    }
    return removed
  }
  const reply = await pushRouteRegister.request(
    client,
    {
      platform: 'harmony',
      token: currentToken,
      filter: notificationPreferencesFilter(DEFAULT_NOTIFICATION_DELIVERY, false)
    },
    { timeoutMs: REQUEST_TIMEOUT_MS, failWhenDisconnected: true }
  )
  const registered = pushRouteRegister.interpret(reply)
  const result = registered.accepted ? registered.value : null
  if (
    !result?.registered ||
    !result.registrationId ||
    preference(computer) !== intent ||
    !isCurrent()
  ) {
    return false
  }
  localStorage.setItem(registrationKey(computer), result.registrationId)
  return true
}

export function renewPush(
  computer: Computer,
  client: RpcClient,
  isCurrent: () => boolean
): Promise<boolean> {
  const id = computerNamespace(computer)
  if (!preference(computer) || chains.has(id)) {
    return Promise.resolve(false)
  }
  return enqueue(id, () => reconcile(computer, client, isCurrent))
}

export async function changePush(
  computer: Computer,
  enabled: boolean
): Promise<'done' | 'pending' | 'unavailable'> {
  const isCurrent = () => !computer.openedBy || phoneAccount.signInKey() === computer.openedBy
  const token = enabled ? await readToken(true).catch(() => '') : ''
  if (!isCurrent() || (enabled && !token)) {
    return 'unavailable'
  }
  localStorage.setItem(preferenceKey(computer), enabled ? 'on' : 'off')
  if (!enabled) {
    localStorage.removeItem(registrationKey(computer))
  }
  const updated = await enqueue(computerNamespace(computer), async () => {
    const isVisible = () => !document.hidden && isCurrent()
    if (!isVisible()) {
      return false
    }
    const connection = openConnection(computer, isVisible, () => {})
    try {
      return (
        (await waitForRpcClientReconnected(connection.client, DIAL_TIMEOUT_MS)) &&
        (await reconcile(computer, connection.client, isVisible, token))
      )
    } finally {
      connection.close()
    }
  })
  return updated ? 'done' : 'pending'
}

export async function forgetPush(computer: Computer): Promise<void> {
  if (preference(computer)) {
    await changePush(computer, false)
    localStorage.removeItem(preferenceKey(computer))
  }
}

export function readPushTarget(
  raw: string,
  computers: readonly Computer[]
): { computer: Computer; href?: string } | null {
  if (!raw) {
    return null
  }
  const data = JSON.parse(raw)
  const payload = readOrcaPushPayload(data)
  const registration = data?.registrationId
  if (!payload || payload.kind === 'dismiss' || typeof registration !== 'string' || !registration) {
    return null
  }
  const computer = computers.find(
    (entry) =>
      pushOptedIn(entry) &&
      localStorage.getItem(registrationKey(entry)) === registration &&
      deriveHostFingerprint(entry.publicKeyB64) === payload.hostFingerprint
  )
  if (!computer) {
    return null
  }
  const target = getNotificationNavigationTarget({
    ...payload,
    hostId: computer.id,
    accessRequestId: botAccessRequestIdOfNotice(payload.notificationId)
  })?.sessionTarget
  if (!target) {
    return { computer }
  }
  const params = new URLSearchParams(target.params)
  const path = target.name.replace(/\[([a-zA-Z]+)\]/g, (_, key: string) => {
    const value = params.get(key) ?? ''
    params.delete(key)
    return encodeURIComponent(value)
  })
  const query = params.toString()
  const href = `/h/${path}${query ? `?${query}` : ''}`
  return href.length <= BRIDGE_MAX_ROUTE_PARAM_CHARS ? { computer, href } : { computer }
}
