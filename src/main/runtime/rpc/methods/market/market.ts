import {
  MarketCatalogParams,
  MarketConnectorParams,
  MarketDetailParams,
  MarketSkillInstallParams
} from '#shared/rpc-contract/market/market-params'
import {
  fetchMarketCatalog,
  fetchMarketConnector,
  fetchMarketSkill
} from '../../../../market/market-client'
import { defineMethod } from '../../core'

export const MARKET_METHODS = [
  defineMethod({
    name: 'market.catalog',
    permission: 'workspace',
    share: 'not-shared',
    callers: { phone: 'refused', teammate: 'refused' },
    params: MarketCatalogParams,
    handler: (params, { signal }) => fetchMarketCatalog(params, signal)
  }),
  defineMethod({
    name: 'market.skill',
    permission: 'workspace',
    share: 'not-shared',
    callers: { phone: 'refused', teammate: 'refused' },
    params: MarketDetailParams,
    handler: ({ name }, { signal }) => fetchMarketSkill(name, signal)
  }),
  defineMethod({
    name: 'market.connector',
    permission: 'workspace',
    share: 'not-shared',
    callers: { phone: 'refused', teammate: 'refused' },
    params: MarketConnectorParams,
    handler: ({ name, version }, { signal }) => fetchMarketConnector(name, version, signal)
  }),
  defineMethod({
    name: 'market.installSkill',
    permission: 'skills-admin',
    share: 'not-shared',
    callers: { phone: 'refused', teammate: 'refused' },
    params: MarketSkillInstallParams,
    handler: async (params, { runtime, signal }) => {
      const { installMarketSkill } = await import('../../../../market/market-install')
      return installMarketSkill(runtime, params, signal)
    }
  })
]
