import { z } from 'zod'
import {
  MARKET_PUBLICATION_ERRORS,
  MARKET_SKILL_UPLOAD_MAX_BYTES,
  type MarketPublicationResult
} from '#shared/market/market-publication'
import { readFetchResponseJsonWithinLimit } from '#shared/network/fetch-response-body'
import {
  MARKET_NAME_PATTERN,
  MARKET_VERSION_PATTERN
} from '#shared/rpc-contract/market/market-params'
import { lazyZodSchema } from '#shared/schema/lazy-zod-schema'
import { mainSessionFetch } from '../network/main-session-fetch'
import {
  getOrcaCloudAuthConfig,
  isOrcaCloudDevAuthEnabled
} from '../orca-profiles/cloud-auth/profile-cloud-auth-config'
import { OrcaCloudRequestError } from '../orca-profiles/cloud-auth/profile-cloud-client'
import { readCloudSession } from '../orca-profiles/cloud-session/profile-cloud-session-owner'
import { runWithFreshOrcaCloudSession } from '../orca-profiles/cloud-session/profile-cloud-session-refresh'
import { ensureActiveOrcaProfile } from '../orca-profiles/profile-index-store'
import { getProfileUserDataPath } from '../orca-profiles/profile-storage-paths'
import { resolveMarketApiUrl } from './market-cloud-config'

const identityFields = () => ({
  profileId: z.string().min(1).max(128),
  userId: z.string().min(1).max(128),
  version: z.string().regex(MARKET_VERSION_PATTERN)
})
const publicationInput = lazyZodSchema(() =>
  z.discriminatedUnion('kind', [
    z.strictObject({
      ...identityFields(),
      kind: z.literal('skill'),
      archive: z.instanceof(ArrayBuffer),
      commitMsg: z.string().max(200)
    }),
    z.strictObject({
      ...identityFields(),
      kind: z.literal('connector'),
      name: z.string().regex(MARKET_NAME_PATTERN),
      url: z.string().min(1).max(2048),
      description: z.string().max(2000)
    })
  ])
)

const errorBody = lazyZodSchema(() => z.object({ error: z.string() }))
const errorCode = lazyZodSchema(() => z.enum(MARKET_PUBLICATION_ERRORS))
const releaseBody = lazyZodSchema(() =>
  z.object({
    release: z.object({
      type: z.enum(['skill', 'connector']),
      name: z.string().regex(MARKET_NAME_PATTERN),
      version: z.string().regex(MARKET_VERSION_PATTERN)
    })
  })
)

class MarketAccountChangedError extends Error {}

function configuredPublicationOrigin(): string | null {
  try {
    return resolveMarketApiUrl()
  } catch {
    return null
  }
}

export async function publishToMarket(raw: unknown): Promise<MarketPublicationResult> {
  const parsed = publicationInput.safeParse(raw)
  if (!parsed.success) {
    return { status: 'failed', code: 'invalid_form' }
  }
  const input = parsed.data
  if (input.kind === 'skill' && input.archive.byteLength > MARKET_SKILL_UPLOAD_MAX_BYTES) {
    return { status: 'failed', code: 'package_too_large' }
  }
  const auth = getOrcaCloudAuthConfig()
  const origin = configuredPublicationOrigin()
  if (
    !origin ||
    !auth.configured ||
    isOrcaCloudDevAuthEnabled() ||
    [auth.config.apiBaseUrl, auth.config.sessionEndpoint, auth.config.refreshEndpoint].some(
      (url) => new URL(url).origin !== origin
    )
  ) {
    return { status: 'failed', code: 'unavailable' }
  }

  let sent = false
  try {
    const userDataPath = getProfileUserDataPath()
    const active = ensureActiveOrcaProfile(userDataPath)
    if (active.profile.id !== input.profileId || active.profile.cloud?.userId !== input.userId) {
      return { status: 'failed', code: 'account_changed' }
    }
    const operation = await runWithFreshOrcaCloudSession(
      auth.config,
      active,
      userDataPath,
      async (session): Promise<MarketPublicationResult> => {
        if (session.identity?.userId !== input.userId) {
          return { status: 'failed', code: 'sign_in_required' }
        }
        const skill = input.kind === 'skill'
        let body: FormData | URLSearchParams
        if (skill) {
          body = new FormData()
          body.set('file', new Blob([input.archive], { type: 'application/zip' }), 'skill.zip')
          body.set('commitMsg', input.commitMsg)
        } else {
          body = new URLSearchParams({
            name: input.name,
            url: input.url,
            description: input.description
          })
        }
        body.set('version', input.version)
        const response = await mainSessionFetch(
          `${origin}/v1/market/publish/${skill ? 'skills' : 'connectors'}`,
          {
            method: 'POST',
            headers: { authorization: `Bearer ${session.accessToken}` },
            body,
            redirect: 'error',
            signal: AbortSignal.timeout(skill ? 240_000 : 145_000),
            beforeSend: () => {
              const current = ensureActiveOrcaProfile(userDataPath).profile
              const stored = readCloudSession(input.profileId, userDataPath)
              if (
                current.id !== input.profileId ||
                current.cloud?.userId !== input.userId ||
                stored.status !== 'found' ||
                stored.session.accessToken !== session.accessToken
              ) {
                throw new MarketAccountChangedError()
              }
              sent = true
            }
          }
        )
        const answer = await readFetchResponseJsonWithinLimit<unknown>(response, 8192).catch(
          () => null
        )
        if (!response.ok) {
          const error = errorBody.safeParse(answer).data?.error
          if (response.status === 401) {
            sent = false
            if (error === 'invalid_token') {
              throw new OrcaCloudRequestError(401, error)
            }
            return { status: 'failed', code: 'sign_in_required' }
          }
          const known = errorCode.safeParse(error)
          return {
            status: 'failed',
            code: known.success
              ? known.data
              : response.status === 413
                ? 'package_too_large'
                : response.status === 429
                  ? 'too_many_requests'
                  : response.status === 404 || response.status === 405
                    ? 'unavailable'
                    : 'publish_unconfirmed'
          }
        }
        const release = releaseBody.safeParse(answer).data?.release
        if (
          !release ||
          release.type !== input.kind ||
          (input.kind === 'connector' &&
            (release.name !== input.name || release.version !== input.version))
        ) {
          return { status: 'failed', code: 'publish_unconfirmed' }
        }
        return { status: 'published', release }
      }
    )
    return operation.status === 'ok'
      ? operation.value
      : { status: 'failed', code: 'sign_in_required' }
  } catch (error) {
    if (error instanceof MarketAccountChangedError) {
      return { status: 'failed', code: 'account_changed' }
    }
    if (error instanceof OrcaCloudRequestError && error.statusCode === 401) {
      return { status: 'failed', code: 'sign_in_required' }
    }
    return { status: 'failed', code: sent ? 'publish_unconfirmed' : 'request_failed' }
  }
}
