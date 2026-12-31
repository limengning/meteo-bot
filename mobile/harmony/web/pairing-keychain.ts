import { z } from 'zod'
import { native, shellVerb } from './native'

export async function readPairingKeychainItem(key: string): Promise<string | null> {
  return z
    .string()
    .nullable()
    .parse(await shellVerb('store.private', { key }))
}

export async function writePairingKeychainItem(key: string, value: string): Promise<void> {
  await native('store.private', JSON.stringify({ key, value }))
}
