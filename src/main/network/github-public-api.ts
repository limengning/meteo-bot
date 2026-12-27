// Public GitHub REST JSON for release lookups (agent CLIs installed from GitHub releases).
import { getMainHttpClient } from './http-client'

export async function fetchGitHubPublicApiJson(
  url: string,
  options: { signal?: AbortSignal; errorLabel?: string } = {}
): Promise<unknown> {
  const { fetch } = getMainHttpClient()
  const res = await fetch(url, {
    headers: { Accept: 'application/vnd.github+json' },
    signal: options.signal
  })
  if (!res.ok) {
    await res.body?.cancel().catch(() => undefined)
    throw new Error(
      options.errorLabel
        ? `${options.errorLabel} release lookup failed (${res.status})`
        : `${url} answered ${res.status}`
    )
  }
  return JSON.parse(await res.text())
}
