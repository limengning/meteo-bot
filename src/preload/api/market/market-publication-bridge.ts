import { ipcRenderer } from 'electron'
import type { MarketPublicationApi } from '#shared/market/market-publication'

export const marketPublicationApi: MarketPublicationApi = {
  publish: (input) => ipcRenderer.invoke('market:publish', input)
}
