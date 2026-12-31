import { createListenerSet } from '../../../src/shared/collections/listener-set'
import type { PhoneAccount, PhoneAccountState, PhoneToken, SignInResult } from './phone-account'
import { phoneAccountDeletion } from './phone-account-deletion'
import {
  PhoneAccountStore,
  type PhoneAccountStorage,
  type PhoneSession,
  type SignInAttempt
} from './phone-account-store'
import {
  answersAttempt,
  isLive,
  newSignIn,
  readSignInReturn,
  SIGN_IN_RETURN_ADDRESS,
  signInProblemOf,
  type SignInReturn
} from './sign-in-page'
import { signInService } from './sign-in-service'
import type { ServiceRequest } from './service-request'

const REFRESH_EARLY_MS = 5 * 60_000
// A caller that keeps being refused must not spend a refresh each time.
const REFUSED_TOKEN_MIN_AGE_MS = 60_000
const LATE_LINK_MS = 500

const RETURNED_ERRORS: Record<string, SignInResult | undefined> = {
  access_denied: 'cancelled',
  sso_required: 'company-required',
  sso_not_available: 'unknown-company'
}

type Returned = { state: string; result: Promise<SignInResult> }
export type PhoneAccountPlatform = {
  storage: PhoneAccountStorage
  deviceName: () => string
  request?: ServiceRequest
  openSignIn: (pageUrl: string, returnUrl: string) => Promise<{ type: string; url?: string }>
  onForeground: (wake: () => void) => () => void
}

/** The account at the sign-in service. One per app, as it alone may refresh the stored sign-in. */
export function createServicePhoneAccount(
  serviceUrl: string,
  platform: PhoneAccountPlatform
): PhoneAccount {
  const service = signInService(serviceUrl, platform.deviceName, platform.request)
  const store = new PhoneAccountStore(platform.storage)
  const listeners = createListenerSet()
  let state: PhoneAccountState = 'unknown'
  let client: Awaited<ReturnType<typeof service.client>> | undefined
  let signingIn = false
  let returned: Returned | null = null
  /** The return whose outcome `takeReturn` has already given, as a root remount asks again. */
  let told: Returned | null = null
  let refreshing: Promise<void> | null = null
  let waking: Promise<void> | null = null

  function show(lastProblem: SignInResult | null = null): void {
    const { session } = store.current
    const account = session && { email: session.email }
    if (account || (client !== false && client !== undefined)) {
      state = {
        methods: client ? client.methods : ['email'],
        accountDeletion: client ? client.accountDeletion : false,
        account,
        lastProblem: lastProblem && signInProblemOf(lastProblem)
      }
    } else {
      state = client === undefined ? 'unknown' : 'off'
    }
    listeners.notify()
  }

  function wake(): void {
    waking ??= catchUp().finally(() => {
      waking = null
    })
  }

  /** At start and on each return to the app: whatever an earlier try could not finish. */
  async function catchUp(): Promise<void> {
    if (!(await store.load())) {
      if (state === 'unknown') {
        state = 'off'
        listeners.notify()
      }
      return
    }
    const { attempt } = store.current
    if (attempt && !isLive(attempt)) {
      await store.change({ attempt: null }).catch(() => {})
    }
    await store.settle().catch(() => {})
    void reportEnded()
    if (client === undefined || client === null) {
      client = await service.client()
    }
    show(await returned?.result)
  }

  async function reportEnded(): Promise<void> {
    for (const token of store.current.ended) {
      if (await service.signOut(token)) {
        const ended = store.current.ended.filter((other) => other !== token)
        await store.change({ ended }).catch(() => {})
      }
    }
  }

  /** The sheet and the app's links can both bring the same return; it counts once. */
  async function finishReturn(url: string): Promise<SignInResult | null> {
    const answer = readSignInReturn(url)
    if (!answer || !(await store.load())) {
      return null
    }
    if (returned?.state === answer.state) {
      return returned.result
    }
    const { attempt } = store.current
    if (!attempt || !answersAttempt(attempt, answer)) {
      return null
    }
    const result = finishSignIn(attempt, answer).catch(() => 'failed' as const)
    returned = { state: answer.state, result }
    const ended = await result
    // The first question to the service is still out after a cold start; `wake` shows both.
    if (ended === 'signed-in' || (client !== undefined && !signingIn)) {
      show(ended)
    }
    return ended
  }

  async function finishSignIn(
    attempt: SignInAttempt,
    { code, error }: SignInReturn
  ): Promise<SignInResult> {
    const session = code
      ? await service.signIn(attempt, code)
      : (RETURNED_ERRORS[error ?? ''] ?? 'failed')
    const signedIn = typeof session !== 'string'
    // Another sign-in started meanwhile, or one that can't be stored would be gone at the next start.
    const { current } = store
    const overtaken = current.attempt !== attempt
    const replaced = signedIn && current.session ? [current.session.refreshToken] : []
    const ended = [...current.ended, ...replaced]
    const kept =
      !overtaken &&
      (await store.change({ attempt: null, ended, ...(signedIn && { session }) }).then(
        () => true,
        () => false
      ))
    if (!signedIn) {
      return session
    }
    if (kept) {
      void reportEnded()
      return 'signed-in'
    }
    void endSession(session)
    return overtaken ? 'cancelled' : 'failed'
  }

  /** Settles once stored, or once that failed. `gone`: the service has ended it, so it needs no word of it. */
  function endSession(session: PhoneSession, gone = false): Promise<void> {
    const { current } = store
    const ended = gone ? current.ended : [...current.ended, session.refreshToken]
    const isCurrent = current.session === session
    const written = store.change({ ended, ...(isCurrent ? { session: null } : {}) }).catch(() => {})
    void written.then(reportEnded)
    return written
  }

  async function spendRefreshToken(): Promise<void> {
    // The service reissues a lost answer only while the token in it is unused, so never use one that isn't stored.
    await store.settle()
    const before = store.current.session
    const after = before && (await service.refresh(before))
    // Signed out meanwhile: that ended what this answer holds too.
    if (!after || after === 'unavailable' || store.current.session !== before) {
      return
    }
    await store.change({ session: after === 'ended' ? null : after }).catch(() => {})
    if (after === 'ended') {
      show()
    }
  }

  async function freshToken(refusedToken?: string): Promise<PhoneToken> {
    if (!(await store.load())) {
      return { status: 'unavailable' }
    }
    const usable = (session: PhoneSession, earlyMs: number): boolean => {
      const age = Date.now() - session.refreshedAt
      const refused = session.accessToken === refusedToken && age > REFUSED_TOKEN_MIN_AGE_MS
      return !refused && age >= 0 && age < session.accessTokenLifeMs - earlyMs
    }
    if (store.current.session && !usable(store.current.session, REFRESH_EARLY_MS)) {
      refreshing ??= spendRefreshToken()
        .catch(() => {})
        .finally(() => {
          refreshing = null
        })
      await refreshing
    }
    const { session } = store.current
    if (!session) {
      return { status: 'signed-out' }
    }
    if (state === 'off') {
      // The keychain could not be read at start.
      show()
    }
    if (!usable(session, 0)) {
      return { status: 'unavailable' }
    }
    const { userId, accessToken, phoneKey, phonePass } = session
    return { status: 'ok', userId, accessToken, phoneKey, phonePass }
  }

  async function signOut(gone = false): Promise<void> {
    const { session } = store.current
    if (session) {
      const written = endSession(session, gone)
      show()
      await written
    }
  }

  return {
    getState: () => state,
    subscribe: listeners.subscribe,
    start: () => {
      wake()
      return platform.onForeground(wake)
    },
    signIn: async (request) => {
      if (signingIn) {
        return 'cancelled'
      }
      signingIn = true
      try {
        const [loaded, answer] = await Promise.all([store.load(), service.client()])
        client = answer ?? client ?? null
        if (!loaded || !answer || !answer.methods.includes(request.method)) {
          show()
          return answer === null ? 'unreachable' : 'failed'
        }
        const { attempt, pageUrl } = newSignIn(serviceUrl, request)
        // Before the page opens: the system may close the app under it.
        await store.change({ attempt })
        show()
        const closed = await platform.openSignIn(pageUrl, SIGN_IN_RETURN_ADDRESS)
        if (closed.type === 'success' && closed.url) {
          return (await finishReturn(closed.url)) ?? 'failed'
        }
        // Android can report the sheet closed just before the link that closed it.
        if (closed.type === 'dismiss' && returned?.state !== attempt.state) {
          await new Promise((resolve) => setTimeout(resolve, LATE_LINK_MS))
        }
        return returned?.state === attempt.state ? await returned.result : 'cancelled'
      } finally {
        signingIn = false
      }
    },
    takeReturn: async (url) => {
      const sheetIsOpen = signingIn
      const result = await finishReturn(url)
      if (!result || sheetIsOpen || told === returned) {
        return null
      }
      told = returned
      return signInProblemOf(result)
    },
    freshToken,
    heldSession: () => store.current.session,
    signOut: async () => {
      if (await store.load()) {
        // Only the person's own sign-out also gives up a sign-in that is under way.
        await Promise.all([store.change({ attempt: null }).catch(() => {}), signOut()])
      }
    },
    signInKey: () => store.signInKey(),
    load: () => store.load(),
    ...phoneAccountDeletion(service, store, freshToken, signOut)
  }
}
