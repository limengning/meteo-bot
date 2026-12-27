import { useCallback, useEffect } from 'react'
import { useAppStore } from '@/store'
import { useSourceControlAi } from '../ai/use-ai'
import { useSourceControlFileListing } from '../listing/use-file-listing'
import { useSourceControlBaseRefs } from '../sync/use-base-refs'
import { useSourceControlBranchCompare } from '../sync/use-branch-compare'
import { useSourceControlPanelState } from './use-panel-state'

/** Keep data foundation separate from action hooks so flows cannot become dependencies of the state they mutate. */
export function useSourceControlPanelFoundation() {
  const panelState = useSourceControlPanelState()
  const updateSettingsOrThrow = useCallback(
    (...args: Parameters<ReturnType<typeof useAppStore.getState>['updateSettingsOrThrow']>) =>
      useAppStore.getState().updateSettingsOrThrow(...args),
    []
  )
  const baseRefs = useSourceControlBaseRefs({
    activeRepoConnectionId: panelState.activeRepoConnectionId,
    activeRepoExecutionHostId: panelState.activeRepoExecutionHostId,
    activeRepoId: panelState.activeRepo?.id ?? null,
    activeRepoWorktreeBaseRef: panelState.activeRepo?.worktreeBaseRef,
    activeWorktreeBaseRef: panelState.activeWorktree?.baseRef,
    activeWorktreeId: panelState.activeWorktreeId,
    isBranchVisible: panelState.isBranchVisible,
    isFolder: panelState.isFolder,
    remoteStatus: panelState.remoteStatus,
    settings: panelState.settings
  })
  const { compareBaseRef } = baseRefs
  const branchCompare = useSourceControlBranchCompare({
    activeRepoTarget: panelState.activeRepoTarget,
    activeWorktreeId: panelState.activeWorktreeId,
    worktreePath: panelState.worktreePath,
    compareBaseRef,
    reviewCompareBase: null,
    isFolder: panelState.isFolder,
    branchName: panelState.branchName,
    isBranchVisible: panelState.isBranchVisible,
    activeGitStatusHead: panelState.activeGitStatusHead,
    remoteStatus: panelState.remoteStatus
  })
  const {
    activeConnectionId,
    activeGroupId,
    activeRemoteActionSequence,
    activeRepo,
    activeRepoTarget,
    activeSourceControlLaunchPlatform,
    activeWorktreeId,
    activeGitStatusHead,
    branchEntries,
    branchName,
    branchSummary,
    changeScope,
    changeScopeMenuOpen,
    collapsedSections,
    commitScopeFiles,
    collapsedTreeDirs,
    commitError,
    commitErrorDraft,
    conflictOperation,
    entries,
    filterQuery,
    gitStatusLoaded,
    isBranchVisible,
    isFolder,
    isMac,
    openSettingsPage,
    openSettingsTarget,
    refreshActiveGitStatusAfterMutation,
    remoteActionError,
    repositoryHuge,
    rightSidebarTab,
    sourceControlGroupOrder,
    sourceControlRef,
    sourceControlViewMode,
    updateRepo,
    worktreeMap,
    worktreePath
  } = panelState

  const listing = useSourceControlFileListing({
    activeRemoteActionSequence,
    activeRepoTarget,
    activeWorktreeId,
    branchEntries,
    branchName,
    branchSummary,
    changeScope,
    collapsedSections,
    collapsedTreeDirs,
    commitScopeFiles,
    compareBaseRef,
    entries,
    filterQuery,
    headOid: gitStatusLoaded ? (activeGitStatusHead ?? null) : undefined,
    isBranchVisible,
    isFolder,
    // History feeds only the scope menu and a picked commit's existence check.
    isGitHistoryNeeded: changeScopeMenuOpen || changeScope.kind === 'commit',
    isMac,
    refreshActiveGitStatusAfterMutation,
    remoteActionError,
    repositoryHuge,
    rightSidebarTab,
    sourceControlGroupOrder,
    sourceControlRef,
    sourceControlViewMode,
    worktreeMap,
    worktreePath
  })
  const ai = useSourceControlAi({
    settings: panelState.settings,
    target: activeRepoTarget,
    activeRepo: activeRepo ?? null,
    activeWorktreeId,
    activeConnectionId,
    activeGroupId,
    activeSourceControlLaunchPlatform,
    conflictOperation,
    unresolvedConflicts: listing.unresolvedConflicts,
    stagedEntries: listing.grouped.staged,
    worktreePath,
    commitMessage: commitErrorDraft,
    commitError,
    pushRecoveryPrompt: listing.pushRecovery?.prompt ?? null,
    updateSettingsOrThrow,
    updateRepo,
    openSettingsTarget,
    openSettingsPage
  })
  const {
    setCommitGenerationDialogOpen,
    setPullRequestGenerationDialogOpen,
    setResolveConflictsComposerOpen,
    sourceControlAiActionsVisible
  } = ai

  useEffect(() => {
    if (sourceControlAiActionsVisible) {
      return
    }
    setResolveConflictsComposerOpen(false)
    setCommitGenerationDialogOpen(false)
    setPullRequestGenerationDialogOpen(false)
  }, [
    setCommitGenerationDialogOpen,
    setPullRequestGenerationDialogOpen,
    setResolveConflictsComposerOpen,
    sourceControlAiActionsVisible
  ])

  return { ...panelState, ...baseRefs, ...branchCompare, ...listing, ...ai }
}

export type SourceControlPanelFoundation = ReturnType<typeof useSourceControlPanelFoundation>
