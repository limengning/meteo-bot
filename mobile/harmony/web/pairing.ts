import { z } from 'zod'
import { isTailscaleEndpoint } from '../../../src/shared/remote-runtime/remote-runtime-tailscale-hint'
import {
  forgetHostInstallation,
  recordHostInstallation,
  setHostReachesOffLan
} from '../../src/host-descriptors/direct-pairing-installations'
import { parsePairingCode } from '../../src/pairing/pairing'
import { assertMobilePairingOffer } from '../../src/pairing/mobile-pairing-offer-scope'
import {
  PairingCodeRejectedError,
  racePairingCandidates
} from '../../src/pairing/pairing-candidate-race'
import type { PairingCandidate } from '../../src/pairing/pairing-candidate-race'
import { exchangePairingTicket } from '../../src/pairing/pairing-ticket-exchange'
import { createPairingStageDeadline } from '../../src/pairing/pairing-stage-deadline'
import { pairedPeerFingerprint } from '../../src/transport/encryption/paired-peer-fingerprint'
import { connect } from '../../src/transport/rpc/direct-rpc-connect'
import { evaluateCompat } from '../../src/transport/connection/protocol-compat'
import type { HostStatusReply } from '../../src/transport/hosts/host-status-reply-schema'
import {
  PAIRING_OFFER_VERSION,
  PairingOfferSchema,
  type PairingOffer
} from '../../../src/shared/remote-runtime/pairing/mobile-relay-pairing-offer'
import { connectMobileRelayForPairing } from '../../src/pairing/mobile-relay-physical-client'
import {
  createPendingRelay,
  PendingRelaySchema,
  provisionRelayState,
  SavedRelayStateSchema,
  type PendingRelay,
  type SavedRelayState
} from './relay-host'
import { native } from './native'
import { phoneAccount, sendAccountPass } from './account'
import {
  accountScope,
  accountStoragePrefix,
  computerNamespace,
  computerStorageKey
} from './device-state'
import { readPairingKeychainItem, writePairingKeychainItem } from './pairing-keychain'

export type Computer = Pick<PairingOffer, 'endpoint' | 'deviceToken' | 'publicKeyB64'> & {
  id: string
  relay?: PairingOffer['relay']
  relayState?: SavedRelayState
  pendingRelay?: PendingRelay
  openedBy?: string
}

const ComputerId = z.string().regex(/^[A-Za-z0-9_-]{43}$/)
const AccountPairings = z.record(ComputerId, z.string())
let pairingWrite = Promise.resolve()

const installationKey = (computer: Computer) =>
  computerStorageKey(computer, `orca:harmony-installation:${computer.id}`)

export function rememberInstallation(computer: Computer, status: HostStatusReply): void {
  const installation = status.hostDescriptor?.installationId
  if (installation && installation.length <= 256) {
    localStorage.setItem(installationKey(computer), installation)
  } else {
    localStorage.removeItem(installationKey(computer))
  }
  loadInstallation(computer)
}

function loadInstallation(computer: Computer): void {
  const scope = computerNamespace(computer)
  setHostReachesOffLan(scope, !!computer.relayState || isTailscaleEndpoint(computer.endpoint))
  recordHostInstallation(scope, localStorage.getItem(installationKey(computer)))
}

export function clearInstallation(computer: Computer): void {
  localStorage.removeItem(installationKey(computer))
  forgetHostInstallation(computerNamespace(computer))
}

function withPairings<Result>(work: () => Promise<Result>): Promise<Result> {
  const result = pairingWrite.then(work)
  pairingWrite = result.then(
    () => {},
    () => {}
  )
  return result
}

const accountKey = (scope: string) => `${accountStoragePrefix(scope)}pairings`

async function accountPairings(scope: string): Promise<Record<string, string>> {
  const saved = await readPairingKeychainItem(accountKey(scope))
  return saved ? AccountPairings.parse(JSON.parse(saved)) : {}
}

function parseSavedComputer(saved: string, openedBy?: string): Computer {
  const raw = JSON.parse(saved)
  if (raw.openedBy !== openedBy) {
    throw new Error('Saved pairing belongs to another account')
  }
  const computer = directComputer(PairingOfferSchema.parse(raw))
  if (!computer) {
    throw new Error('Invalid saved pairing')
  }
  const relayState = SavedRelayStateSchema.safeParse(raw.relayState)
  if (relayState.success) {
    return { ...computer, openedBy, relayState: relayState.data }
  }
  const pending = PendingRelaySchema.safeParse(raw.pendingRelay)
  return { ...computer, openedBy, ...(pending.success && { pendingRelay: pending.data }) }
}

function checkAccount(openedBy?: string): void {
  if (openedBy && phoneAccount.signInKey() !== openedBy) {
    throw new Error('Account changed')
  }
}

function parseComputerAt(id: string, value: string, openedBy?: string): Computer {
  const computer = parseSavedComputer(value, openedBy)
  if (computer.id !== id) {
    throw new Error('Saved pairing identity mismatch')
  }
  return computer
}

export function readSavedComputer(id: string, openedBy?: string): Promise<Computer | undefined> {
  return withPairings(async () => {
    checkAccount(openedBy)
    const saved = openedBy
      ? (await accountPairings(accountScope(openedBy)))[id]
      : await native('pairing.read', id)
    checkAccount(openedBy)
    return saved ? parseComputerAt(id, saved, openedBy) : undefined
  })
}

export function readSavedComputers(openedBy?: string): Promise<Computer[]> {
  return withPairings(async () => {
    checkAccount(openedBy)
    const scope = openedBy ? accountScope(openedBy) : undefined
    const computers: Computer[] = []
    if (scope) {
      for (const [id, value] of Object.entries(await accountPairings(scope))) {
        computers.push(parseComputerAt(id, value, openedBy))
      }
    } else {
      const ids = z.array(ComputerId).parse(JSON.parse(await native('pairing.list')))
      for (const id of ids) {
        const value = await native('pairing.read', id)
        if (value) {
          computers.push(parseComputerAt(id, value))
        }
      }
    }
    const legacy = await native(scope ? 'account.host.read' : 'pairing.legacy')
    checkAccount(openedBy)
    if (legacy) {
      if (!scope || JSON.parse(legacy).openedBy === openedBy) {
        const computer = parseSavedComputer(legacy, openedBy)
        if (!computers.some(({ id }) => id === computer.id)) {
          await writeComputer(computer)
          computers.push(computer)
        }
      }
      await native(scope ? 'account.host.forget' : 'pairing.legacy.remove')
    }
    checkAccount(openedBy)
    computers.forEach(loadInstallation)
    return computers
  })
}

export function forgetComputer(computer: Computer): Promise<void> {
  return withPairings(async () => {
    const { id, openedBy } = computer
    checkAccount(openedBy)
    if (openedBy) {
      const scope = accountScope(openedBy)
      const pairings = await accountPairings(scope)
      delete pairings[id]
      await writePairingKeychainItem(accountKey(scope), JSON.stringify(pairings))
    } else {
      await native('pairing.forget', id)
    }
    clearInstallation(computer)
  })
}

export function wipeAccountPairings(scope: string): Promise<void> {
  return withPairings(async () => {
    const prefix = accountStoragePrefix(scope)
    await native('store.wipeAccount', scope)
    for (const key of Object.keys(localStorage)) {
      if (key.startsWith(prefix)) {
        const id = key.startsWith(`${prefix}orca:harmony-installation:`) ? key.slice(-43) : null
        if (id) {
          forgetHostInstallation(`${scope}.${id}`)
        }
        localStorage.removeItem(key)
      }
    }
  })
}

async function writeComputer(computer: Computer): Promise<void> {
  const { id, endpoint, publicKeyB64, deviceToken, relayState, pendingRelay, openedBy } = computer
  checkAccount(openedBy)
  const value = JSON.stringify({
    v: PAIRING_OFFER_VERSION,
    scope: 'mobile',
    endpoint,
    publicKeyB64,
    deviceToken,
    relayState,
    pendingRelay,
    openedBy
  })
  if (openedBy) {
    const scope = accountScope(openedBy)
    const pairings = await accountPairings(scope)
    checkAccount(openedBy)
    await writePairingKeychainItem(accountKey(scope), JSON.stringify({ ...pairings, [id]: value }))
  } else {
    await native('pairing.save', JSON.stringify({ id, value }))
  }
}

export function saveComputer(computer: Computer): Promise<void> {
  return withPairings(() => writeComputer(computer))
}

export function parseCode(value: string): Computer | null {
  return directComputer(parsePairingCode(value))
}

export function directComputer(offer: PairingOffer | null): Computer | null {
  if (!offer) {
    return null
  }
  try {
    assertMobilePairingOffer(offer)
    const { endpoint, deviceToken, publicKeyB64, relay } = offer
    const id = pairedPeerFingerprint(publicKeyB64)
    const url = new URL(endpoint)
    if (
      !id ||
      !['ws:', 'wss:'].includes(url.protocol) ||
      url.username ||
      url.password ||
      url.pathname !== '/' ||
      url.search ||
      url.hash
    ) {
      return null
    }
    return { id, endpoint: url.href, deviceToken, publicKeyB64, relay }
  } catch {
    return null
  }
}

export function compatible(status: HostStatusReply | null): status is HostStatusReply {
  return (
    status !== null &&
    evaluateCompat({
      desktopProtocolVersion: status.protocolVersion,
      desktopMinCompatibleMobileVersion: status.minCompatibleMobileVersion
    }).kind === 'ok'
  )
}

export type ConnectionFailure = 'incompatible' | 'unreachable' | 'refused' | 'storage' | 'page'

export async function pair(
  computer: Computer,
  signal?: AbortSignal
): Promise<Computer | ConnectionFailure> {
  let attempt = 0
  while (attempt < 2) {
    attempt += 1
    const result = await pairOnce(computer, signal)
    if (result !== 'unreachable' || signal?.aborted || attempt === 2) {
      return result
    }
  }
  return 'unreachable'
}

async function pairOnce(
  computer: Computer,
  signal?: AbortSignal
): Promise<Computer | ConnectionFailure> {
  if (signal?.aborted) {
    return 'unreachable'
  }
  const candidates: PairingCandidate[] = computer.openedBy
    ? []
    : [
        {
          path: 'direct',
          client: connect(computer.endpoint, computer.deviceToken, computer.publicKeyB64)
        }
      ]
  if (computer.relay) {
    candidates.push({
      path: 'relay',
      client: connectMobileRelayForPairing({
        relay: computer.relay,
        deviceToken: computer.deviceToken,
        desktopPublicKeyB64: computer.publicKeyB64
      })
    })
  }
  const closeAll = () => {
    for (const candidate of candidates) {
      candidate.client.close()
    }
  }
  const deadline = createPairingStageDeadline(30000, closeAll)
  signal?.addEventListener('abort', closeAll)
  try {
    deadline.arm()
    const { client, status } = await racePairingCandidates(candidates)
    deadline.stop()
    if (!compatible(status)) {
      return 'incompatible'
    }
    const deviceToken = await exchangePairingTicket({
      client,
      status,
      ticket: computer.deviceToken,
      log: () => {}
    })
    const { id, endpoint, publicKeyB64, relay, openedBy } = computer
    if (signal?.aborted || (openedBy && phoneAccount.signInKey() !== openedBy)) {
      return 'unreachable'
    }
    if (openedBy) {
      await sendAccountPass(openedBy, (method, params) => client.sendRequest(method, params))
    }
    if (signal?.aborted || (openedBy && phoneAccount.signInKey() !== openedBy)) {
      return 'unreachable'
    }
    const pendingRelay = relay ? createPendingRelay(relay.relayHostId) : undefined
    const saved = { id, endpoint, publicKeyB64, deviceToken, openedBy, pendingRelay }
    if (!openedBy) {
      try {
        await saveComputer(saved)
      } catch {
        return 'storage'
      }
    }
    if (!pendingRelay) {
      return openedBy ? 'unreachable' : saved
    }
    try {
      const relayState = await provisionRelayState(client, pendingRelay)
      if (signal?.aborted) {
        return 'unreachable'
      }
      const ready = { id, endpoint, publicKeyB64, deviceToken, openedBy, relayState }
      try {
        await saveComputer(ready)
      } catch {
        return openedBy ? 'storage' : saved
      }
      return ready
    } catch {
      return openedBy ? 'unreachable' : saved
    }
  } catch (error) {
    return error instanceof PairingCodeRejectedError ? 'refused' : 'unreachable'
  } finally {
    signal?.removeEventListener('abort', closeAll)
    deadline.stop()
    closeAll()
  }
}
