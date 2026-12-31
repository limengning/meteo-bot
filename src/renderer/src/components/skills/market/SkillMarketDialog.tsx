import { useState } from 'react'
import { Download, Loader2, Store } from 'lucide-react'
import type { RuntimeClientTarget } from '#shared/remote-runtime/host-catalog/runtime-client-target'
import { createNonSecureContextUuid } from '#shared/identifiers/non-secure-context-uuid'
import { MarketCatalog } from '@/components/market/MarketCatalog'
import {
  useMarketErrorMessage,
  useMarketPreview,
  type MarketSelection
} from '@/components/market/use-market-preview'
import { Button } from '@/components/ui/button'
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogTitle
} from '@/components/ui/dialog'
import { INSTALLED_AGENT_SKILLS_CHANGED_EVENT } from '@/hooks/skills/discovery/installed-agent-skills-change-event'
import { useTranslate } from '@/i18n/use-translate'
import { callRuntimeRpc } from '@/runtime/rpc/calls/runtime-rpc-call'
import { skillInstallResultLabel } from '../installation/skill-install-result-label'
import { skillDisplayText } from '@/lib/skills/skill-display-text'

function SkillMarketView({
  target,
  hostLabel,
  preselectName,
  installing,
  setInstalling,
  onClose
}: {
  target: RuntimeClientTarget
  hostLabel: string
  preselectName: string | null
  installing: boolean
  setInstalling: (busy: boolean) => void
  onClose: () => void
}): React.JSX.Element {
  const t = useTranslate()
  const errorMessage = useMarketErrorMessage()
  const [selection, setSelection] = useState<MarketSelection | null>(null)
  const [outcome, setOutcome] = useState<{
    selection: MarketSelection
    complete: boolean
    message: string
  } | null>(null)
  const selected = selection?.target === target ? selection : null
  const preview = useMarketPreview('skill', selected)
  const detail = preview.status === 'ready' ? preview.release : null
  const result = outcome?.selection === selected ? outcome : null

  const install = async (): Promise<void> => {
    if (!selected || !detail || installing || result?.complete) {
      return
    }
    setInstalling(true)
    setOutcome(null)
    void callRuntimeRpc(
      selected.target,
      'market.installSkill',
      {
        name: detail.name,
        version: detail.version,
        operationId: createNonSecureContextUuid()
      },
      { timeoutMs: 5 * 60_000, wake: true }
    )
      .then((installed) => {
        const changed =
          installed.status === 'installed' ||
          installed.status === 'updated' ||
          installed.status === 'partial'
        if (changed) {
          window.dispatchEvent(new Event(INSTALLED_AGENT_SKILLS_CHANGED_EVENT))
        }
        setOutcome({
          selection: selected,
          complete: changed || installed.status === 'unchanged',
          message:
            installed.status === 'conflict'
              ? t(
                  'market.skillConflict',
                  'A local skill with this name has changes or is not managed here. It was not replaced.'
                )
              : skillInstallResultLabel(installed, t)
        })
      })
      .catch((error: unknown) => {
        setOutcome({
          selection: selected,
          complete: false,
          message: errorMessage(
            error,
            t('auto.components.skills.market.installFailed', 'Install failed')
          )
        })
      })
      .finally(() => {
        setInstalling(false)
      })
  }

  return (
    <>
      <div className={selected ? 'hidden' : 'flex min-h-0 flex-1 flex-col'}>
        <MarketCatalog
          kind="skill"
          target={target}
          initialQuery={preselectName ?? ''}
          onSelect={(item) => setSelection({ target, item })}
        />
      </div>
      {selected ? (
        <>
          <section className="scrollbar-sleek min-h-0 flex-1 space-y-3 overflow-y-auto">
            <h3 className="text-sm font-medium wrap-anywhere">
              {skillDisplayText(selected.item.name) ?? selected.item.name}
            </h3>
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
            ) : (
              <>
                {preview.release.description ? (
                  <p className="text-sm break-words">
                    {skillDisplayText(preview.release.description)}
                  </p>
                ) : null}
                <p className="text-sm text-muted-foreground">
                  {t('market.skillTarget', 'Version {{version}} · Install globally on {{host}}', {
                    version: preview.release.version,
                    host: hostLabel
                  })}
                </p>
                <p className="rounded-md border border-border p-3 text-sm">
                  {t(
                    'market.skillTrust',
                    'Skills can contain instructions and scripts used by agents. Only install skills from publishers you trust.'
                  )}
                </p>
              </>
            )}
            {result ? (
              <p
                role={result.complete ? 'status' : 'alert'}
                className={result.complete ? 'text-sm' : 'text-sm text-destructive'}
              >
                {result.message}
              </p>
            ) : null}
          </section>
          <DialogFooter>
            <Button variant="ghost" disabled={installing} onClick={() => setSelection(null)}>
              {t('bots.apps.back', 'Back')}
            </Button>
            {result?.complete ? (
              <Button onClick={onClose}>{t('market.done', 'Done')}</Button>
            ) : (
              <Button disabled={!detail || installing} onClick={() => void install()}>
                {installing ? (
                  <Loader2 className="animate-spin motion-reduce:animate-none" />
                ) : (
                  <Download />
                )}
                {installing
                  ? t('auto.components.skills.market.installing', 'Installing…')
                  : t('auto.components.skills.market.install', 'Install')}
              </Button>
            )}
          </DialogFooter>
        </>
      ) : null}
    </>
  )
}

export function SkillMarketDialog({
  open,
  target,
  hostLabel,
  preselectName,
  onOpenChange
}: {
  open: boolean
  target: RuntimeClientTarget | null
  hostLabel: string | null
  preselectName: string | null
  onOpenChange: (open: boolean) => void
}): React.JSX.Element {
  const t = useTranslate()
  const [installing, setInstalling] = useState(false)
  return (
    <Dialog
      open={open}
      onOpenChange={(next) => {
        if (!installing) {
          onOpenChange(next)
        }
      }}
    >
      <DialogContent
        surface="security"
        showCloseButton={!installing}
        className="flex h-140 max-h-[calc(100dvh-2rem)] flex-col sm:max-w-xl"
      >
        <DialogTitle className="flex items-center gap-2">
          <Store className="size-4" />
          {t('auto.components.skills.market.title', 'Skill marketplace')}
        </DialogTitle>
        <DialogDescription>
          {t('market.skillDescription', 'Find skills published on the imeteo open platform.')}
        </DialogDescription>
        {open && target ? (
          <SkillMarketView
            target={target}
            hostLabel={hostLabel ?? t('market.thisComputer', 'This computer')}
            preselectName={preselectName}
            installing={installing}
            setInstalling={setInstalling}
            onClose={() => onOpenChange(false)}
          />
        ) : (
          <p role="status" className="text-sm text-muted-foreground">
            {t('market.waitForHost', 'Waiting for the skill host…')}
          </p>
        )}
      </DialogContent>
    </Dialog>
  )
}
