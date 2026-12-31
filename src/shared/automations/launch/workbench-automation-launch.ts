import { WORKBENCH_AGENT } from '../../agent-launch/workbench-agent'
import type { TuiAgent } from '../../agent-launch/catalog/tui-agent'
import type { AutomationLaunchSetup } from './automation-launch-types'

export function workbenchAutomationLaunchSetup(
  agent: TuiAgent,
  setup: AutomationLaunchSetup
): AutomationLaunchSetup & { surface: 'chat' } {
  const choices = agent === WORKBENCH_AGENT ? setup.launchPreferences : undefined
  return {
    surface: 'chat',
    launchPreferences: {
      ...choices,
      permissionMode:
        setup.surface === 'chat' &&
        choices?.permissionMode === 'full-access' &&
        !setup.agentArgs?.trim() &&
        !setup.extraAgentArgs?.trim()
          ? 'full-access'
          : 'ask'
    }
  }
}
