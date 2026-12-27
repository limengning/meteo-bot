/** How often hosted-review state refreshed on a timer; the reads are gone with the provider
 *  integrations, but the setting key stays so saved profiles keep parsing. */
export const PR_AUTO_REFRESH_CADENCES = ['default', 'reduced', 'minimal', 'off'] as const
export type PRAutoRefreshCadence = (typeof PR_AUTO_REFRESH_CADENCES)[number]

function isPRAutoRefreshCadence(value: unknown): value is PRAutoRefreshCadence {
  return PR_AUTO_REFRESH_CADENCES.some((cadence) => cadence === value)
}

export function normalizePRAutoRefreshCadence(value: unknown): PRAutoRefreshCadence {
  return isPRAutoRefreshCadence(value) ? value : 'default'
}

/** The settings group this retired feature owned; kept so saved profiles keep parsing. */
export type PRAutoRefreshSettings = {
  prAutoRefresh?: PRAutoRefreshCadence
}
