import { useAppStore } from '@/store/index'
import { PLUGIN_MARKET_UI_VISIBLE } from '../../../../../shared/plugins/plugin-market-visibility'
import type { SettingsNavigationTarget } from './settings-navigation-types'

function navigateToPluginsSettings(intent?: SettingsNavigationTarget['intent']): void {
  if (!PLUGIN_MARKET_UI_VISIBLE) {
    return
  }

  const state = useAppStore.getState()
  state.openSettingsTarget({ pane: 'plugins', repoId: null, intent })
  state.openSettingsPage()
}

export function openPluginsSettings(): void {
  navigateToPluginsSettings()
}

export function togglePluginsSettings(): void {
  navigateToPluginsSettings('toggle')
}

/** Settings > Plugins only switches panes; the rail's Plugins page opens Settings first. */
export function openShortcutsSettingsFromPlugins(fromRailPage: boolean): void {
  const state = useAppStore.getState()
  state.openSettingsTarget({ pane: 'shortcuts', repoId: null })
  if (fromRailPage) {
    state.openSettingsPage()
  }
}
