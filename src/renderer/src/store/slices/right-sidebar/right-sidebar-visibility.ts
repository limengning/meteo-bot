import type { AppState } from '@/store/types'
import { selectWorktreeCreationSurfaceShown } from '@/lib/workspace/creation/worktree-creation-surface'

type ActiveView = AppState['activeView']

const RIGHT_SIDEBAR_SUPPRESSED_VIEWS = new Set<ActiveView>([
  'settings',
  'tasks',
  'activity',
  'automations',
  'space',
  'skills',
  'artifacts',
  'mobile',
  'plugins'
])

export function canShowRightSidebarForView(activeView: ActiveView): boolean {
  return !RIGHT_SIDEBAR_SUPPRESSED_VIEWS.has(activeView)
}

/** Revealing a specific tab also needs the workspace layout, not the creation surface. */
export function canRevealRightSidebar(layout: {
  activeView: ActiveView
  creationLayoutActive: boolean
}): boolean {
  return !layout.creationLayoutActive && canShowRightSidebarForView(layout.activeView)
}

/** Workspace and creation surfaces have no titlebar strip, so the closed sidebar needs its own toggle there. */
export function showsFloatingRightSidebarToggle(layout: {
  activeView: ActiveView
  workspaceChromeActive: boolean
  creationLayoutActive: boolean
  rightSidebarOpen: boolean
}): boolean {
  return (
    (layout.workspaceChromeActive || layout.creationLayoutActive) &&
    !layout.rightSidebarOpen &&
    canShowRightSidebarForView(layout.activeView)
  )
}

/** Whether the open sidebar's shown tab can be read: creation publishes none, so only one published before it counts there. */
export function selectRightSidebarPanelsShown(
  state: Pick<AppState, 'rightSidebarOpen' | 'rightSidebarEffectiveTab'> &
    Parameters<typeof selectWorktreeCreationSurfaceShown>[0]
): boolean {
  return (
    state.rightSidebarOpen &&
    !(selectWorktreeCreationSurfaceShown(state) && state.rightSidebarEffectiveTab === null)
  )
}
