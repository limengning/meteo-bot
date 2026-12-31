import { useEffect, useState } from 'react'
import { ChevronLeft, ChevronRight, Loader2, Search } from 'lucide-react'
import type {
  MarketCatalogItem,
  MarketCatalogPage,
  MarketCatalogQuery
} from '#shared/rpc-contract/market/market-params'
import type { RuntimeClientTarget } from '#shared/remote-runtime/host-catalog/runtime-client-target'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'
import { useTranslate } from '@/i18n/use-translate'
import { callRuntimeRpc } from '@/runtime/rpc/calls/runtime-rpc-call'
import { MarketPublishDialog } from './MarketPublishDialog'
import { useMarketErrorMessage } from './use-market-preview'
import { skillDisplayText } from '@/lib/skills/skill-display-text'

export function MarketCatalog({
  kind,
  target,
  initialQuery = '',
  onSelect
}: {
  kind: MarketCatalogQuery['kind']
  target: RuntimeClientTarget
  initialQuery?: string
  onSelect: (item: MarketCatalogItem) => void
}): React.JSX.Element {
  const t = useTranslate()
  const errorMessage = useMarketErrorMessage()
  const [query, setQuery] = useState(initialQuery)
  const [search, setSearch] = useState({ query: initialQuery, page: 1 })
  const [outcome, setOutcome] = useState<{
    target: RuntimeClientTarget
    search: typeof search
    result?: MarketCatalogPage
    error?: { value: unknown }
  } | null>(null)
  const current = outcome?.target === target && outcome.search === search ? outcome : null
  const page = search.page
  const publishApi = window.api.market

  useEffect(() => {
    const controller = new AbortController()
    void callRuntimeRpc(
      target,
      'market.catalog',
      { kind, ...search },
      {
        signal: controller.signal,
        timeoutMs: 20_000,
        wake: true
      }
    ).then(
      (result) => {
        if (!controller.signal.aborted) {
          setOutcome({ target, search, result })
        }
      },
      (error: unknown) => {
        if (!controller.signal.aborted) {
          setOutcome({ target, search, error: { value: error } })
        }
      }
    )
    return () => controller.abort()
  }, [kind, search, target])

  const searchLabel =
    kind === 'skill'
      ? t('auto.components.skills.market.search', 'Search skills')
      : t('market.connectors.search', 'Search connectors')
  const domesticQueries: { label: string; query: string }[] = []

  return (
    <div className="flex min-h-0 flex-1 flex-col gap-3">
      <div className="flex flex-wrap items-center gap-2">
        <form
          className="flex min-w-44 flex-1 items-center gap-2"
          onSubmit={(event) => {
            event.preventDefault()
            setSearch({ query: query.trim(), page: 1 })
          }}
        >
          <Input
            autoFocus
            className="min-w-0"
            value={query}
            maxLength={128}
            onChange={(event) => setQuery(event.target.value)}
            placeholder={searchLabel}
            aria-label={searchLabel}
          />
          <Button type="submit" variant="outline" size="sm">
            <Search />
            {t('market.search', 'Search')}
          </Button>
        </form>
        {domesticQueries.length > 0 ? (
          <div className="flex flex-wrap items-center gap-2">
            {domesticQueries.map((item) => (
              <Button
                key={item.query}
                type="button"
                variant="outline"
                size="sm"
                onClick={() => {
                  setQuery(item.query)
                  setSearch({ query: item.query, page: 1 })
                }}
              >
                {item.label}
              </Button>
            ))}
          </div>
        ) : null}
        {publishApi ? (
          <MarketPublishDialog
            kind={kind}
            api={publishApi}
            onPublished={({ name }) => {
              setQuery(name)
              setSearch({ query: name, page: 1 })
            }}
          />
        ) : null}
      </div>
      <div className="scrollbar-sleek min-h-0 flex-1 overflow-y-auto" aria-busy={!current}>
        {!current ? (
          <p
            role="status"
            className="flex items-center justify-center gap-2 py-8 text-sm text-muted-foreground"
          >
            <Loader2 className="size-4 animate-spin motion-reduce:animate-none" />
            {t('market.loading', 'Loading marketplace…')}
          </p>
        ) : current.error ? (
          <p role="alert" className="py-8 text-center text-sm text-destructive">
            {errorMessage(
              current.error.value,
              t('auto.components.skills.market.loadFailed', 'Failed to load the marketplace.')
            )}
          </p>
        ) : current.result?.packages.length ? (
          <ul className="divide-y divide-border" key={page}>
            {current.result.packages.map((item) => (
              <li key={item.name} className="flex items-center gap-3 px-1 py-3">
                <div className="min-w-0 flex-1">
                  <p
                    className="truncate text-sm font-medium"
                    title={skillDisplayText(item.name) ?? item.name}
                  >
                    {skillDisplayText(item.name) ?? item.name}
                  </p>
                  {item.description ? (
                    <p className="line-clamp-2 text-xs break-words text-muted-foreground">
                      {skillDisplayText(item.description)}
                    </p>
                  ) : null}
                </div>
                <Button
                  size="sm"
                  variant="outline"
                  aria-label={t('market.reviewItem', 'Review {{name}}', {
                    name: skillDisplayText(item.name) ?? item.name
                  })}
                  onClick={() => onSelect(item)}
                >
                  {t('market.review', 'Review')}
                </Button>
              </li>
            ))}
          </ul>
        ) : (
          <p role="status" className="py-8 text-center text-sm text-muted-foreground">
            {t('market.empty', 'No results on this page.')}
          </p>
        )}
      </div>
      {page > 1 || current?.result?.nextPage ? (
        <div className="flex items-center justify-end gap-2">
          <Button
            variant="ghost"
            size="sm"
            disabled={page <= 1}
            onClick={() => setSearch({ ...search, page: page - 1 })}
          >
            <ChevronLeft />
            {t('market.previousPage', 'Previous')}
          </Button>
          <span className="text-xs text-muted-foreground">
            {t('market.page', 'Page {{page}}', { page })}
          </span>
          <Button
            variant="ghost"
            size="sm"
            disabled={!current?.result?.nextPage}
            onClick={() => setSearch({ ...search, page: page + 1 })}
          >
            {t('market.nextPage', 'Next')}
            <ChevronRight />
          </Button>
        </div>
      ) : null}
    </div>
  )
}
