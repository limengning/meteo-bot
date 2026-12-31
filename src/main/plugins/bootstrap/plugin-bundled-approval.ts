import {
  normalizePluginConsents,
  normalizePluginIdList
} from '../../../shared/plugins/approval/plugin-consent-state'
import type { Store } from '../../persistence/loading-store/store'
import type { ValidDiscoveredPlugin } from '../discovery/plugin-discovery'
import { applyPluginConsent } from '../activation/plugin-enablement'
import type { PluginService } from '../plugin-service'

/**
 * Turns on shipped plugins whose verified release bytes vouch for the install. One the user turned
 * off stays off.
 */
export async function approveBundledContentPlugins(input: {
  pluginKeys: readonly string[]
  /** Read per plugin, so a switch-off made while another is approved still counts. */
  readConsentState: () => {
    consents: Readonly<Record<string, string>>
    disabledPlugins: readonly string[]
  }
  findValidPlugin: (pluginKey: string) => ValidDiscoveredPlugin | null
  approve: (pluginKey: string, reviewedFingerprint: string) => Promise<void>
}): Promise<void> {
  for (const pluginKey of input.pluginKeys) {
    const plugin = input.findValidPlugin(pluginKey)
    const { consents, disabledPlugins } = input.readConsentState()
    if (
      !plugin ||
      disabledPlugins.includes(pluginKey) ||
      consents[pluginKey] === plugin.consentFingerprint
    ) {
      continue
    }
    try {
      await input.approve(pluginKey, plugin.consentFingerprint)
    } catch (error) {
      // Why per plugin: one refused approval must not leave the other shipped plugins off.
      console.warn(`[plugins] failed to turn on bundled ${pluginKey}:`, error)
    }
  }
}

/** Approves shipped content plugins against the live settings once discovery has run. */
export async function approveBundledPluginsFromStore(
  store: Store,
  pluginService: PluginService,
  pluginKeys: readonly string[]
): Promise<void> {
  await pluginService.whenReady()
  await approveBundledContentPlugins({
    pluginKeys,
    readConsentState: () => {
      const settings = store.getSettings()
      return {
        consents: normalizePluginConsents(settings.pluginConsents),
        disabledPlugins: normalizePluginIdList(settings.disabledPlugins)
      }
    },
    findValidPlugin: (pluginKey) => pluginService.findValidPlugin(pluginKey),
    approve: (pluginKey, reviewedFingerprint) =>
      applyPluginConsent({
        store,
        pluginService,
        pluginKey,
        reviewedFingerprint,
        decision: 'approve'
      })
  })
}
