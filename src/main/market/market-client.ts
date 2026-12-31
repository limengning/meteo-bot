import { createHash } from 'node:crypto'
import { z } from 'zod'
import {
  readFetchResponseBytesWithinLimit,
  readFetchResponseJsonWithinLimit
} from '#shared/network/fetch-response-body'
import {
  MARKET_NAME_PATTERN,
  MARKET_VERSION_PATTERN,
  type MarketCatalogPage,
  type MarketCatalogQuery,
  type MarketConnector,
  type MarketRelease
} from '#shared/rpc-contract/market/market-params'
import { SKILL_PACKAGE_MAX_COMPRESSED_BYTES } from '#shared/skills/packages/skill-package-manifest'
import { lazyZodSchema } from '#shared/schema/lazy-zod-schema'
import { getMainHttpClient } from '../network/http-client'
import { resolveMarketApiUrl } from './market-cloud-config'

const PAGE_SIZE = 24
const MAX_JSON_BYTES = 512 * 1024
const catalogItem = lazyZodSchema(() =>
  z.object({
    name: z.string().regex(MARKET_NAME_PATTERN),
    description: z.string().nullish(),
    version: z.string().regex(MARKET_VERSION_PATTERN).optional()
  })
)
const releaseVersion = lazyZodSchema(() => z.string().regex(MARKET_VERSION_PATTERN))
const publicDomain = /^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{1,62}$/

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
  signal?: AbortSignal,
  timeoutMs = 15_000
): Promise<Response> {
  const deadline = AbortSignal.timeout(timeoutMs)
  const response = await getMainHttpClient().fetch(marketUrl(path, query), {
    signal: signal ? AbortSignal.any([signal, deadline]) : deadline,
    credentials: 'omit',
    redirect: 'error'
  })
  if (!response.ok) {
    await response.body?.cancel().catch(() => undefined)
    throw new Error(`market-http-${response.status}`)
  }
  return response
}

async function marketJson(path: string, query?: Record<string, string>, signal?: AbortSignal) {
  const response = await marketFetch(path, query, signal)
  return readFetchResponseJsonWithinLimit<unknown>(response, MAX_JSON_BYTES)
}

export async function fetchMarketCatalog(
  { kind, query, page = 1 }: MarketCatalogQuery,
  signal?: AbortSignal
): Promise<MarketCatalogPage> {
  const raw = await marketJson(
    '/v1/market/catalog',
    { type: kind, q: query?.trim() ?? '', pageNo: String(page), pageSize: String(PAGE_SIZE) },
    signal
  )
  const body = z
    .object({
      packages: z.array(z.unknown()).max(PAGE_SIZE),
      nextPage: z.number().int().nullable().optional(),
      totalCount: z.number().int().nonnegative().optional()
    })
    .parse(raw)
  return {
    packages: body.packages.flatMap((item) => {
      const parsed = catalogItem.safeParse(item)
      return parsed.success
        ? [{ ...parsed.data, description: parsed.data.description ?? null }]
        : []
    }),
    nextPage:
      body.nextPage === undefined
        ? (body.totalCount ?? 0) > page * PAGE_SIZE
          ? page + 1
          : null
        : body.nextPage === page + 1
          ? body.nextPage
          : null
  }
}

export async function fetchMarketSkill(name: string, signal?: AbortSignal): Promise<MarketRelease> {
  const raw = await marketJson(`/v1/market/skills/${encodeURIComponent(name)}`, undefined, signal)
  const { package: detail, latest } = z
    .object({ package: catalogItem, latest: z.object({ version: releaseVersion }) })
    .parse(raw)
  if (detail.name !== name) {
    throw new Error('market-package-name-mismatch')
  }
  return { name, description: detail.description ?? null, version: latest.version }
}

export async function fetchMarketConnector(
  name: string,
  version?: string,
  signal?: AbortSignal
): Promise<MarketConnector> {
  const raw = await marketJson(
    `/v1/market/connectors/${encodeURIComponent(name)}`,
    version ? { version } : undefined,
    signal
  )
  const { package: detail } = z
    .object({
      package: catalogItem.extend({
        url: z.string().max(2048),
        transport: z.literal('streamable-http'),
        version: releaseVersion
      })
    })
    .parse(raw)
  const url = new URL(detail.url)
  if (
    detail.name !== name ||
    (version !== undefined && detail.version !== version) ||
    /[\s\\?#]/.test(detail.url) ||
    url.protocol !== 'https:' ||
    url.username ||
    url.password ||
    !publicDomain.test(url.hostname) ||
    /\.(?:local|localhost|internal|lan|home)$/.test(url.hostname) ||
    url.port === '0'
  ) {
    throw new Error('market-connector-invalid')
  }
  return { ...detail, url: url.href, description: detail.description ?? null }
}

export async function downloadMarketSkillZip(
  name: string,
  version: string,
  signal?: AbortSignal
): Promise<Uint8Array> {
  const response = await marketFetch(
    `/v1/market/skills/${encodeURIComponent(name)}/download`,
    { version },
    signal,
    60_000
  )
  if (response.headers.get('X-Market-Version') !== version) {
    await response.body?.cancel().catch(() => undefined)
    throw new Error('market-package-version-mismatch')
  }
  const bytes = await readFetchResponseBytesWithinLimit(
    response,
    SKILL_PACKAGE_MAX_COMPRESSED_BYTES
  )
  if (bytes[0] !== 0x50 || bytes[1] !== 0x4b) {
    throw new Error('market-package-not-zip')
  }
  if (
    response.headers.get('X-Market-Archive-Sha256') !==
    createHash('sha256').update(bytes).digest('hex')
  ) {
    throw new Error('market-package-digest-mismatch')
  }
  return bytes
}
