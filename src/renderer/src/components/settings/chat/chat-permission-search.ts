import { translate } from '@/i18n/i18n'
import { createLocalizedCatalog } from '@/i18n/localized-catalog'
import { AGENT_SELECTION_UI_VISIBLE } from '#shared/agent-launch/agent-selection-visibility'
import type { SettingsSearchEntry } from '../search/settings-search'

const getTypedEntry = createLocalizedCatalog((): SettingsSearchEntry => ({
  targetSectionId: 'chat-permissions',
  title: translate('settings.chat.permissionsTitle', 'Permissions for new chats'),
  description: translate(
    'settings.chat.permissionsDescriptionOwnAgents',
    'New chats follow each agent’s permission in Settings → Agents.'
  )
}))

const getLegacyEntry = createLocalizedCatalog((): SettingsSearchEntry => ({
  targetSectionId: 'chat-permissions',
  title: translate('settings.chat.permissionsTitle', 'Permissions for new chats'),
  description: translate(
    'settings.chat.permissionsDescription',
    'New chats only. Agent-specific defaults are in Settings → Agents.'
  )
}))

const getWorkbenchEntry = createLocalizedCatalog((): SettingsSearchEntry => ({
  targetSectionId: 'chat-permissions',
  title: translate('settings.chat.permissionsTitle', 'Permissions for new chats'),
  description: translate(
    'workbench.chatPermissionsDescription',
    'Choose the default for new chats on this host. You can change permissions in each chat.'
  )
}))

export function getChatPermissionSearchEntry(typedPermissions = false): SettingsSearchEntry {
  if (!AGENT_SELECTION_UI_VISIBLE) {
    return getWorkbenchEntry()
  }
  return typedPermissions ? getTypedEntry() : getLegacyEntry()
}
