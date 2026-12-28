import type { GlobalSettings } from '../../../../../shared/settings/global-settings-types'
import { createListenerSet } from '../../../../../shared/collections/listener-set'

export function getProviderRuntimeContextKey(
  settings: Pick<GlobalSettings, 'activeRuntimeEnvironmentId'> | null | undefined
): string {
  return getEnvironmentRuntimeContextKey(settings?.activeRuntimeEnvironmentId?.trim() || null)
}

/** Context key for an explicit owner; `null` is this app. */
export function getEnvironmentRuntimeContextKey(environmentId: string | null): string {
  return `${getEnvironmentRuntimeIdentityKey(environmentId)}#${providerRuntimeSessionGeneration}`
}

/** The owner without the session generation, for preferences that must outlive a reconnect. */
export function getEnvironmentRuntimeIdentityKey(environmentId: string | null): string {
  return environmentId ? `runtime:${environmentId}` : 'local'
}

let providerRuntimeSessionGeneration = 0
const providerRuntimeSessionGenerationListeners = createListenerSet()

export function getProviderRuntimeSessionGeneration(): number {
  return providerRuntimeSessionGeneration
}

export function bumpProviderRuntimeSessionGeneration(): number {
  providerRuntimeSessionGeneration += 1
  providerRuntimeSessionGenerationListeners.notify()
  return providerRuntimeSessionGeneration
}

export function resetProviderRuntimeSessionGenerationForTests(): void {
  providerRuntimeSessionGeneration = 0
  providerRuntimeSessionGenerationListeners.notify()
}
