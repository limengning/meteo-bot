import { useCallback, useMemo } from 'react'
import { isStageableStatusEntry } from '../../../../../../shared/source-control/listing/source-control-discard-all-sequence'
import { resolveDropdownItems } from './source-control-dropdown-items'
import type { SourceControlRebaseModel } from './base-rebase-state'
import { resolveCommitAreaPrimaryAction } from '@/lib/source-control/actions/source-control-primary-action'
import type { DropdownActionKind } from '../../../../../../shared/source-control/dropdown/source-control-dropdown-item-types'
import { orcaRebaseMarkerMatchesCollisionHead } from '../sync/orca-rebase-marker'
import { hasUpstreamPatchIdCollision } from '../../../../../../shared/git/remotes/git-upstream-status'
import type {
  GitConflictOperation,
  GitUpstreamStatus
} from '../../../../../../shared/git/status/git-status-types'
import type { GitPushTarget } from '../../../../../../shared/worktree/types'
import type { DivergedTwinsNextStep } from '../../../../../../shared/source-control/decisions/source-control-primary-action-decision-types'
import type { OrcaRebaseMarker } from './worktree-operation-store'
import { handleSourceControlCommitShortcut } from '../commit/commit-shortcut'
import { resolveSourceControlRebaseModel } from './base-rebase-state'
import { useSourceControlPanelFoundation } from './use-panel-foundation'
import { useChangeScopeSync } from './use-change-scope-sync'
import { useGitHistoryCommitActions } from '../sync/use-git-history-commit-actions'
import { useSourceControlCommitFlows } from '../commit/use-commit-flows'
import { useSourceControlNoteOpening } from '../notes/use-note-opening'
import { useSourceControlEntryMutations } from '../commit/use-entry-mutations'
import { useSourceControlDiscardConfirmation } from '../commit/use-discard-confirmation'
import { useRebaseAutoStashProbe } from '../sync/use-rebase-auto-stash-probe'
import { useSourceControlUpstreamStatusFetch } from '../sync/use-upstream-status-fetch'
import { useOrcaRebaseMarker } from '../sync/use-orca-rebase-marker'
import type React from 'react'

/** Whitespace twins: Pull merges both; a paused merge or rebase owns the panel instead. */
export function resolveDivergedTwinsNextStep(args: {
  conflictOperation: GitConflictOperation
  remoteStatus: GitUpstreamStatus | undefined
  orcaRebase: OrcaRebaseMarker | null
  branchName: string
  pushTarget: GitPushTarget | undefined
  statusHead: string | null | undefined
  orcaRebaseApplies: boolean
}): { nextStep: DivergedTwinsNextStep | undefined; suppressPullAfterRebase: boolean } {
  const step = resolveTwinsStep(args)
  return {
    // Twins without a proven Orca rewrite (e.g. the tip moved since) fall back to Pull.
    suppressPullAfterRebase: args.orcaRebaseApplies && step !== 'pull',
    // pull.ff=only makes Pull refuse the twin merge, so there is no Pull step to offer.
    nextStep: step === 'pull' && args.remoteStatus?.pullFastForwardOnly ? undefined : step
  }
}

function resolveTwinsStep(
  args: Omit<Parameters<typeof resolveDivergedTwinsNextStep>[0], 'orcaRebaseApplies'>
): DivergedTwinsNextStep | undefined {
  if (args.conflictOperation !== 'unknown' || !hasUpstreamPatchIdCollision(args.remoteStatus)) {
    return undefined
  }
  // Same rule as the panel's Sync: Force Push alone only after Orca's own rebase, when it lands on the upstream.
  const pushesToUpstream = args.pushTarget
    ? `${args.pushTarget.remoteName}/${args.pushTarget.branchName}` ===
      args.remoteStatus?.upstreamName
    : args.remoteStatus?.pushesToUpstream === true
  const forcePushResolves =
    pushesToUpstream &&
    orcaRebaseMarkerMatchesCollisionHead(args.orcaRebase, args.branchName, args.remoteStatus) &&
    // Status can observe a reset before the upstream probe catches up.
    (!args.statusHead || args.statusHead === args.orcaRebase?.headOid)
  return forcePushResolves ? 'force_push' : 'pull'
}

export function useSourceControlPanelModel() {
  const foundation = useSourceControlPanelFoundation()
  const commitFlows = useSourceControlCommitFlows(foundation)
  const {
    activeWorktree,
    activeWorktreeId,
    branchEntries,
    branchName,
    branchSummary,
    hasCommitMessage,
    compareBaseRef,
    conflictOperation,
    effectiveBaseRef,
    entries,
    fetchUpstreamStatus,
    grouped,
    handleOpenDiff,
    handleStageAllPrimary,
    inFlightRemoteOpKind,
    isRemoteOperationInAnotherWorktree,
    isAbortingOperation,
    isBranchVisible,
    isCommitting,
    isExecutingBulk,
    bulkOperation,
    isFolder,
    isRemoteOperationActive,
    openCommittedDiff,
    refreshActiveGitStatusAfterMutation,
    remoteStatus,
    rebaseStop,
    rebaseStopInspectFailure,
    activeGitStatusHead,
    rebaseAutoStash,
    resolveSplitTargetGroupId,
    sourceControlRef,
    unresolvedConflicts,
    worktreePath
  } = foundation
  const orcaRebaseApplies = useOrcaRebaseMarker({
    branchName,
    operationStore: foundation.operationStore,
    orcaRebase: foundation.orcaRebase,
    remoteStatus
  })
  const { nextStep: divergedTwinsNextStep, suppressPullAfterRebase } = resolveDivergedTwinsNextStep(
    {
      conflictOperation,
      remoteStatus,
      orcaRebase: foundation.orcaRebase,
      branchName,
      pushTarget: activeWorktree?.pushTarget,
      statusHead: activeGitStatusHead,
      orcaRebaseApplies
    }
  )
  const {
    handleAbortMerge,
    handleAbortRebase,
    handleCommit,
    handleContinueRebase,
    runCompoundCommitAction,
    runRemoteAction
  } = commitFlows

  const rebaseModel = resolveSourceControlRebaseModel({
    summary: branchSummary,
    compareBaseRef,
    effectiveBaseRef,
    conflictOperation,
    unresolvedConflictCount: unresolvedConflicts.length,
    hasTrackedChanges: grouped.staged.length > 0 || grouped.unstaged.length > 0,
    rebaseAutoStash,
    rebaseStop,
    rebaseStopInspectFailure,
    statusHead: activeGitStatusHead,
    isBusy: isCommitting || isRemoteOperationActive || isAbortingOperation
  })

  const hasUnstagedChanges = grouped.unstaged.length > 0 || grouped.untracked.length > 0
  const hasStageableChanges = useMemo(
    () =>
      grouped.unstaged.some(isStageableStatusEntry) ||
      grouped.untracked.some(isStageableStatusEntry),
    [grouped.unstaged, grouped.untracked]
  )
  const hasPartiallyStagedChanges = useMemo(() => {
    if (grouped.staged.length === 0 || grouped.unstaged.length === 0) {
      return false
    }
    const unstagedPaths = new Set(grouped.unstaged.map((entry) => entry.path))
    return grouped.staged.some((entry) => unstagedPaths.has(entry.path))
  }, [grouped.staged, grouped.unstaged])

  const stagedCount = grouped.staged.length
  const unresolvedConflictCount = unresolvedConflicts.length
  const branchCommitsAhead =
    branchSummary?.status === 'ready' ? (branchSummary.commitsAhead ?? 0) : undefined
  const primaryAction = useMemo(
    () =>
      resolveCommitAreaPrimaryAction({
        stagedCount,
        hasUnstagedChanges,
        hasStageableChanges,
        hasPartiallyStagedChanges,
        hasMessage: hasCommitMessage,
        hasUnresolvedConflicts: unresolvedConflictCount > 0,
        isCommitting,
        isRemoteOperationActive: isRemoteOperationActive || isAbortingOperation,
        upstreamStatus: remoteStatus,
        inFlightRemoteOpKind,
        isRemoteOperationInAnotherWorktree,
        branchCommitsAhead,
        hasCurrentBranch: Boolean(branchName),
        suppressPullAfterRebase,
        divergedTwinsNextStep
      }),
    [
      suppressPullAfterRebase,
      divergedTwinsNextStep,
      hasCommitMessage,
      stagedCount,
      hasStageableChanges,
      hasUnstagedChanges,
      hasPartiallyStagedChanges,
      isCommitting,
      isAbortingOperation,
      isRemoteOperationActive,
      inFlightRemoteOpKind,
      isRemoteOperationInAnotherWorktree,
      branchCommitsAhead,
      branchName,
      remoteStatus,
      unresolvedConflictCount
    ]
  )

  const { rebaseBaseRef, rebaseBehindCount, rebaseBlockedByDirtyTree, rebaseContinueState } =
    rebaseMenuInputs(rebaseModel)
  const dropdownItems = useMemo(
    () =>
      resolveDropdownItems({
        stagedCount,
        hasUnstagedChanges,
        hasStageableChanges,
        hasPartiallyStagedChanges,
        hasMessage: hasCommitMessage,
        hasUnresolvedConflicts: unresolvedConflictCount > 0,
        isCommitting,
        isRemoteOperationActive: isRemoteOperationActive || isAbortingOperation,
        conflictOperation,
        upstreamStatus: remoteStatus,
        inFlightRemoteOpKind,
        branchCommitsAhead,
        hasCurrentBranch: Boolean(branchName),
        rebaseBaseRef,
        rebaseBehindCount,
        rebaseBlockedByDirtyTree,
        rebaseContinueReady: rebaseContinueState === 'ready',
        suppressPullAfterRebase,
        divergedTwinsNextStep,
        primaryActionKind: primaryAction.disabled ? undefined : primaryAction.kind,
        primaryRequiresForceWithLease: primaryAction.requiresForceWithLease === true
      }),
    [
      divergedTwinsNextStep,
      primaryAction,
      rebaseBehindCount,
      rebaseContinueState,
      rebaseBlockedByDirtyTree,
      suppressPullAfterRebase,
      hasCommitMessage,
      stagedCount,
      hasStageableChanges,
      hasUnstagedChanges,
      hasPartiallyStagedChanges,
      isCommitting,
      conflictOperation,
      isAbortingOperation,
      isRemoteOperationActive,
      inFlightRemoteOpKind,
      branchCommitsAhead,
      branchName,
      rebaseBaseRef,
      remoteStatus,
      unresolvedConflictCount
    ]
  )

  const handleActionInvoke = useCallback(
    (kind: DropdownActionKind): void => {
      switch (kind) {
        case 'commit':
          void handleCommit()
          return
        case 'commit_push':
          void runCompoundCommitAction('push')
          return
        case 'commit_sync':
          void runCompoundCommitAction('sync')
          return
        case 'abort_merge':
          void handleAbortMerge()
          return
        case 'abort_rebase':
          void handleAbortRebase()
          return
        case 'continue_rebase':
          void handleContinueRebase()
          return
        case 'push':
        case 'force_push':
        case 'pull':
        case 'fast_forward':
        case 'sync':
        case 'fetch':
        case 'publish':
        case 'rebase_base':
          void runRemoteAction(kind === 'rebase_base' ? 'rebase' : kind)
          break
        case 'create_pr':
        case 'push_create_pr':
          break
      }
    },
    [
      handleCommit,
      handleAbortMerge,
      handleAbortRebase,
      handleContinueRebase,
      runCompoundCommitAction,
      runRemoteAction
    ]
  )

  // Stage is primary-only; the dropdown dispatcher accepts compound commit kinds instead.
  const handlePrimaryClick = useCallback((): void => {
    switch (primaryAction.kind) {
      case 'stage':
        void handleStageAllPrimary()
        return
      case 'push':
        // Force Push retains kind push in the primary model; dispatch the explicit force path.
        handleActionInvoke(primaryAction.requiresForceWithLease ? 'force_push' : 'push')
        return
      case 'commit':
      case 'pull':
      case 'sync':
      case 'publish':
        handleActionInvoke(primaryAction.kind)
        break
      case 'create_pr_intent':
      case 'create_pr':
        break
    }
  }, [handleActionInvoke, handleStageAllPrimary, primaryAction])

  const handleSourceControlKeyDown = useCallback(
    (event: React.KeyboardEvent<HTMLDivElement>): void => {
      handleSourceControlCommitShortcut(event, primaryAction, handlePrimaryClick)
    },
    [handlePrimaryClick, primaryAction]
  )

  useRebaseAutoStashProbe({
    activeRepoTarget: foundation.activeRepoTarget,
    activeWorktreeId,
    operationStore: foundation.operationStore,
    shouldProbe: rebaseModel.shouldProbeRebaseAutoStash,
    worktreePath
  })
  useSourceControlUpstreamStatusFetch({
    activeRepoTarget: foundation.activeRepoTarget,
    activeWorktree,
    activeWorktreeId,
    fetchUpstreamStatus,
    isBranchVisible,
    isFolder,
    worktreePath
  })
  const gitHistoryCommitActions = useGitHistoryCommitActions({
    activeWorktreeId,
    worktreePath,
    activeRepoTarget: foundation.activeRepoTarget,
    resolveSplitTargetGroupId
  })
  const retryCommitScopeFiles = useChangeScopeSync({
    changeScope: foundation.changeScope,
    setChangeScope: foundation.setChangeScope,
    setCommitScopeFiles: foundation.setCommitScopeFiles,
    gitHistoryState: foundation.gitHistoryState,
    statusHead: foundation.activeGitStatusHead ?? null,
    loadCommitFiles: gitHistoryCommitActions.loadCommitFiles
  })
  const noteOpening = useSourceControlNoteOpening({
    activeWorktreeId,
    worktreePath,
    entries,
    branchEntries,
    branchSummary,
    handleOpenDiff,
    openCommittedDiff,
    sourceControlRef
  })
  const entryMutations = useSourceControlEntryMutations({
    activeRepoTarget: foundation.activeRepoTarget,
    activeWorktreeId,
    worktreePath,
    refreshActiveGitStatusAfterMutation
  })
  const discardConfirmation = useSourceControlDiscardConfirmation({
    activeRepoTarget: foundation.activeRepoTarget,
    activeWorktreeId,
    worktreePath,
    grouped,
    isExecutingBulk,
    bulkOperation,
    discardMany: entryMutations.discardMany,
    discardSingle: entryMutations.discardSingle,
    refreshActiveGitStatusAfterMutation
  })

  return {
    ...foundation,
    ...commitFlows,
    hasPartiallyStagedChanges,
    primaryAction,
    dropdownItems,
    baseRebaseState: rebaseModel.baseRebaseState,
    divergedTwinsNextStep,
    handleActionInvoke,
    handlePrimaryClick,
    handleSourceControlKeyDown,
    ...gitHistoryCommitActions,
    ...noteOpening,
    ...entryMutations,
    ...discardConfirmation,
    retryCommitScopeFiles
  }
}

function rebaseMenuInputs(
  rebaseModel: SourceControlRebaseModel
): Pick<
  SourceControlRebaseModel,
  'rebaseBaseRef' | 'rebaseBehindCount' | 'rebaseBlockedByDirtyTree' | 'rebaseContinueState'
> {
  return {
    rebaseBaseRef: rebaseModel.rebaseBaseRef,
    rebaseBehindCount: rebaseModel.rebaseBehindCount,
    rebaseBlockedByDirtyTree: rebaseModel.rebaseBlockedByDirtyTree,
    rebaseContinueState: rebaseModel.rebaseContinueState
  }
}

export type SourceControlPanelModel = ReturnType<typeof useSourceControlPanelModel>
