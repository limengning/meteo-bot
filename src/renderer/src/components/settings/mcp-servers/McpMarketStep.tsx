import { useId, useState } from 'react'
import { Link2, Loader2 } from 'lucide-react'
import { MarketCatalog } from '@/components/market/MarketCatalog'
import {
  useMarketErrorMessage,
  useMarketPreview,
  type MarketSelection
} from '@/components/market/use-market-preview'
import { BotAppStepHeader } from '@/components/bots/apps/BotAppStepParts'
import { botToolErrorMessage } from '@/components/bots/tools/bot-tools-client'
import { Button } from '@/components/ui/button'
import { DialogDescription, DialogFooter, DialogTitle } from '@/components/ui/dialog'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { useTranslate } from '@/i18n/use-translate'
import type { McpServerView } from '@/runtime/mcp-servers/mcp-servers-client'
import { BOT_TOOL_NAME_PATTERN } from '#shared/bot-tools'
import type { RuntimeClientTarget } from '#shared/remote-runtime/host-catalog/runtime-client-target'
import { useSettingsHostLabel } from '../host-scope/use-host-setting'

export function McpMarketStep({
  target,
  servers,
  busy,
  onAdd,
  onBack,
  onClose
}: {
  target: RuntimeClientTarget
  servers: readonly McpServerView[]
  busy: boolean
  onAdd: (name: string, url: string) => Promise<void>
  onBack: () => void
  onClose: () => void
}): React.JSX.Element {
  const t = useTranslate()
  const errorMessage = useMarketErrorMessage()
  const host = useSettingsHostLabel(target)
  const fieldId = useId()
  const [selection, setSelection] = useState<MarketSelection | null>(null)
  const [alias, setAlias] = useState('')
  const [addError, setAddError] = useState<string | null>(null)
  const selected = selection?.target === target ? selection : null
  const preview = useMarketPreview('connector', selected)
  const detail = preview.status === 'ready' && 'url' in preview.release ? preview.release : null
  const name = alias.trim()
  const nameTaken = servers.some((server) => server.name.toLowerCase() === name.toLowerCase())
  const alreadyAdded =
    detail && servers.some((server) => server.transport === 'http' && server.detail === detail.url)
  const clear = (): void => {
    setSelection(null)
    setAddError(null)
  }

  return (
    <>
      {busy ? null : <BotAppStepHeader onBack={selected ? clear : onBack} onClose={onClose} />}
      <div className="flex min-h-0 flex-1 flex-col gap-3 px-6 pt-2 pb-6">
        <DialogTitle>{t('market.connectors.title', 'Connector marketplace')}</DialogTitle>
        <DialogDescription>
          {t(
            'market.connectors.description',
            'Find remote MCP services published on the imeteo open platform.'
          )}
        </DialogDescription>
        <div className={selected ? 'hidden' : 'flex min-h-0 flex-1 flex-col'}>
          <MarketCatalog
            kind="connector"
            target={target}
            onSelect={(item) => {
              setAlias(item.name.replaceAll('.', '-').slice(0, 64))
              setSelection({ target, item })
            }}
          />
        </div>
        {selected ? (
          <>
            <section
              className="scrollbar-sleek min-h-0 space-y-3 overflow-y-auto"
              aria-busy={preview.status === 'loading'}
            >
              <h3 className="text-sm font-medium wrap-anywhere">{selected.item.name}</h3>
              {preview.status === 'loading' ? (
                <p role="status" className="text-sm text-muted-foreground">
                  {t('market.loadingRelease', 'Reading release details…')}
                </p>
              ) : preview.status === 'failed' ? (
                <p role="alert" className="text-sm text-destructive">
                  {errorMessage(
                    preview.error,
                    t('market.releaseFailed', 'Could not load this release.')
                  )}
                </p>
              ) : detail ? (
                <>
                  {detail.description ? (
                    <p className="text-sm break-words">{detail.description}</p>
                  ) : null}
                  <p className="text-sm text-muted-foreground">
                    {t(
                      'market.connectors.target',
                      'Version {{version}} · Streamable HTTP · Add to {{host}}',
                      { version: detail.version, host }
                    )}
                  </p>
                  <p className="rounded-md border border-border p-3 font-mono text-xs wrap-anywhere select-text">
                    {detail.url}
                  </p>
                  <p className="text-sm text-muted-foreground">
                    {t(
                      'market.connectors.trust',
                      'Only add services you trust. Sign in or configure credentials separately if the service requires them.'
                    )}
                  </p>
                  <div className="space-y-2">
                    <Label htmlFor={fieldId}>
                      {t('market.connectors.localName', 'Name on this host')}
                    </Label>
                    <Input
                      id={fieldId}
                      value={alias}
                      maxLength={64}
                      disabled={busy || Boolean(alreadyAdded)}
                      aria-invalid={nameTaken || !BOT_TOOL_NAME_PATTERN.test(name)}
                      onChange={(event) => setAlias(event.target.value)}
                    />
                    {alreadyAdded ? (
                      <p role="status" className="text-sm text-muted-foreground">
                        {t(
                          'market.connectors.alreadyAdded',
                          'This address is already configured on this host.'
                        )}
                      </p>
                    ) : nameTaken ? (
                      <p role="alert" className="text-sm text-destructive">
                        {t(
                          'settings.mcpServers.custom.nameTaken',
                          'A server named {{name}} already exists. Choose another name.',
                          { name }
                        )}
                      </p>
                    ) : !BOT_TOOL_NAME_PATTERN.test(name) ? (
                      <p className="text-sm text-destructive">
                        {t(
                          'market.connectors.invalidName',
                          'Use letters, numbers, hyphens, or underscores, starting with a letter or number.'
                        )}
                      </p>
                    ) : null}
                  </div>
                </>
              ) : null}
              {addError ? (
                <p role="alert" className="text-sm text-destructive">
                  {addError}
                </p>
              ) : null}
            </section>
            <DialogFooter>
              <Button variant="ghost" disabled={busy} onClick={clear}>
                {t('bots.apps.back', 'Back')}
              </Button>
              <Button
                disabled={
                  !detail ||
                  busy ||
                  Boolean(alreadyAdded) ||
                  nameTaken ||
                  !BOT_TOOL_NAME_PATTERN.test(name)
                }
                onClick={() => {
                  if (!detail) {
                    return
                  }
                  setAddError(null)
                  void onAdd(name, detail.url).catch((error: unknown) =>
                    setAddError(botToolErrorMessage(error))
                  )
                }}
              >
                {busy ? <Loader2 className="animate-spin motion-reduce:animate-none" /> : <Link2 />}
                {busy ? t('market.connectors.adding', 'Adding…') : t('bots.apps.add', 'Add')}
              </Button>
            </DialogFooter>
          </>
        ) : null}
      </div>
    </>
  )
}
