import { WORKBENCH_AGENT } from '#shared/agent-launch/workbench-agent'
import { applyAutomationLaunchSetupPatch } from '#shared/automations/launch/automation-launch-setup'
import { workbenchAutomationLaunchSetup } from '#shared/automations/launch/workbench-automation-launch'
import type { RuntimeAutomationCreateInput } from './runtime-automation-run-context'
import type { RuntimeAutomationTarget } from './runtime-automation-target'
import type { TuiAgent } from '../../../../shared/agent-launch/catalog/tui-agent'

export type AutomationChatSupport = (
  target: RuntimeAutomationTarget,
  agent: TuiAgent
) => Promise<boolean>

export function defaultAutomationLaunchSetup(
  input: RuntimeAutomationCreateInput
): RuntimeAutomationCreateInput {
  if (input.bot) {
    return input
  }
  let setup: ReturnType<typeof applyAutomationLaunchSetupPatch>
  try {
    setup = applyAutomationLaunchSetupPatch(input)
  } catch {
    // Persistence validates the patch after checking for idempotent replays.
    return input
  }
  if (setup.surface === 'terminal') {
    return input
  }
  return {
    ...input,
    agentId: WORKBENCH_AGENT,
    extraAgentArgs: undefined,
    launchSetupPatch: { copy: workbenchAutomationLaunchSetup(input.agentId, setup) }
  }
}
