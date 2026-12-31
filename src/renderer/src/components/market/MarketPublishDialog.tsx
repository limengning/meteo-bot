import { useId, useRef, useState, type FormEvent } from 'react'
import { ExternalLink, Loader2, Upload } from 'lucide-react'
import {
  MARKET_SKILL_UPLOAD_MAX_BYTES,
  type MarketPublicationApi,
  type MarketPublicationError,
  type MarketPublicationKind,
  type MarketPublicationResult,
  type MarketPublishedRelease
} from '#shared/market/market-publication'
import {
  MARKET_NAME_PATTERN,
  MARKET_VERSION_PATTERN
} from '#shared/rpc-contract/market/market-params'
import {
  OrcaSignInButton,
  OrcaSignInWaitNotice
} from '@/components/orca-profiles/OrcaSignInProgress'
import { openCloudConsoleHome } from '@/components/settings/accounts/orca/OrcaConsoleRow'
import { Button } from '@/components/ui/button'
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
  DialogTrigger
} from '@/components/ui/dialog'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { Textarea } from '@/components/ui/textarea'
import { useTranslate } from '@/i18n/use-translate'
import { useAppStoreKey } from '@/store/use-app-store-keys'
import { marketPublicationError } from './market-publication-error'

async function publishSubmission(
  publish: () => Promise<MarketPublicationResult>,
  onPublished: (publication: MarketPublicationResult) => void,
  fail: (code: MarketPublicationError) => void,
  finish: () => void
): Promise<void> {
  try {
    const publication = await publish()
    onPublished(publication)
  } catch {
    fail('publish_unconfirmed')
  } finally {
    finish()
  }
}

export function MarketPublishDialog({
  kind,
  api,
  onPublished
}: {
  kind: MarketPublicationKind
  api: MarketPublicationApi
  onPublished: (release: MarketPublishedRelease) => void
}): React.JSX.Element {
  const t = useTranslate()
  const title =
    kind === 'skill'
      ? t('market.publish.skill', 'Publish skill')
      : t('market.publish.connector', 'Publish connector')
  const [open, setOpen] = useState(false)
  const [busy, setBusy] = useState(false)
  return (
    <Dialog open={open} onOpenChange={(next) => !busy && setOpen(next)}>
      <DialogTrigger asChild>
        <Button type="button" variant="outline" size="sm">
          <Upload />
          {title}
        </Button>
      </DialogTrigger>
      <DialogContent size="form" surface="security" scrollable busy={busy}>
        <DialogHeader>
          <DialogTitle>{title}</DialogTitle>
          <DialogDescription>
            {t(
              'market.publish.public',
              'Your release will be listed in the public imeteo marketplace.'
            )}
          </DialogDescription>
        </DialogHeader>
        {open ? (
          <MarketPublishForm
            kind={kind}
            title={title}
            api={api}
            busy={busy}
            setBusy={setBusy}
            onClose={() => setOpen(false)}
            onPublished={onPublished}
          />
        ) : null}
      </DialogContent>
    </Dialog>
  )
}

function MarketPublishForm({
  kind,
  title,
  api,
  busy,
  setBusy,
  onClose,
  onPublished
}: {
  kind: MarketPublicationKind
  title: string
  api: MarketPublicationApi
  busy: boolean
  setBusy: (busy: boolean) => void
  onClose: () => void
  onPublished: (release: MarketPublishedRelease) => void
}): React.JSX.Element {
  const t = useTranslate()
  const id = useId()
  const auth = useAppStoreKey('orcaProfileAuthStatus')
  const [result, setResult] = useState<MarketPublicationResult | null>(null)
  const [showConsole, setShowConsole] = useState(false)
  const [reading, setReading] = useState(false)
  const pending = useRef(false)
  const error = result?.status === 'failed' ? result.code : null
  const skill = kind === 'skill'
  const account = auth?.state === 'connected' && error !== 'sign_in_required' ? auth.cloud : null
  const fail = (code: MarketPublicationError): void => setResult({ status: 'failed', code })

  const submit = async (event: FormEvent<HTMLFormElement>): Promise<void> => {
    event.preventDefault()
    if (!account || !auth || pending.current) {
      return
    }
    const fields = new FormData(event.currentTarget)
    const version = String(fields.get('version') ?? '').trim()
    const name = String(fields.get('name') ?? '').trim()
    const url = String(fields.get('url') ?? '').trim()
    const archive = fields.get('archive')
    if (!MARKET_VERSION_PATTERN.test(version)) {
      return fail('invalid_version')
    }
    if (!skill && !MARKET_NAME_PATTERN.test(name)) {
      return fail('invalid_name')
    }
    if (!skill) {
      const endpoint = URL.parse(url)
      if (
        !endpoint ||
        endpoint.protocol !== 'https:' ||
        /[\s\\?#]/.test(url) ||
        endpoint.username ||
        endpoint.password
      ) {
        return fail('invalid_endpoint')
      }
    }
    if (skill && (!(archive instanceof File) || !archive.size || !/\.zip$/i.test(archive.name))) {
      return fail('invalid_zip')
    }
    if (archive instanceof File && archive.size > MARKET_SKILL_UPLOAD_MAX_BYTES) {
      return fail('package_too_large')
    }
    const identity = { profileId: auth.activeProfileId, userId: account.userId, version }
    pending.current = true
    setBusy(true)
    setResult(null)
    await publishSubmission(
      async () => {
        if (skill && archive instanceof File) {
          setReading(true)
          const bytes = await archive.arrayBuffer().catch(() => null)
          setReading(false)
          if (!bytes) {
            return { status: 'failed', code: 'invalid_zip' }
          }
          return api.publish({
            ...identity,
            kind,
            archive: bytes,
            commitMsg: String(fields.get('commitMsg') ?? '')
          })
        }
        return api.publish({
          ...identity,
          kind: 'connector',
          name,
          url,
          description: String(fields.get('description') ?? '')
        })
      },
      (publication) => {
        setResult(publication)
        if (publication.status === 'published') {
          onPublished(publication.release)
        }
      },
      fail,
      () => {
        pending.current = false
        setBusy(false)
      }
    )
  }

  if (result?.status === 'published') {
    const { name, version } = result.release
    return (
      <>
        <p role="status" className="text-sm wrap-anywhere">
          {t('market.publish.published', 'Published {{name}} · Version {{version}}', {
            name,
            version
          })}
        </p>
        <DialogFooter>
          <Button onClick={onClose}>{t('market.publish.viewMarket', 'View in marketplace')}</Button>
        </DialogFooter>
      </>
    )
  }

  if (!account && !busy) {
    return (
      <>
        <p className="text-sm text-muted-foreground">
          {auth?.configured === false
            ? t(
                'market.publish.errors.unavailable',
                'Publishing is not available for this account service or marketplace.'
              )
            : t(
                'market.publish.signInHint',
                'Sign in with your imeteo website account to publish.'
              )}
        </p>
        <OrcaSignInWaitNotice />
        <DialogFooter>
          <Button variant="ghost" onClick={onClose}>
            {t('market.publish.cancel', 'Cancel')}
          </Button>
          {auth?.configured ? (
            <OrcaSignInButton onConnected={() => setResult(null)}>
              {t('market.publish.signIn', 'Sign in to imeteo')}
            </OrcaSignInButton>
          ) : null}
        </DialogFooter>
      </>
    )
  }

  const checkConsole = error === 'publish_unconfirmed' || error === 'publish_in_progress'
  return (
    <form className="space-y-3" onSubmit={(event) => void submit(event)}>
      <p className="text-sm wrap-anywhere text-muted-foreground">
        {t('market.publish.account', 'Publishing account: {{email}}', {
          email: account?.email ?? ''
        })}
      </p>
      <fieldset disabled={busy || checkConsole} className="min-w-0 space-y-3">
        {skill ? (
          <div className="space-y-2">
            <Label htmlFor={`${id}-archive`}>
              {t('market.publish.archive', 'Skill package (ZIP)')}
            </Label>
            <Input
              id={`${id}-archive`}
              name="archive"
              type="file"
              accept=".zip,application/zip"
              aria-describedby={`${id}-archive-hint`}
              aria-invalid={
                error === 'invalid_zip' ||
                error === 'package_too_large' ||
                error === 'invalid_skill_manifest'
              }
              required
              onChange={() => setResult(null)}
            />
            <p id={`${id}-archive-hint`} className="text-xs text-muted-foreground">
              {t(
                'market.publish.archiveHint',
                'Include one SKILL.md with a name in its frontmatter. ZIP limit: {{size}} MiB.',
                {
                  size: MARKET_SKILL_UPLOAD_MAX_BYTES / (1024 * 1024)
                }
              )}
            </p>
          </div>
        ) : (
          <div className="space-y-2">
            <Label htmlFor={`${id}-name`}>{t('market.publish.name', 'Connector name')}</Label>
            <Input
              id={`${id}-name`}
              name="name"
              maxLength={128}
              required
              aria-invalid={error === 'invalid_name' || error === 'name_taken'}
            />
          </div>
        )}
        <div className="space-y-2">
          <Label htmlFor={`${id}-version`}>{t('market.publish.version', 'Version')}</Label>
          <Input
            id={`${id}-version`}
            name="version"
            maxLength={32}
            placeholder="1.0.0"
            required
            aria-invalid={error === 'invalid_version'}
          />
        </div>
        {skill ? (
          <div className="space-y-2">
            <Label htmlFor={`${id}-notes`}>
              {t('market.publish.notes', 'Release notes (optional)')}
            </Label>
            <Input id={`${id}-notes`} name="commitMsg" maxLength={200} />
          </div>
        ) : (
          <>
            <div className="space-y-2">
              <Label htmlFor={`${id}-url`}>{t('market.publish.url', 'HTTPS MCP endpoint')}</Label>
              <Input
                id={`${id}-url`}
                name="url"
                type="url"
                maxLength={2048}
                placeholder="https://weather.example.com/mcp"
                required
                aria-describedby={`${id}-url-hint`}
                aria-invalid={error === 'invalid_endpoint'}
              />
              <p id={`${id}-url-hint`} className="text-xs text-muted-foreground">
                {t(
                  'market.publish.urlHint',
                  'Use a publicly reachable Streamable HTTP endpoint. The address is public; leave out passwords, tokens, and query parameters.'
                )}
              </p>
            </div>
            <div className="space-y-2">
              <Label htmlFor={`${id}-description`}>
                {t('market.publish.description', 'Public description (optional)')}
              </Label>
              <Textarea id={`${id}-description`} name="description" maxLength={2000} rows={2} />
            </div>
          </>
        )}
      </fieldset>
      {error ? (
        <p role="alert" className="text-sm text-destructive">
          {marketPublicationError(t, error)}
        </p>
      ) : null}
      {busy ? (
        <p role="status" className="flex items-center gap-2 text-sm text-muted-foreground">
          <Loader2 className="size-4 shrink-0 animate-spin motion-reduce:animate-none" />
          {reading
            ? t('market.publish.reading', 'Reading the ZIP package…')
            : skill
              ? t('market.publish.waitSkill', 'Uploading and waiting for platform review…')
              : t('market.publish.waitConnector', 'Submitting the connector to the platform…')}
        </p>
      ) : null}
      <DialogFooter>
        <Button type="button" variant="ghost" disabled={busy} onClick={onClose}>
          {t('market.publish.cancel', 'Cancel')}
        </Button>
        {checkConsole ? (
          <Button
            type="button"
            disabled={showConsole}
            onClick={() => {
              setShowConsole(true)
              void openCloudConsoleHome(t).finally(() => setShowConsole(false))
            }}
          >
            {t('market.publish.console', 'Open developer console')}
            <ExternalLink />
          </Button>
        ) : (
          <Button type="submit" disabled={busy}>
            {title}
          </Button>
        )}
      </DialogFooter>
    </form>
  )
}
