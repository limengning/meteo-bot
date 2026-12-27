import { isFolderRepo } from '#shared/repository/repo-kind'
import type { AcceptedAgentStatuses } from '@/store/slices/agent-status/status-ownership/accepted-agent-statuses'
import type { MigrationUnsupportedPtyEntry } from '../../../../../../shared/agent-status/contracts/agent-status-ipc-payload'
import {
  LOCAL_EXECUTION_HOST_ID,
  type ExecutionHostId
} from '../../../../../../shared/execution-host/execution-host'
import type { GitStatusResult } from '#shared/git/status/git-status-types'
import type { Repo } from '../../../../../../shared/repository/repo-types'
import type { TerminalTab } from '../../../../../../shared/workspace-layout/terminal-tab-types'
import type { Worktree } from '../../../../../../shared/worktree/types'
import type { WorkspaceSpaceWorktree } from '../../../../../../shared/workspace-disk-space/workspace-space-types'
import { findRepoOfWorktree } from '../../../../store/repos/repo-host-identity'
import { countWorkspaceSpaceActiveAgents } from '../manager/workspace-space-presentation'
import { getWorkspaceSpaceWorktreeIdentity } from '../manager/workspace-space-delete-selection'
import { translate } from '@/i18n/i18n'
import type { Translate } from '@/i18n/use-translate'

export type WorkspaceSpaceGitStatus = Pick<
  GitStatusResult,
  'branch' | 'head' | 'upstreamStatus' | 'didHitLimit'
> & {
  scanGeneration: number | null
  checkout?: Partial<Pick<Worktree, 'branch' | 'head' | 'instanceId'>> & {
    worktree: WorkspaceSpaceWorktree
  }
  changedFileCount: number | null
  entries?: GitStatusResult['entries']
}

export type WorkspaceDecisionDetails = {
  isActive: boolean
  canOpenWorkspace: boolean
  terminalTabCount: number
  liveTerminalCount: number
  activeAgentCount: number
  openEditorFileCount: number
  dirtyEditorBufferCount: number
  browserTabCount: number
  hasFolderOwner?: boolean
  changedFileCount: number | null
  changedFileCountTruncated?: boolean
  inspectedBranch?: string
  branchStatus: string | null
}

export type WorkspaceDecisionInputs = {
  scanGeneration: number | null
  worktreeRecord?: Worktree
  repos: readonly Repo[]
  tabsByWorktree: Record<string, readonly TerminalTab[]>
  ptyIdsByTabId: Record<string, string[]>
  agentStatusByPaneKey: AcceptedAgentStatuses
  migrationUnsupportedByPtyId: Record<string, MigrationUnsupportedPtyEntry>
  runtimePaneTitlesByTabId: Record<string, Record<number, string>>
  openFiles: readonly { id: string; worktreeId: string; isDirty: boolean }[]
  editorDrafts: Record<string, string>
  browserTabsByWorktree: Record<string, unknown[]>
  gitStatusByWorktreeIdentity: ReadonlyMap<string, WorkspaceSpaceGitStatus>
  activeWorktreeId: string | null
  activeWorkspaceExecutionHostId: ExecutionHostId | null
  now: number
}

function countLiveTerminals(
  tabs: readonly TerminalTab[],
  ptyIdsByTabId: Record<string, string[]>
): number {
  return tabs.filter((tab) => (ptyIdsByTabId[tab.id]?.length ?? 0) > 0).length
}

export function matchesWorkspaceCheckout(
  checkout: WorkspaceSpaceGitStatus['checkout'],
  record: Worktree | undefined
): boolean {
  return (
    !checkout ||
    (checkout.branch === record?.branch &&
      checkout.head === record?.head &&
      checkout.instanceId === record?.instanceId)
  )
}

export function workspaceBranchOnly({
  branch,
  scanGeneration,
  checkout
}: WorkspaceSpaceGitStatus): WorkspaceSpaceGitStatus {
  return { branch, scanGeneration, checkout, changedFileCount: null }
}

function getWorkspaceGitStatus(
  worktree: WorkspaceSpaceWorktree,
  repo: Repo | undefined,
  inputs: WorkspaceDecisionInputs
): WorkspaceSpaceGitStatus | undefined {
  if (!repo || repo.path !== worktree.repoPath || isFolderRepo(repo)) {
    return undefined
  }
  const status = inputs.gitStatusByWorktreeIdentity.get(getWorkspaceSpaceWorktreeIdentity(worktree))
  if (!status || status.scanGeneration !== inputs.scanGeneration) {
    return undefined
  }
  const record = inputs.worktreeRecord
  if (status.changedFileCount !== null && matchesWorkspaceCheckout(status.checkout, record)) {
    return status
  }
  // A new commit invalidates counts, but the filtered row must stay mounted to refresh on hover.
  return record &&
    status.branch === record.branch &&
    status.checkout?.instanceId === record.instanceId
    ? workspaceBranchOnly(status)
    : undefined
}

function getBranchStatus(
  worktree: WorkspaceSpaceWorktree,
  gitStatus: WorkspaceSpaceGitStatus | undefined,
  t: Translate = translate
): string | null {
  if (
    worktree.isFolder ||
    !gitStatus?.branch ||
    (!worktree.isMainWorktree && gitStatus.branch !== worktree.branch)
  ) {
    return null
  }
  const status = gitStatus.upstreamStatus
  if (!status?.hasUpstream) {
    return null
  }
  if (status.ahead === 0 && status.behind === 0) {
    return t(
      'auto.components.status.bar.workspaceSpaceDecision.syncedWithUpstream',
      'Synced with upstream'
    )
  }
  if (status.ahead > 0 && status.behind > 0) {
    return t(
      'auto.components.status.bar.workspaceSpaceDecision.aheadAndBehind',
      '{{ahead}} ahead, {{behind}} behind',
      {
        ahead: status.ahead,
        behind: status.behind
      }
    )
  }
  return status.ahead > 0
    ? t('auto.components.status.bar.workspaceSpaceDecision.ahead', '{{ahead}} ahead', {
        ahead: status.ahead
      })
    : t('auto.components.status.bar.workspaceSpaceDecision.behind', '{{behind}} behind', {
        behind: status.behind
      })
}

export function getWorkspaceDecisionDetails(
  worktree: WorkspaceSpaceWorktree,
  inputs: WorkspaceDecisionInputs,
  t?: Translate
): WorkspaceDecisionDetails {
  const hostId =
    worktree.executionHostId ?? (worktree.isRemote ? undefined : LOCAL_EXECUTION_HOST_ID)
  const workspaceRecord = inputs.worktreeRecord
  const tabs = inputs.tabsByWorktree[worktree.worktreeId] ?? []
  const openFiles = inputs.openFiles.filter((file) => file.worktreeId === worktree.worktreeId)
  const dirtyEditorBufferCount = openFiles.filter(
    (file) => file.isDirty || inputs.editorDrafts[file.id] !== undefined
  ).length
  const repo = hostId && findRepoOfWorktree(inputs.repos, { repoId: worktree.repoId, hostId })
  const gitStatus = getWorkspaceGitStatus(worktree, repo, inputs)
  const inspectedBranch =
    worktree.isMainWorktree && !worktree.isFolder ? gitStatus?.branch : undefined
  return {
    isActive:
      inputs.activeWorktreeId === worktree.worktreeId &&
      (inputs.activeWorkspaceExecutionHostId === null ||
        inputs.activeWorkspaceExecutionHostId === worktree.executionHostId),
    canOpenWorkspace: workspaceRecord !== undefined,
    terminalTabCount: tabs.length,
    liveTerminalCount: countLiveTerminals(tabs, inputs.ptyIdsByTabId),
    activeAgentCount: countWorkspaceSpaceActiveAgents({
      worktreeId: worktree.worktreeId,
      tabs,
      agentStatusByPaneKey: inputs.agentStatusByPaneKey,
      migrationUnsupportedByPtyId: inputs.migrationUnsupportedByPtyId,
      runtimePaneTitlesByTabId: inputs.runtimePaneTitlesByTabId,
      ptyIdsByTabId: inputs.ptyIdsByTabId,
      now: inputs.now
    }),
    openEditorFileCount: openFiles.length,
    dirtyEditorBufferCount,
    browserTabCount: inputs.browserTabsByWorktree[worktree.worktreeId]?.length ?? 0,
    hasFolderOwner: worktree.isFolder || (!!repo && isFolderRepo(repo)),
    changedFileCount: gitStatus?.changedFileCount ?? null,
    changedFileCountTruncated: gitStatus?.didHitLimit,
    inspectedBranch,
    branchStatus: getBranchStatus(worktree, gitStatus, t)
  }
}
