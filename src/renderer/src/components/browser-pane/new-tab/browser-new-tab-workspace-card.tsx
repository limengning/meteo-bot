import { useState } from 'react'
import { ChevronRight } from 'lucide-react'
import { useTranslate } from '@/i18n/use-translate'
import { cn } from '@/lib/class-names'
import type { RuntimeClientTarget } from '../../../../../shared/remote-runtime/host-catalog/runtime-client-target'
import { BrowserNewTabServerRow } from './browser-new-tab-server-row'
import type { BrowserNewTabServers } from './use-browser-new-tab-servers'

export function BrowserNewTabWorkspaceCard({
  servers,
  runtimeTarget,
  openServersInPlace,
  onOpenUrl
}: {
  servers: BrowserNewTabServers
  runtimeTarget: RuntimeClientTarget | null
  openServersInPlace: boolean
  onOpenUrl: (url: string) => void
}): React.JSX.Element {
  const t = useTranslate()
  const [othersOpen, setOthersOpen] = useState(false)
  const own = runtimeTarget ? servers.own : []
  const others = runtimeTarget ? servers.others : []
  const serverRow = (server: BrowserNewTabServers['own'][number], showOwner: boolean) =>
    runtimeTarget ? (
      <BrowserNewTabServerRow
        key={`${server.port.connectHost}:${server.port.port}`}
        server={server}
        runtimeTarget={runtimeTarget}
        openInPlace={openServersInPlace}
        showOwner={showOwner}
        onOpenUrl={onOpenUrl}
      />
    ) : null

  return (
    <div className="flex flex-col gap-1.5">
      {own.length > 0 ? (
        <div className="flex flex-col gap-0.5 rounded-2xl border border-border bg-card p-1.5">
          {own.map((server) => serverRow(server, false))}
        </div>
      ) : null}
      {others.length > 0 ? (
        <>
          <button
            type="button"
            aria-expanded={othersOpen}
            onClick={() => setOthersOpen((open) => !open)}
            className="flex w-fit items-center gap-1.5 rounded-md px-2 py-1 text-xs text-muted-foreground outline-none hover:text-foreground focus-visible:ring-2 focus-visible:ring-ring"
          >
            {t('browser.newTab.runningElsewhere', '{{count}} running in other workspaces', {
              count: others.length
            })}
            <ChevronRight
              className={cn('size-3.5 transition-transform motion-reduce:transition-none', {
                'rotate-90': othersOpen
              })}
            />
          </button>
          {othersOpen ? (
            <div className="flex flex-col gap-px">
              {others.map((server) => serverRow(server, true))}
            </div>
          ) : null}
        </>
      ) : null}
    </div>
  )
}
