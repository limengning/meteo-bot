import type { IpcHandleRegistrar } from '../lazy-ipc-handle-group'
import { isFullTrustUIRendererMainFrame } from '../ui'
import { publishToMarket } from '../../market/market-publication'

export function registerMarketPublicationHandler(ipc: IpcHandleRegistrar): void {
  ipc.handle('market:publish', (event, input: unknown) => {
    if (!isFullTrustUIRendererMainFrame(event)) {
      throw new Error('Unauthorized market publication sender')
    }
    return publishToMarket(input)
  })
}
