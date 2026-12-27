// A connector cloud call's answer as setup surfaces read it: the cloud's error code, or one of the
// desktop's. `detail`: the cloud's own reason, only where copy shows it.

/** A cloud call's answer: the value, or its error code and sanitized reason. */
export type CloudAnswerResult<T> =
  | { ok: true; value: T }
  | { ok: false; error: string; detail?: string }

/** Either an error code, a failed cloud call result, or a failed setup step. */
export type CloudErrorSource =
  | string
  | { readonly error: string; readonly detail?: string }
  | { readonly code: string; readonly detail?: string }

// Same cap and token redaction as the cloud; control and bidi chars become spaces.
const MAX_REFUSAL_DETAIL = 500
const TOKEN_PATTERN = /\b(?:xox[a-z]|xapp|xwfp)[a-z0-9.]*-[A-Za-z0-9_-]+/gi

/** Sanitizes a refusal reason before the UI shows it: control/bidi chars collapsed, cloud tokens
 *  redacted, capped at 500 chars; blank text becomes undefined. */
export function sanitizeCloudRefusalDetail(detail: string | undefined): string | undefined {
  if (!detail) {
    return undefined
  }
  const clean = detail
    .replace(/[\p{Cc}\p{Cf}\u2028\u2029\s]+/gu, ' ')
    .trim()
    .replace(TOKEN_PATTERN, '[token]')
    .slice(0, MAX_REFUSAL_DETAIL)
    .trim()
  return clean || undefined
}

/** Unpacks an error code and sanitized refusal reason from a code, failed result, or failed step. */
export function cloudErrorParts(
  source: CloudErrorSource,
  detail?: string
): { code: string; detail?: string } {
  if (typeof source === 'string') {
    return { code: source, detail: sanitizeCloudRefusalDetail(detail) }
  }
  const code = 'error' in source ? source.error : source.code
  return { code, detail: sanitizeCloudRefusalDetail(source.detail ?? detail) }
}

// Codes whose own desktop/mobile copy already explains the failure, so any server message is ignored.
const FIXED_COPY_ERRORS: ReadonlySet<string> = new Set([
  'invalid_request',
  'rate_limited',
  'signed_out',
  'cloud_unreachable',
  'cloud_error'
])

/** Whether a failure carries a sanitized cloud reason in `detail`. */
export function cloudFailureCarriesDetail(code: string): boolean {
  return code.length > 0 && !FIXED_COPY_ERRORS.has(code)
}
