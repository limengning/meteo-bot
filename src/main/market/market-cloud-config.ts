const PRODUCTION_MARKET_API_URL = 'https://bot.6980.site'

/**
 * Market origin for the self-hosted cloud (bot.6980.site). Falls back to the
 * artifacts origin so a self-hosted deployment only configures one URL.
 */
export function resolveMarketApiUrl(
  override?: string,
  env: NodeJS.ProcessEnv = process.env
): string {
  const candidate =
    override?.trim() ||
    env.ORCA_MARKET_API_URL?.trim() ||
    env.ORCA_ARTIFACTS_API_URL?.trim() ||
    PRODUCTION_MARKET_API_URL
  const url = new URL(candidate)
  const loopback = ['127.0.0.1', 'localhost', '[::1]'].includes(url.hostname)
  if (url.protocol !== 'https:' && !(url.protocol === 'http:' && loopback)) {
    throw new Error('Market API URLs must use HTTPS; local development may use loopback HTTP.')
  }
  if (url.username || url.password || url.search || url.hash || url.pathname !== '/') {
    throw new Error('Market API URL must be an origin without credentials, paths, or parameters.')
  }
  return url.origin
}
