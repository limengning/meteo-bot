import type { GlobalSettings } from '../settings/global-settings-types'
import type { KeybindingActionId, KeybindingOverrides } from './types'
import { isWorkspaceBoardAvailable } from '../settings/workspace-board-availability'
import { showsDeveloperTools } from '../settings/developer-tools-visibility'

const NO_UNAVAILABLE_ACTIONS: readonly KeybindingActionId[] = []
const AGENT_DASHBOARD_OFF: readonly KeybindingActionId[] = ['dashboard.toggle']
const WORKSPACE_BOARD_OFF: readonly KeybindingActionId[] = ['workspace.openBoard']
const BOTH_OFF: readonly KeybindingActionId[] = ['dashboard.toggle', 'workspace.openBoard']
const DEVELOPER_ACTIONS: readonly KeybindingActionId[] = [
  'workspace.create',
  'tab.newTerminal',
  'sidebar.sourceControl.toggle',
  'sidebar.ports.toggle'
]
const WEATHER_UNAVAILABLE_BY_FEATURES = new Map(
  [NO_UNAVAILABLE_ACTIONS, AGENT_DASHBOARD_OFF, WORKSPACE_BOARD_OFF, BOTH_OFF].map((actions) => [
    actions,
    [...actions, ...DEVELOPER_ACTIONS]
  ])
)

export function isDeveloperToolKeybindingAction(actionId: KeybindingActionId): boolean {
  return DEVELOPER_ACTIONS.includes(actionId)
}

/** Actions whose feature is switched off: their saved chords stay stored but must not claim keys. */
export function getUnavailableKeybindingActionIds(
  settings:
    | Pick<
        GlobalSettings,
        'experimentalAgentDashboardPopout' | 'workspaceBoardAvailable' | 'showDeveloperTools'
      >
    | null
    | undefined
): readonly KeybindingActionId[] {
  const dashboardOff = settings?.experimentalAgentDashboardPopout !== true
  // A new profile has no Workspace board, so a chord synced or restored from elsewhere falls through.
  const boardOff = !isWorkspaceBoardAvailable(settings)
  const unavailable = dashboardOff
    ? boardOff
      ? BOTH_OFF
      : AGENT_DASHBOARD_OFF
    : boardOff
      ? WORKSPACE_BOARD_OFF
      : NO_UNAVAILABLE_ACTIONS
  return showsDeveloperTools(settings)
    ? unavailable
    : (WEATHER_UNAVAILABLE_BY_FEATURES.get(unavailable) ?? DEVELOPER_ACTIONS)
}

/** The overrides that may claim keys: unavailable actions' saved chords unbound, the same map when none are saved. */
export function maskUnavailableKeybindingOverrides(
  overrides: KeybindingOverrides,
  unavailableActionIds: readonly KeybindingActionId[]
): KeybindingOverrides {
  const masked = unavailableActionIds.filter((actionId) => overrides[actionId]?.length !== 0)
  if (masked.length === 0) {
    return overrides
  }
  const dispatchable = { ...overrides }
  for (const actionId of masked) {
    dispatchable[actionId] = []
  }
  return dispatchable
}
