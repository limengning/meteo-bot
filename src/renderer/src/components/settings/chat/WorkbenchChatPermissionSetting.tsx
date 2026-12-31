import { useState } from 'react'
import { toast } from 'sonner'
import { WORKBENCH_AGENT } from '#shared/agent-launch/workbench-agent'
import { newChatPermissionModeForSettings } from '#shared/agent-launch/permissions/agent-chat-permission-mode'
import { agentChatPermissionModes } from '#shared/agent-launch/permissions/agent-chat-permission-support'
import type { AgentLaunchSettingsMutation } from '#shared/agent-launch/choices/agent-launch-settings'
import type { GlobalSettings } from '#shared/settings/global-settings-types'
import { useTranslate } from '@/i18n/use-translate'
import { useAppStoreKey } from '@/store/use-app-store-keys'
import { appStoreActions } from '@/store/actions'
import { callRuntimeRpc } from '@/runtime/rpc/calls/runtime-rpc-call'
import { mutateHostAgentLaunchSettings } from '@/runtime/agent-launch-settings/agent-launch-settings-transport'
import { useHostAgentPermissionSettings } from '@/runtime/agent-launch-settings/use-host-agent-permission-settings'
import { runtimeEnvironmentById } from '@/runtime/hosts/runtime-environment-catalog-index'
import type { SettingsHostScope } from '@/runtime/hosts/selection/settings-host-scope'
import { NativeChatPermissionModePicker } from '../../native-chat/session/options/controls/NativeChatPermissionModePicker'
import { SettingsRow } from '../form-controls/SettingsFormControls'
import { SearchableSetting } from '../section-layout/SearchableSetting'
import { getChatPermissionSearchEntry } from './chat-permission-search'

export function WorkbenchChatPermissionSetting({
  settings,
  hostScope,
  forceVisible
}: {
  settings: GlobalSettings
  hostScope: SettingsHostScope
  forceVisible: boolean
}): React.JSX.Element {
  const t = useTranslate()
  const [saving, setSaving] = useState(false)
  const target = hostScope.target
  const environment = useAppStoreKey('runtimeEnvironments', (environments) =>
    target.kind === 'environment'
      ? runtimeEnvironmentById(environments, target.environmentId)
      : undefined
  )
  const remoteSettings = useHostAgentPermissionSettings(
    hostScope.available ? (environment?.id ?? null) : null
  )
  const permissionSettings = target.kind === 'local' ? settings : remoteSettings
  const entry = getChatPermissionSearchEntry()
  return (
    <SearchableSetting
      {...entry}
      id="chat-permissions"
      forceVisible={forceVisible}
      className="max-w-none"
    >
      <SettingsRow
        label={entry.title}
        description={
          permissionSettings
            ? entry.description
            : t(
                'workbench.chatPermissionsUnavailable',
                'Permission settings are unavailable on this host.'
              )
        }
        control={
          permissionSettings ? (
            <NativeChatPermissionModePicker
              current={
                newChatPermissionModeForSettings(WORKBENCH_AGENT, permissionSettings) ?? 'ask'
              }
              modes={agentChatPermissionModes(WORKBENCH_AGENT)?.modes ?? ['ask']}
              agent={WORKBENCH_AGENT}
              appearance="form"
              disabled={saving || !hostScope.available}
              onSelect={async (choice) => {
                const mutation = {
                  type: 'permission',
                  agent: WORKBENCH_AGENT,
                  choice
                } satisfies AgentLaunchSettingsMutation
                setSaving(true)
                try {
                  if (target.kind === 'local') {
                    await callRuntimeRpc(target, 'settings.mutateAgentLaunch', mutation)
                    await appStoreActions.fetchSettings({
                      deferOwnerWorktreeVisibilityDefaults: true
                    })
                  } else if (environment) {
                    await mutateHostAgentLaunchSettings(
                      {
                        environmentId: environment.id,
                        pairingRevision: environment.pairingRevision ?? environment.createdAt,
                        runtimeId: environment.runtimeId ?? undefined
                      },
                      mutation
                    )
                  }
                } catch {
                  toast.error(
                    t('workbench.chatPermissionsSaveFailed', "Couldn't save chat permissions.")
                  )
                } finally {
                  setSaving(false)
                }
              }}
            />
          ) : null
        }
      />
    </SearchableSetting>
  )
}
