// A connector cloud call's result as a bot setup surface reads it: the cloud's code, or why there is none.
import {
  cloudFailureCarriesDetail,
  sanitizeCloudRefusalDetail,
  type CloudAnswerResult
} from '../../shared/connector-cloud-answer-result'
import type { ConnectorResult } from './connector-cloud-request'

/** A failed cloud call: its code, else the desktop's. */
export function cloudAnswerFailure(failure: {
  status: number | null
  error: string | null
  message?: string
}): Extract<CloudAnswerResult<never>, { ok: false }> {
  const error =
    failure.error ??
    (failure.status === null ? CLOUD_DESKTOP_ERRORS.unreachable : CLOUD_DESKTOP_ERRORS.failed)
  const detail = cloudFailureCarriesDetail(error)
    ? sanitizeCloudRefusalDetail(failure.message)
    : undefined
  return detail ? { ok: false, error, detail } : { ok: false, error }
}

/** The desktop's own codes, beside the cloud's. */
export const CLOUD_DESKTOP_ERRORS = {
  unreachable: 'cloud_unreachable',
  failed: 'cloud_error'
} as const

export function botsCloudAnswer<T>(result: ConnectorResult<T>): CloudAnswerResult<T> {
  return result.ok ? result : cloudAnswerFailure(result)
}

/** A bare 404 is a cloud without that source's routes; a 404 with a code is that code. */
export const offAnswer =
  (off: string) =>
  <T>(result: ConnectorResult<T>): CloudAnswerResult<T> =>
    !result.ok && result.status === 404 && result.error === null
      ? { ok: false, error: off }
      : botsCloudAnswer(result)
