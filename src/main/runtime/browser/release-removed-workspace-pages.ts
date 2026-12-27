import { forgetFailedAgentLaunches } from '../../agent-launch/agent-launch-pane-attachment'
import type { OrcaRuntimeService } from '../orca-runtime'
import { deleteRemovedOwnerBrowserProfile } from '../browser-host/profiles/managed-browser-profile-removal'
import { teardownStops } from '../workspaces/removal/owned-session-teardown-policy'
import { closeClientHostedBrowserPagesForWorktree } from '../workspaces/removal/worktree-browser-client-page-close'
import type { RuntimeBrowser } from './runtime-browser-contract'

/** Every removal has stopped the PTYs and chats by now; a headless page would outlive the workspace. */
export function releaseRemovedWorkspacePages(
  service: OrcaRuntimeService,
  { browserHostBindings }: Pick<RuntimeBrowser, 'browserHostBindings'>,
  worktreeId: string,
  entryPoint: 'worktree-removal' | 'folder-removal' | 'project-removal'
): void {
  if (teardownStops(entryPoint, 'launch')) {
    forgetFailedAgentLaunches(worktreeId, null)
  }
  if (!teardownStops(entryPoint, 'host-browser')) {
    return
  }
  const { offscreenBackend, agentBridge } = browserHostBindings
  const tabs = offscreenBackend ? (agentBridge?.tabList?.(worktreeId).tabs ?? []) : []
  for (const tab of tabs) {
    void offscreenBackend?.closeTab(tab.browserPageId).catch(() => {})
  }
  closeClientHostedBrowserPagesForWorktree(service, worktreeId)
  deleteRemovedOwnerBrowserProfile({ kind: 'worktree', id: worktreeId })
}
