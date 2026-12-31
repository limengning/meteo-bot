// A bot's general settings, one subpage each: its agent and model, and its permissions.
import { useContext } from 'react'
import { Check, Settings } from 'lucide-react'
import { PermissionDefaultBadge } from '@/components/agent/launch-settings/AgentPermissionChoiceItems'
import { AgentChoiceControls } from '@/components/agent/launch-settings/AgentChoiceControls'
import { useAgentSettingsModelCatalog } from '@/components/agent/launch-settings/use-agent-settings-model-catalog'
import {
  botDefaultPermissionBadgeLabel,
  botDefaultPermissionLabel,
  botDefaultPermissionOfflineLabel,
  botDefaultPermissionTooltip,
  botDefaultPermissionUnknownLabel
} from '@/components/bots/settings-view/bot-default-permission-copy'
import { botAgentLabel } from '@/components/bots/core/bot-presentation'
import { useBotComputerLabel, useBotHostLabel } from '@/components/bots/hosts/use-bot-host-label'
import { useBotDefaultPermission } from '@/components/bots/settings-view/use-bot-new-chat-permission'
import { useBotComputerName } from '@/components/bots/settings-view/BotComputerPage'
import {
  NATIVE_CHAT_PERMISSION_MODE_ICONS,
  nativeChatPermissionModeDescription,
  nativeChatPermissionModeLabel
} from '@/lib/agent-session/options/native-chat-permission-mode-labels'
import {
  SettingsControlsOffContext,
  SettingsInsetGroup
} from '@/components/bots/settings-view/BotSettingsRows'
import { appStoreActions } from '@/store/actions'
import { useTranslate } from '@/i18n/use-translate'
import { useBotHostOffline } from '@/lib/bot-host-views'
import { botTarget } from '@/lib/bot-hosts'
import { cn } from '@/lib/class-names'
import {
  AGENT_CHAT_PERMISSION_MODES,
  type AgentChatPermissionMode
} from '../../../../../shared/agent-launch/permissions/agent-chat-permission-mode'
import {
  agentChatPermissionModes,
  chatAsksNoApprovals,
  savedChatPermissionMode
} from '../../../../../shared/agent-launch/permissions/agent-chat-permission-support'
import type { Bot } from '../../../../../shared/bot-types'
import type { BotUpdateParams } from '../../../../../shared/rpc-contract/bots-params'
import { WORKBENCH_AGENT } from '#shared/agent-launch/workbench-agent'
import { botLaunchFromChoices } from '#shared/bots/chats/bot-launch'

type Update = (updates: BotUpdateParams['updates']) => Promise<Bot | null>

export function BotAgentSettings({ bot, update }: { bot: Bot; update: Update }): React.JSX.Element {
  const t = useTranslate()
  const controlsOff = useContext(SettingsControlsOffContext)
  const launch = bot.agent === WORKBENCH_AGENT ? bot.launch : undefined
  const { catalog, usesSeedModels } = useAgentSettingsModelCatalog(
    WORKBENCH_AGENT,
    botTarget(bot),
    launch?.model
  )
  return (
    <SettingsInsetGroup>
      <div className="flex flex-col gap-2 px-3 py-2.5">
        <AgentChoiceControls
          agent={WORKBENCH_AGENT}
          value={launch}
          liveCatalog={catalog}
          usesSeedModels={usesSeedModels}
          optionIds={['effort']}
          defaultLabels={{ model: t('bots.settingsView.chatDefaultModel', 'Chat default') }}
          disabled={controlsOff}
          onChange={(choices) =>
            void update({ launch: botLaunchFromChoices(choices ?? {}) ?? null })
          }
        />
      </div>
    </SettingsInsetGroup>
  )
}

const LINK_SLOT = '{link}'

function renderWithLink(text: string, link: React.ReactNode): React.ReactNode {
  const parts = text.split(LINK_SLOT)
  if (parts.length !== 2) {
    return text
  }
  return (
    <>
      {parts[0]}
      {link}
      {parts[1]}
    </>
  )
}

/** The Permissions row value on the bot's settings root: pinned mode, else Default + resolved mode. */
export function useBotPermissionRowValue(bot: Bot, computer: string): React.ReactNode {
  const t = useTranslate()
  const offline = useBotHostOffline(bot.hostId)
  const hostName = useBotComputerLabel(bot.hostId) ?? computer
  const defaultPermission = useBotDefaultPermission(bot)
  if (chatAsksNoApprovals(bot.agent)) {
    return nativeChatPermissionModeLabel('full-access', t)
  }
  const support = agentChatPermissionModes(bot.agent)
  const pinned =
    support && bot.permissionMode
      ? savedChatPermissionMode(support, bot.permissionMode)
      : bot.permissionMode
  if (pinned) {
    return nativeChatPermissionModeLabel(pinned, t, bot.agent)
  }
  if (offline) {
    return botDefaultPermissionOfflineLabel(hostName, t)
  }
  if (defaultPermission.status !== 'ready') {
    return botDefaultPermissionUnknownLabel(t)
  }
  const label = botDefaultPermissionLabel(defaultPermission.choice, t, bot.agent)
  return (
    <span className="inline-flex items-center gap-1.5 align-top">
      <PermissionDefaultBadge label={botDefaultPermissionBadgeLabel(t)} size="sm" />
      <span className="sr-only"> </span>
      <span>{label}</span>
    </span>
  )
}

/** The bot's starting permission for new sessions; follows Settings → Agents unless pinned. */
export function BotPermissionSettings({
  bot,
  update
}: {
  bot: Bot
  update: Update
}): React.JSX.Element {
  const t = useTranslate()
  const controlsOff = useContext(SettingsControlsOffContext)
  const offline = useBotHostOffline(bot.hostId)
  const hostLabel = useBotHostLabel(bot.hostId)
  const computerLabel = useBotComputerLabel(bot.hostId)
  const fallbackComputer = useBotComputerName(bot)
  const computer = computerLabel ?? fallbackComputer
  const defaultPermission = useBotDefaultPermission(bot, { readWhenPinned: true })
  const openChatPermissions = () => {
    appStoreActions.openSettingsTarget({
      pane: 'chat',
      repoId: null,
      hostScope: botTarget(bot),
      sectionId: 'chat-permissions'
    })
    appStoreActions.openSettingsPage()
  }
  const support = agentChatPermissionModes(bot.agent)
  const asksNoApprovals = chatAsksNoApprovals(bot.agent)
  const saved =
    support && bot.permissionMode
      ? savedChatPermissionMode(support, bot.permissionMode)
      : bot.permissionMode
  // An agent that asks no approvals only ever runs with full access.
  const pinned: AgentChatPermissionMode | null = asksNoApprovals ? null : (saved ?? null)
  const modes: readonly AgentChatPermissionMode[] = asksNoApprovals
    ? ['full-access']
    : (support?.modes ?? AGENT_CHAT_PERMISSION_MODES)
  const defaultKnown = !asksNoApprovals && !offline && defaultPermission.status === 'ready'
  const defaultIsOwn = defaultKnown && defaultPermission.choice === 'own'
  const defaultMode =
    defaultKnown && defaultPermission.choice !== 'own' ? defaultPermission.choice : null
  const fellBackFrom = defaultKnown ? defaultPermission.fellBackFrom : null
  const rowDisabled = asksNoApprovals || controlsOff

  const defaultShort = botDefaultPermissionBadgeLabel(t)
  const defaultTooltip = (resolvedLabel: string): string =>
    botDefaultPermissionTooltip({
      agent: bot.agent,
      fellBackFrom,
      resolvedLabel,
      hostLabel,
      t
    })
  const permissionsLinkLabel = t('workbench.chatPermissionsLink', 'Settings → Chat permissions')
  const permissionsLink =
    controlsOff || offline ? (
      <span className="whitespace-nowrap">{permissionsLinkLabel}</span>
    ) : (
      <button
        type="button"
        onClick={openChatPermissions}
        className="whitespace-nowrap text-foreground underline decoration-ring underline-offset-2 hover:decoration-foreground"
      >
        {permissionsLinkLabel}
      </button>
    )

  type ChoiceSpec = {
    key: string
    on: boolean
    icon: React.ReactNode
    title: string
    detail: string
    tooltip?: string
    select: () => void
  }
  const ownLabel = t('settings.agents.permissionOwnShort', 'Own settings')
  const choices: ChoiceSpec[] = [
    ...(defaultIsOwn
      ? [
          {
            key: 'own',
            on: pinned === null,
            icon: <Settings />,
            title: ownLabel,
            detail: t(
              'settings.bots.permissionOwnDescription',
              'Uses {{agent}}’s own permission settings',
              { agent: botAgentLabel(bot.agent) }
            ),
            tooltip: defaultTooltip(ownLabel),
            select: () => void update({ permissionMode: null })
          }
        ]
      : []),
    ...modes.map((mode) => {
      const Icon = NATIVE_CHAT_PERMISSION_MODE_ICONS[mode]
      const isDefault = defaultMode === mode
      const checked = asksNoApprovals
        ? mode === 'full-access'
        : pinned
          ? pinned === mode
          : isDefault
      const title = nativeChatPermissionModeLabel(mode, t, bot.agent)
      return {
        key: mode,
        on: checked,
        icon: <Icon />,
        title,
        detail: nativeChatPermissionModeDescription(mode, bot.agent, t),
        tooltip: isDefault ? defaultTooltip(title) : undefined,
        select: () => void update({ permissionMode: mode })
      }
    })
  ]
  const activeIndex = Math.max(
    0,
    choices.findIndex((item) => item.on)
  )
  const moveRadio = (event: React.KeyboardEvent<HTMLButtonElement>, index: number): void => {
    const delta =
      event.key === 'ArrowDown' || event.key === 'ArrowRight'
        ? 1
        : event.key === 'ArrowUp' || event.key === 'ArrowLeft'
          ? -1
          : 0
    if (delta === 0 || choices.length <= 1) {
      return
    }
    event.preventDefault()
    const nextIndex = (index + delta + choices.length) % choices.length
    const group = event.currentTarget.closest('[role="radiogroup"]')
    const radios = group?.querySelectorAll<HTMLButtonElement>('[role="radio"]')
    radios?.[nextIndex]?.focus()
    choices[nextIndex]?.select()
  }

  const unreadableText = hostLabel
    ? t(
        'settings.bots.permissionHostUnreadableOnHost',
        'Default: can’t read {{host}} right now · From {{link}} on {{host}}',
        { host: hostLabel, link: LINK_SLOT }
      )
    : t(
        'settings.bots.permissionHostUnreadable',
        'Default: can’t read {{host}} right now · From {{link}}',
        { host: computer, link: LINK_SLOT }
      )
  return (
    <div className="flex min-w-0 flex-col gap-1.5">
      {!asksNoApprovals && !defaultKnown ? (
        <p className="px-3 text-xs leading-[17px] text-muted-foreground">
          {renderWithLink(unreadableText, permissionsLink)}
        </p>
      ) : null}
      <div role="radiogroup" aria-label={t('settings.bots.permissions', 'Permissions')}>
        <SettingsInsetGroup>
          {choices.map((item, index) => (
            <div
              key={item.key}
              data-inset-row=""
              data-row-icon=""
              className={cn(
                'flex min-h-11 w-full min-w-0 items-center gap-2.5 py-2 pr-2.5 pl-3 text-[13px] transition-colors',
                !rowDisabled ? 'has-[>[role="radio"]:hover]:bg-accent/60' : null
              )}
            >
              <button
                type="button"
                role="radio"
                aria-checked={item.on}
                disabled={rowDisabled}
                tabIndex={rowDisabled ? -1 : index === activeIndex ? 0 : -1}
                onClick={item.select}
                onKeyDown={(event) => moveRadio(event, index)}
                className="-my-2 -ml-3 flex min-w-0 flex-1 items-center gap-2.5 self-stretch py-2 pl-3 text-left outline-none focus-visible:bg-accent/60 disabled:pointer-events-none"
              >
                <span className="flex w-4 shrink-0 self-start justify-center pt-px text-muted-foreground [&_svg]:size-4">
                  {item.icon}
                </span>
                <span className="min-w-0 flex-1">
                  <span className="block truncate font-medium leading-[18px]">{item.title}</span>
                  <span className="block break-words text-xs leading-4 text-muted-foreground">
                    {item.detail}
                  </span>
                </span>
              </button>
              {item.tooltip ? (
                <PermissionDefaultBadge
                  label={defaultShort}
                  tooltip={item.tooltip}
                  size="md"
                  disabled={rowDisabled}
                  onClick={openChatPermissions}
                />
              ) : null}
              <span className="flex w-4 shrink-0 justify-center">
                {item.on ? <Check aria-hidden className="size-4 text-foreground" /> : null}
              </span>
            </div>
          ))}
        </SettingsInsetGroup>
      </div>
      {!asksNoApprovals && pinned ? (
        <p className="flex flex-wrap items-baseline gap-x-1.5 px-3 text-xs leading-[17px] text-muted-foreground">
          <span>
            {t('settings.bots.permissionPinned', '{{name}} always starts in {{mode}}', {
              name: bot.name,
              mode: nativeChatPermissionModeLabel(pinned, t, bot.agent)
            })}
          </span>
          <span aria-hidden>·</span>
          <button
            type="button"
            disabled={controlsOff}
            onClick={() => void update({ permissionMode: null })}
            className="whitespace-nowrap text-foreground underline decoration-ring underline-offset-2 hover:decoration-foreground disabled:pointer-events-none"
          >
            {t('settings.bots.permissionReset', 'Reset to default')}
          </button>
        </p>
      ) : null}
      {asksNoApprovals ? null : (
        <p className="px-3 text-xs leading-[17px] text-muted-foreground">
          {t(
            'settings.bots.permissionsDescription',
            'Applies to new chats and existing Home Chats.',
            { name: bot.name }
          )}
        </p>
      )}
    </div>
  )
}
