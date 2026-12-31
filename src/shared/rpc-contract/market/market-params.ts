import { z } from 'zod'
import { lazyZodSchema } from '../../schema/lazy-zod-schema'

export const MARKET_NAME_PATTERN = /^[A-Za-z0-9][A-Za-z0-9._-]{0,127}$/
export const MARKET_VERSION_PATTERN = /^[0-9A-Za-z][0-9A-Za-z._+-]{0,31}$/

export const MarketCatalogParams = lazyZodSchema(() =>
  z
    .object({
      kind: z.enum(['skill', 'connector']),
      query: z.string().max(128).optional(),
      page: z.number().int().min(1).max(10_000).optional()
    })
    .strict()
)

export const MarketDetailParams = lazyZodSchema(() =>
  z.object({ name: z.string().regex(MARKET_NAME_PATTERN) }).strict()
)

export const MarketConnectorParams = lazyZodSchema(() =>
  MarketDetailParams.extend({ version: z.string().regex(MARKET_VERSION_PATTERN).optional() })
)

export const MarketSkillInstallParams = lazyZodSchema(() =>
  MarketDetailParams.extend({
    name: z.string().regex(/^[a-z0-9][a-z0-9-]{0,63}$/),
    version: z.string().regex(MARKET_VERSION_PATTERN),
    operationId: z.string().min(1).max(128)
  })
)

export type MarketCatalogQuery = z.infer<typeof MarketCatalogParams>
export type MarketSkillInstall = z.infer<typeof MarketSkillInstallParams>

export type MarketCatalogItem = {
  name: string
  description: string | null
  version?: string
}

export type MarketCatalogPage = { packages: MarketCatalogItem[]; nextPage: number | null }

export type MarketRelease = MarketCatalogItem & { version: string }

export type MarketConnector = MarketRelease & { url: string; transport: 'streamable-http' }
