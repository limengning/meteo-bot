import { Bot, Loader2, Lock, LockOpen } from 'lucide-react'
import { UnsealedCredentialNotice } from '@/components/provider-accounts/UnsealedCredentialNotice'
import { Badge } from '@/components/ui/badge'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'
import {
  Select,
  SelectContent,
  SelectItem,
  SelectTrigger,
  SelectValue
} from '@/components/ui/select'
import { useDeepSeekCredentials } from '../../accounts/usage/use-deepseek-credentials'
import { SettingsGroup } from '../../section-layout/SettingsGroup'
import { SettingsRow } from '../../form-controls/SettingsFormControls'
import { appStoreActions } from '@/store/actions'
import { useTranslate } from '@/i18n/use-translate'
import {
  PI_DEEPSEEK_MODELS,
  PI_DEFAULT_DEEPSEEK_MODEL,
  type PiDeepseekModel
} from '../../../../../../shared/pi/pi-provider-config'
import type { GlobalSettings } from '../../../../../../shared/settings/global-settings-types'

const DEEPSEEK_API_KEYS_URL = 'https://platform.deepseek.com/api_keys'

const MODEL_LABELS: Record<PiDeepseekModel, string> = {
  'deepseek-flash': 'DeepSeek V4.1 Flash',
  'deepseek-v4-pro': 'DeepSeek V4 Pro'
}

/** The built-in Pi's provider: the shared DeepSeek key plus the new-chat default model. */
export function PiProviderSection({ settings }: { settings: GlobalSettings }): React.JSX.Element {
  const t = useTranslate()
  const credentials = useDeepSeekCredentials(undefined)
  const { status, apiKeyDraft, setApiKeyDraft, saved, credentialBusy, saveApiKey, clearApiKey } =
    credentials
  const apiKeyConfigured = status?.apiKeyConfigured === true
  const envKeyConfigured = status?.envKeyConfigured === true
  const configured = apiKeyConfigured || envKeyConfigured
  const model = settings.piDefaultModel ?? PI_DEFAULT_DEEPSEEK_MODEL
  return (
    <SettingsGroup
      title={
        <span className="flex items-center gap-2">
          <Bot className="size-[18px]" />
          {t('settings.pi.title', 'Built-in agent')}
        </span>
      }
      description={t(
        'settings.pi.description',
        'The built-in agent runs on DeepSeek’s OpenAI-compatible API (api.deepseek.com).'
      )}
      bodyClassName="py-4"
    >
      <SettingsRow
        alignTop
        label={t('auto.components.settings.DeepSeekAccountsSection.keyTitle', 'API key')}
        description={
          configured
            ? apiKeyConfigured
              ? t(
                  'settings.pi.keyDescription',
                  'Saved on this computer and injected into the built-in agent. The same key is edited under Accounts → DeepSeek API.'
                )
              : t('settings.pi.keyEnvDescription', 'Using DEEPSEEK_API_KEY from the environment.')
            : t(
                'settings.pi.keyMissingDescription',
                'Without a key, the built-in agent has no DeepSeek access and new chats cannot answer.'
              )
        }
        htmlFor="pi-deepseek-api-key"
        control={
          <div className="flex flex-col gap-2">
            <div className="flex items-center gap-2">
              <Badge variant={apiKeyConfigured ? 'secondary' : 'outline'}>
                {apiKeyConfigured ? <Lock className="size-3" /> : <LockOpen className="size-3" />}
                {apiKeyConfigured
                  ? t('auto.components.settings.DeepSeekAccountsSection.saved', 'Saved')
                  : t('auto.components.settings.DeepSeekAccountsSection.notSaved', 'Not saved')}
              </Badge>
              <a
                href={DEEPSEEK_API_KEYS_URL}
                target="_blank"
                rel="noopener noreferrer"
                className="inline-flex items-center gap-1 text-xs text-muted-foreground hover:text-foreground"
              >
                {t('auto.components.settings.DeepSeekAccountsSection.consoleLink', 'Get API key')}
              </a>
            </div>
            <UnsealedCredentialNotice
              protection={status?.apiKeyProtection ?? null}
              credentialName={t(
                'auto.components.settings.DeepSeekAccountsSection.title',
                'DeepSeek API'
              )}
            />
            <div className="flex gap-2">
              <Input
                id="pi-deepseek-api-key"
                type="password"
                disabled={credentialBusy}
                value={apiKeyDraft}
                onChange={(event) => {
                  saved.clear()
                  setApiKeyDraft(event.target.value)
                }}
                placeholder={t(
                  'auto.components.settings.DeepSeekAccountsSection.keyPlaceholder',
                  'Paste your DeepSeek API key (sk-...)'
                )}
                spellCheck={false}
                className="flex-1"
              />
              <Button
                size="xs"
                onClick={() => void saveApiKey()}
                disabled={credentialBusy || apiKeyDraft.trim().length === 0}
                className="shrink-0"
              >
                {credentialBusy ? <Loader2 className="size-3 animate-spin" /> : null}
                {apiKeyConfigured
                  ? t('auto.components.settings.DeepSeekAccountsSection.replace', 'Replace')
                  : t('auto.components.settings.DeepSeekAccountsSection.save', 'Save')}
              </Button>
              {apiKeyConfigured ? (
                <Button
                  variant="ghost"
                  size="xs"
                  onClick={() => void clearApiKey()}
                  disabled={credentialBusy}
                  className="shrink-0"
                >
                  {t('auto.components.settings.DeepSeekAccountsSection.forgetKey', 'Forget key')}
                </Button>
              ) : null}
            </div>
            {saved.statusRegion}
          </div>
        }
      />
      <SettingsRow
        label={t('settings.pi.defaultModel', 'Default model')}
        description={t(
          'settings.pi.defaultModelDescription',
          'The model a new chat starts with; the model picker and saved choices still override it.'
        )}
        htmlFor="pi-default-model"
        setting="piDefaultModel"
        control={
          <Select
            value={model}
            onValueChange={(next) => {
              void appStoreActions.updateSettings({ piDefaultModel: next as PiDeepseekModel })
            }}
          >
            <SelectTrigger id="pi-default-model" size="sm" className="w-56">
              <SelectValue />
            </SelectTrigger>
            <SelectContent>
              {PI_DEEPSEEK_MODELS.map((option) => (
                <SelectItem key={option} value={option}>
                  {MODEL_LABELS[option]}
                  {option === PI_DEFAULT_DEEPSEEK_MODEL
                    ? ` (${t('settings.pi.bundledDefault', 'default')})`
                    : ''}
                </SelectItem>
              ))}
            </SelectContent>
          </Select>
        }
      />
    </SettingsGroup>
  )
}
