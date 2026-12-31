import {
  storeParamsSchema,
  storeReadResultSchema,
  storeWriteResultSchema
} from '../../src/mobile-web-shell/bridge/native-capabilities/bridge-store-verb'
import { pairedPeerFingerprint } from '../../src/transport/encryption/paired-peer-fingerprint'
import { native, shellVerb } from './native'

export function accountScope(signIn: string): string {
  const scope = pairedPeerFingerprint(signIn)
  if (!scope) {
    throw new Error('Invalid account pairing identity')
  }
  return scope
}

export const accountStoragePrefix = (scope: string) => `imeteo:harmony-account:${scope}:`

export function computerNamespace(computer: { id: string; openedBy?: string }): string {
  return computer.openedBy ? `${accountScope(computer.openedBy)}.${computer.id}` : computer.id
}

export function computerStorageKey(computer: { openedBy?: string }, key: string): string {
  return computer.openedBy ? accountStoragePrefix(accountScope(computer.openedBy)) + key : key
}

export async function serveDeviceRows(host: string, raw: unknown): Promise<unknown> {
  const params = storeParamsSchema.parse(raw)
  try {
    const result = await shellVerb('store.rows', { host, ...params })
    return params.action === 'read'
      ? storeReadResultSchema.parse(result)
      : storeWriteResultSchema.parse(result)
  } catch {
    return params.action === 'read'
      ? { refusal: 'unavailable' }
      : { written: false, refusal: 'unavailable' }
  }
}

export async function wipeDeviceRows(host: string, cacheOnly = false): Promise<void> {
  await native('store.wipe', host, cacheOnly ? 1 : 0)
}
