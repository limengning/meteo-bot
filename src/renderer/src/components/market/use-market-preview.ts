import { useEffect, useState } from 'react'
import type {
  MarketCatalogItem,
  MarketConnector,
  MarketRelease
} from '#shared/rpc-contract/market/market-params'
import type { RuntimeClientTarget } from '#shared/remote-runtime/host-catalog/runtime-client-target'
import { useTranslate } from '@/i18n/use-translate'
import { callRuntimeRpc } from '@/runtime/rpc/calls/runtime-rpc-call'
import { RuntimeRpcCallError } from '@/runtime/rpc/calls/runtime-rpc-result'

type Preview =
  | { status: 'loading' }
  | { status: 'ready'; release: MarketRelease | MarketConnector }
  | { status: 'failed'; error: unknown }

export type MarketSelection = { target: RuntimeClientTarget; item: MarketCatalogItem }

export function useMarketPreview(
  kind: 'skill' | 'connector',
  selection: MarketSelection | null
): Preview {
  const [result, setResult] = useState<{ selection: MarketSelection; value: Preview } | null>(null)
  useEffect(() => {
    if (!selection) {
      return
    }
    const { target, item } = selection
    const controller = new AbortController()
    const options = { signal: controller.signal, timeoutMs: 20_000, wake: true }
    const request =
      kind === 'skill'
        ? callRuntimeRpc(target, 'market.skill', { name: item.name }, options)
        : callRuntimeRpc(
            target,
            'market.connector',
            { name: item.name, version: item.version },
            options
          )
    void request.then(
      (release) => {
        if (!controller.signal.aborted) {
          setResult({ selection, value: { status: 'ready', release } })
        }
      },
      (error: unknown) => {
        if (!controller.signal.aborted) {
          setResult({ selection, value: { status: 'failed', error } })
        }
      }
    )
    return () => controller.abort()
  }, [kind, selection])
  return result?.selection === selection ? result.value : { status: 'loading' }
}

export function useMarketErrorMessage(): (error: unknown, fallback: string) => string {
  const t = useTranslate()
  return (error, fallback) => {
    if (error instanceof RuntimeRpcCallError) {
      if (error.code === 'method_not_found' || error.code === 'rpc_method_not_found') {
        return t('market.updateHost', 'Update the selected host to use the marketplace.')
      }
      if (error.code === 'forbidden') {
        return t(
          'market.permissionRequired',
          'This connection does not have permission for this action.'
        )
      }
    }
    if (error instanceof Error && error.message.includes('market-http-404')) {
      return t(
        'market.noLongerAvailable',
        'This release is no longer available in the marketplace.'
      )
    }
    return fallback
  }
}
