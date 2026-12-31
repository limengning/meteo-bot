import type { GlobalSettings } from '../../../../shared/settings/global-settings-types'
import { PLUGIN_MARKET_UI_VISIBLE } from '../../../../shared/plugins/plugin-market-visibility'
import { isWebClientLocation } from '@/app-shell/platform/web-client-location'

type PluginsEntrySettings = Partial<Pick<GlobalSettings, 'showPluginsButton'>> | null

export function shouldShowPluginsRailPage(
  settings: PluginsEntrySettings | undefined,
  webClient = isWebClientLocation()
): boolean {
  return PLUGIN_MARKET_UI_VISIBLE && settings?.showPluginsButton === true && !webClient
}
