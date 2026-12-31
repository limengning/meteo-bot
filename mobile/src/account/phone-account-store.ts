import * as z from 'zod'
import { lazyZodSchema } from '../../../src/shared/schema/lazy-zod-schema'

/** A sign-in whose page is open. Stored, as the system may close the app under that page. */
const SignInAttempt = lazyZodSchema(() =>
  z.object({
    state: z.string(),
    nonce: z.string(),
    codeVerifier: z.string(),
    startedAt: z.number()
  })
)
export type SignInAttempt = z.infer<typeof SignInAttempt>

const PhoneSession = lazyZodSchema(() =>
  z.object({
    userId: z.string(),
    email: z.string(),
    accessToken: z.string(),
    refreshToken: z.string(),
    /** By this phone's clock, so one that is set wrong still refreshes in time. */
    refreshedAt: z.number(),
    accessTokenLifeMs: z.number(),
    /** This sign-in's own key pair: what a computer seals its pairing code to. */
    phoneKey: z.object({ publicKeyB64: z.string(), secretKeyB64: z.string() }),
    phonePass: z.object({ token: z.string(), expiresAt: z.number() }).optional()
  })
)
export type PhoneSession = z.infer<typeof PhoneSession>

const PhoneAccountRecord = lazyZodSchema(() =>
  z.object({
    session: PhoneSession.nullable(),
    attempt: SignInAttempt.nullable(),
    /** Refresh tokens of sign-ins that ended here and that the service has not heard of yet. */
    ended: z.array(z.string()),
    /** The phone lost what it had stored, so having no session says nothing about a sign-out. */
    lost: z.literal(true).optional()
  })
)
type PhoneAccountRecord = z.infer<typeof PhoneAccountRecord>

const EMPTY: PhoneAccountRecord = { session: null, attempt: null, ended: [] }

const LOST: PhoneAccountRecord = { ...EMPTY, lost: true }

export type PhoneAccountStorage = {
  read(): Promise<string | null | undefined>
  write(raw: string | null): Promise<void>
}

async function read(storage: PhoneAccountStorage): Promise<PhoneAccountRecord> {
  const raw = await storage.read()
  if (raw === null) {
    return EMPTY
  }
  if (raw === undefined) {
    return LOST
  }
  try {
    return PhoneAccountRecord.parse(JSON.parse(raw))
  } catch {
    // A parse error quotes what it read; keep it out of any log.
    return LOST
  }
}

/** The phone's account as one keychain item, so a sign-in or a sign-out is stored whole or not at all. */
export class PhoneAccountStore {
  private record: PhoneAccountRecord | null = null
  private reading: Promise<boolean> | null = null
  private writes: Promise<void> = Promise.resolve()
  private stored: PhoneAccountRecord | null = null

  constructor(private readonly storage: PhoneAccountStorage) {}

  /** Empty until `load` has answered true. */
  get current(): PhoneAccountRecord {
    return this.record ?? EMPTY
  }

  signInKey(): string | null | undefined {
    const none = this.record && !this.record.lost ? null : undefined
    return this.current.session?.phoneKey.publicKeyB64 ?? none
  }

  /** False while the keychain can't be read, which says nothing about being signed in; ask again later. */
  load(): Promise<boolean> {
    if (this.record) {
      return Promise.resolve(true)
    }
    this.reading ??= read(this.storage)
      .then(
        (record) => {
          this.record = record
          this.stored = record
          return true
        },
        () => false
      )
      .finally(() => {
        this.reading = null
      })
    return this.reading
  }

  /** Counts at once, stored or not: a sign-out holds on a phone that can't write. Rejects if it can't. */
  change(change: Partial<PhoneAccountRecord>): Promise<void> {
    // Only a new sign-in or a sign-out settles what was lost.
    const next = { ...this.current, ...change, ...('session' in change && { lost: undefined }) }
    this.record = next
    const written = this.writes.then(async () => {
      const kept = next.session || next.attempt || next.ended.length || next.lost
      await this.storage.write(kept ? JSON.stringify(next) : null)
      this.stored = next
    })
    this.writes = written.catch(() => {})
    return written
  }

  /** Stores what an earlier change could not. */
  async settle(): Promise<void> {
    await this.writes
    if (this.stored !== this.record) {
      await this.change({})
    }
  }
}
