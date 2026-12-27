import { resolveMarketApiUrl } from './market-cloud-config'

export type MarketCatalogItem = {
  name: string
  description: string | null
  downloads: number
  onlineCnt: number
}

export type MarketSkillDownload = {
  bytes: Uint8Array
  archiveSha256: string
  compressedBytes: number
  version: string | null
}

const NAME_RE = /^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$/
const MAX_PACKAGE_BYTES = 40 * 1024 * 1024

function marketUrl(path: string, query?: Record<string, string>): string {
  const base = resolveMarketApiUrl()
  const url = new URL(base + path)
  for (const [key, value] of Object.entries(query ?? {})) {
    url.searchParams.set(key, value)
  }
  return url.toString()
}

async function marketFetch(
  path: string,
  query?: Record<string, string>,
  timeoutMs = 15_000
): Promise<Response> {
  const response = await fetch(marketUrl(path, query), { signal: AbortSignal.timeout(timeoutMs) })
  if (!response.ok) {
    throw new Error(`market-http-${response.status}`)
  }
  return response
}

function assertName(name: string): void {
  if (!NAME_RE.test(name)) {
    throw new Error('market-invalid-skill-name')
  }
}

export async function fetchMarketCatalog(keyword = ''): Promise<{ packages: MarketCatalogItem[] }> {
  const response = await marketFetch('/v1/market/catalog', {
    type: 'skill',
    ...(keyword.trim() ? { q: keyword.trim() } : {})
  })
  const body = (await response.json()) as { packages?: MarketCatalogItem[] }
  return { packages: body.packages ?? [] }
}

export async function fetchMarketSkill(name: string): Promise<{ latestVersion: string | null }> {
  assertName(name)
  const response = await marketFetch(`/v1/market/skills/${encodeURIComponent(name)}`)
  const body = (await response.json()) as {
    latest?: { version?: string } | null
    versions?: { version?: string }[]
  }
  const latestVersion = body.latest?.version ?? body.versions?.[0]?.version ?? null
  return {
    latestVersion: latestVersion && typeof latestVersion === 'string' ? latestVersion : null
  }
}

export async function downloadMarketSkillZip(name: string): Promise<MarketSkillDownload> {
  assertName(name)
  const response = await marketFetch(
    `/v1/market/skills/${encodeURIComponent(name)}/download`,
    undefined,
    60_000
  )
  const bytes = new Uint8Array(await response.arrayBuffer())
  if (bytes.length === 0 || bytes[0] !== 0x50 || bytes[1] !== 0x4b) {
    throw new Error('market-package-not-zip')
  }
  if (bytes.length > MAX_PACKAGE_BYTES) {
    throw new Error('market-package-too-large')
  }
  const digest = response.headers.get('X-Market-Archive-Sha256') ?? null
  const archiveSha256 = digest && /^[a-f0-9]{64}$/.test(digest) ? digest : await cryptoHash(bytes)
  const version = response.headers.get('X-Market-Version')
  return {
    bytes,
    archiveSha256,
    compressedBytes: bytes.length,
    version: version && /^[0-9A-Za-z][0-9A-Za-z._+-]{0,31}$/.test(version) ? version : null
  }
}

async function cryptoHash(bytes: Uint8Array): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', bytes as unknown as ArrayBuffer)
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('')
}
