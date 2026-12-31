import { forgetPairing, readPairing, savePairing } from './Pairing'

const ACCOUNT = 'imeteo.mobile.account'
const HOST = 'imeteo.mobile.account-host'
const CHUNK_LENGTH = 240
const MAX_CHUNKS = 48

function chunkAlias(pointer: string, bank: number, index: number): string {
  return `${pointer}.${bank}.${index}`
}

function readPointer(raw: string): number[] {
  const parts = raw.split(':').map((value: string): number => Number(value))
  if (parts.length !== 2 || ![0, 1].includes(parts[0]) ||
    !Number.isInteger(parts[1]) || parts[1] < 1 || parts[1] > MAX_CHUNKS) {
    throw new Error('Invalid account record')
  }
  return parts
}

async function readRecord(alias: string): Promise<string> {
  const raw = await readPairing(alias)
  if (!raw) {
    return ''
  }
  const pointer = readPointer(raw)
  let record = ''
  for (let index = 0; index < pointer[1]; index++) {
    const chunk = await readPairing(chunkAlias(alias, pointer[0], index))
    if (!chunk) {
      throw new Error('Missing account record')
    }
    record += chunk
  }
  return record
}

async function writeRecord(alias: string, value: string): Promise<void> {
  const raw = await readPairing(alias)
  const previous = raw ? readPointer(raw) : undefined
  if (value) {
    const bank = previous ? 1 - previous[0] : 0
    const characters = Array.from(value)
    const chunks = Math.ceil(characters.length / CHUNK_LENGTH)
    if (chunks > MAX_CHUNKS) {
      throw new Error('Account record too large')
    }
    for (let index = 0; index < chunks; index++) {
      const start = index * CHUNK_LENGTH
      await savePairing(characters.slice(start, start + CHUNK_LENGTH).join(''), chunkAlias(alias, bank, index))
    }
    await savePairing(`${bank}:${chunks}`, alias)
  } else {
    await forgetPairing(alias)
  }
  if (previous) {
    for (let index = 0; index < previous[1]; index++) {
      await forgetPairing(chunkAlias(alias, previous[0], index)).catch(() => {})
    }
  }
}

export function readAccount(): Promise<string> {
  return readRecord(ACCOUNT)
}

export function writeAccount(value: string): Promise<void> {
  return writeRecord(ACCOUNT, value)
}

let hostWrite: Promise<void> = Promise.resolve()

export async function readAccountHost(): Promise<string> {
  await hostWrite
  return readRecord(HOST)
}

export function writeAccountHost(value: string): Promise<void> {
  const written = hostWrite.then(() => writeRecord(HOST, value))
  hostWrite = written.catch(() => {})
  return written
}
