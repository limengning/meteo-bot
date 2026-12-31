export const MARKET_SKILL_UPLOAD_MAX_BYTES = 20 * 1024 * 1024

export type MarketPublicationKind = 'skill' | 'connector'

export type MarketPublicationInput = {
  profileId: string
  userId: string
  version: string
} & (
  | { kind: 'skill'; archive: ArrayBuffer; commitMsg: string }
  | { kind: 'connector'; name: string; url: string; description: string }
)

export type MarketPublishedRelease = {
  type: MarketPublicationKind
  name: string
  version: string
}

export const MARKET_PUBLICATION_ERRORS = [
  'invalid_form',
  'invalid_zip',
  'package_too_large',
  'invalid_skill_manifest',
  'invalid_name',
  'invalid_version',
  'invalid_endpoint',
  'name_taken',
  'publish_in_progress',
  'too_many_requests',
  'market_initializing',
  'publish_unconfirmed'
] as const

export type MarketPublicationError =
  | (typeof MARKET_PUBLICATION_ERRORS)[number]
  | 'unavailable'
  | 'sign_in_required'
  | 'account_changed'
  | 'request_failed'

export type MarketPublicationResult =
  | { status: 'published'; release: MarketPublishedRelease }
  | { status: 'failed'; code: MarketPublicationError }

export type MarketPublicationApi = {
  publish: (input: MarketPublicationInput) => Promise<MarketPublicationResult>
}
