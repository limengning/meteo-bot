import { useCallback, useEffect, useState } from 'react'
import { Download, Loader2, Store } from 'lucide-react'
import { Dialog, DialogContent, DialogTitle } from '@/components/ui/dialog'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'
import { useTranslate } from '@/i18n/use-translate'
import { SKILL_INSTALL_UPDATE_REQUIRED_MESSAGE } from '../../../../../shared/skills/capabilities/skill-install-capability'
import { createNonSecureContextUuid } from '../../../../../shared/identifiers/non-secure-context-uuid'
import type { MarketSkillItem } from '../../../../../shared/skills/sharing/skill-sharing-contract'

export function SkillMarketDialog({
  open,
  preselectName,
  onOpenChange
}: {
  open: boolean
  preselectName: string | null
  onOpenChange: (open: boolean) => void
}): React.JSX.Element {
  const t = useTranslate()
  const [query, setQuery] = useState('')
  const [items, setItems] = useState<MarketSkillItem[]>([])
  const [loading, setLoading] = useState(false)
  const [loadFailed, setLoadFailed] = useState(false)
  const [installing, setInstalling] = useState<string | null>(null)
  const [outcome, setOutcome] = useState<{ name: string; ok: boolean; message: string } | null>(
    null
  )

  const load = useCallback((keyword: string): void => {
    setLoading(true)
    setLoadFailed(false)
    window.api.skills
      .marketList(keyword)
      .then((result) => setItems(result.packages))
      .catch(() => setLoadFailed(true))
      .finally(() => setLoading(false))
  }, [])

  useEffect(() => {
    if (!open) {
      return
    }
    setQuery(preselectName ?? '')
    load(preselectName ?? '')
  }, [load, open, preselectName])

  const install = (name: string): void => {
    setInstalling(name)
    setOutcome(null)
    void window.api.skills
      .marketInstall({
        skillName: name,
        destination: { scope: 'global' },
        operationId: createNonSecureContextUuid()
      })
      .then((operation) => {
        if (operation.status === 'unsupported') {
          setOutcome({ name, ok: false, message: SKILL_INSTALL_UPDATE_REQUIRED_MESSAGE })
          return
        }
        if (operation.status === 'ok') {
          setOutcome({
            name,
            ok: true,
            message: t('auto.components.skills.market.installSuccess', 'Installed')
          })
          load(query)
          return
        }
        setOutcome({
          name,
          ok: false,
          message: t('auto.components.skills.market.installFailed', 'Install failed')
        })
      })
      .catch(() => {
        setInstalling(null)
        setOutcome({
          name,
          ok: false,
          message: t('auto.components.skills.market.installFailed', 'Install failed')
        })
      })
      .finally(() => setInstalling(null))
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="flex h-[560px] flex-col gap-3 sm:max-w-2xl">
        <DialogTitle className="flex items-center gap-2">
          <Store className="size-4" />
          {t('auto.components.skills.market.title', 'Skill marketplace')}
        </DialogTitle>
        <form
          className="flex gap-2"
          onSubmit={(event) => {
            event.preventDefault()
            load(query)
          }}
        >
          <Input
            value={query}
            onChange={(event) => setQuery(event.target.value)}
            placeholder={t('auto.components.skills.market.search', 'Search skills')}
          />
          <Button type="submit" variant="outline" size="sm">
            {t('auto.components.skills.SkillsPage.cb142070b4', 'Refresh')}
          </Button>
        </form>
        {loadFailed ? (
          <div className="py-8 text-center text-sm text-muted-foreground">
            {t('auto.components.skills.market.loadFailed', 'Failed to load the marketplace.')}
          </div>
        ) : loading ? (
          <div className="flex flex-1 items-center justify-center">
            <Loader2 className="size-5 animate-spin text-muted-foreground" />
          </div>
        ) : items.length === 0 ? (
          <div className="py-8 text-center text-sm text-muted-foreground">
            {t('auto.components.skills.market.empty', 'No skills found')}
          </div>
        ) : (
          <div className="scrollbar-sleek -mx-1 min-h-0 flex-1 overflow-y-auto px-1">
            {items.map((item) => (
              <div
                key={item.name}
                className="flex items-center gap-3 rounded-lg border border-transparent p-3 hover:bg-muted/60"
              >
                <div className="min-w-0 flex-1">
                  <div className="truncate text-sm font-medium">{item.name}</div>
                  {item.description ? (
                    <div className="truncate text-xs text-muted-foreground">{item.description}</div>
                  ) : null}
                </div>
                <Button size="sm" disabled={installing !== null} onClick={() => install(item.name)}>
                  {installing === item.name ? (
                    <>
                      <Loader2 className="size-3.5 animate-spin" />
                      {t('auto.components.skills.market.installing', 'Installing…')}
                    </>
                  ) : (
                    <>
                      <Download className="size-3.5" />
                      {t('auto.components.skills.market.install', 'Install')}
                    </>
                  )}
                </Button>
              </div>
            ))}
          </div>
        )}
        {outcome ? (
          <div
            className={`text-center text-xs ${outcome.ok ? 'text-emerald-600' : 'text-destructive'}`}
          >
            {outcome.name}: {outcome.message}
          </div>
        ) : null}
      </DialogContent>
    </Dialog>
  )
}
