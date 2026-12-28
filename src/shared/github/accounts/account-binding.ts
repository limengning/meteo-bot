/** Canonicalize hosts for comparison/gh --hostname; preserve login casing for display and gh auth token --user. */

export type GhAccountBinding = {
  host: string
  user: string
}

const HOST_RE = /^[a-z0-9][a-z0-9.-]*(?::\d+)?$/i
// Why: GHES/LDAP logins often contain `_` or `.`; github.com's hyphen grammar is too strict here.
const USER_RE = /^\S{1,255}$/

export function normalizeGhAccountBinding(value: unknown): GhAccountBinding | null {
  if (value == null || typeof value !== 'object' || Array.isArray(value)) {
    return null
  }
  const hostRaw = 'host' in value ? value.host : undefined
  const userRaw = 'user' in value ? value.user : undefined
  if (typeof hostRaw !== 'string' || typeof userRaw !== 'string') {
    return null
  }
  const host = hostRaw.trim().toLowerCase()
  const user = userRaw.trim()
  if (!host || !user || user.includes('\u0000') || !HOST_RE.test(host) || !USER_RE.test(user)) {
    return null
  }
  return { host, user }
}
