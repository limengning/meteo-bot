import type { HostedReviewState } from './hosted-review-contracts'
import type { CheckStatus } from '../../github/pull-requests/pull-request-types'

export const CLOSED_REVIEW_REFRESH_INTERVAL_MS = 15 * 60_000

/** How often PR/review state refreshes on a timer. Pushing and manual refresh still read at once in
 *  every mode, and returning to the window reads data older than its Default interval. */
export const PR_AUTO_REFRESH_CADENCES = ['default', 'reduced', 'minimal', 'off'] as const
export type PRAutoRefreshCadence = (typeof PR_AUTO_REFRESH_CADENCES)[number]

const CADENCE_INTERVAL_FACTOR: Record<Exclude<PRAutoRefreshCadence, 'off'>, number> = {
  default: 1,
  reduced: 5,
  minimal: 10
}

function isPRAutoRefreshCadence(value: unknown): value is PRAutoRefreshCadence {
  return PR_AUTO_REFRESH_CADENCES.some((cadence) => cadence === value)
}

export function normalizePRAutoRefreshCadence(value: unknown): PRAutoRefreshCadence {
  return isPRAutoRefreshCadence(value) ? value : 'default'
}

// Why one cadence per execution host: the setting belongs to the host that runs the GitHub reads
// and is presented that way ("applies to <host> and every client connected to it"). Each process
// keeps its own host's setting as the process cadence; a client that schedules work for a paired
// host keeps that host's setting beside it, keyed by environment id, and never lets its own
// setting slow or speed another host's timers. A host whose setting is unknown is read as Default,
// which is also what the host itself enforces for that client's timed reads.
let processCadence: PRAutoRefreshCadence = 'default'

export function getPRAutoRefreshCadence(): PRAutoRefreshCadence {
  return processCadence
}

/** Stretch a timed interval by the cadence; null means no timed refresh. */
export function scaleReviewRefreshInterval(
  intervalMs: number | null,
  cadence: PRAutoRefreshCadence = processCadence
): number | null {
  if (intervalMs === null || cadence === 'off') {
    return null
  }
  return intervalMs * CADENCE_INTERVAL_FACTOR[cadence]
}

function defaultReviewRefreshIntervalMs(input: {
  state?: HostedReviewState | null
  checksStatus?: CheckStatus | null
  hasReview?: boolean | null
  selected?: boolean
}): number | null {
  if (input.hasReview === false) {
    return input.selected ? 60_000 : 15 * 60_000
  }
  if (input.state === 'merged') {
    // Neutral means completed checks or no checks in the hosted-review contract.
    return input.checksStatus == null || input.checksStatus === 'pending' ? 60_000 : null
  }
  if (input.state === 'closed') {
    return CLOSED_REVIEW_REFRESH_INTERVAL_MS
  }
  return input.selected ? 60_000 : 120_000
}

export function reviewRefreshIntervalMs(
  input: {
    state?: HostedReviewState | null
    checksStatus?: CheckStatus | null
    hasReview?: boolean | null
    selected?: boolean
  },
  cadence: PRAutoRefreshCadence = processCadence
): number | null {
  return scaleReviewRefreshInterval(defaultReviewRefreshIntervalMs(input), cadence)
}
