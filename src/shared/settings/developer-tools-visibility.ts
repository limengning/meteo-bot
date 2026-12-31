import type { GlobalSettings } from './global-settings-types'
import type { StatusBarItem } from '../ui-chrome/ui-chrome-types'
import { AGENT_SELECTION_UI_VISIBLE } from '../agent-launch/agent-selection-visibility'

export function showsDeveloperTools(
  settings: Pick<GlobalSettings, 'showDeveloperTools'> | null | undefined
): boolean {
  return settings?.showDeveloperTools === true
}

export function isStatusBarItemVisibleInMode(
  id: StatusBarItem,
  showDeveloperTools: boolean
): boolean {
  if (
    !AGENT_SELECTION_UI_VISIBLE &&
    id !== 'ssh' &&
    id !== 'resource-usage' &&
    id !== 'ports' &&
    id !== 'git-blame'
  ) {
    return false
  }
  return showDeveloperTools || (id !== 'ports' && id !== 'git-blame')
}
