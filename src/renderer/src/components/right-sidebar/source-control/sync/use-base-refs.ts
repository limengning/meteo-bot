import type { SourceControlWorktreeContext } from '../listing/use-worktree-context'
import {
  resolveSourceControlBaseRefs,
  resolveSourceControlPickerBaseRef
} from '../../../../../../shared/source-control/decisions/source-control-base-ref-resolution'
import { useSourceControlBaseRefDefault } from './use-base-ref-default'

export function useSourceControlBaseRefs({
  activeRepoConnectionId,
  activeRepoExecutionHostId,
  activeRepoId,
  activeRepoWorktreeBaseRef,
  activeWorktreeBaseRef,
  isBranchVisible,
  isFolder,
  remoteStatus,
  settings
}: {
  activeRepoConnectionId: SourceControlWorktreeContext['activeRepoConnectionId']
  activeRepoExecutionHostId: SourceControlWorktreeContext['activeRepoExecutionHostId']
  activeRepoId: string | null
  activeRepoWorktreeBaseRef: string | undefined
  activeWorktreeBaseRef: string | undefined
  activeWorktreeId: string | null
  isBranchVisible: boolean
  isFolder: boolean
  remoteStatus: SourceControlWorktreeContext['remoteStatus']
  settings: SourceControlWorktreeContext['settings']
}) {
  const defaultBaseRef = useSourceControlBaseRefDefault({
    activeRepoConnectionId,
    activeRepoExecutionHostId,
    activeRepoId,
    isBranchVisible,
    isFolder
  })

  const normalizedWorktreeBaseRef = activeWorktreeBaseRef?.trim() || null
  const normalizedRepoBaseRef = activeRepoWorktreeBaseRef?.trim() || null
  const baseRefOwnedByWorktree = normalizedWorktreeBaseRef !== null
  const pickedBaseRefSavesToWorktree = baseRefOwnedByWorktree
  const pinnedBaseRef = normalizedWorktreeBaseRef ?? normalizedRepoBaseRef

  const { effectiveBaseRef, compareBaseRef } = resolveSourceControlBaseRefs({
    worktreeBaseRef: normalizedWorktreeBaseRef,
    repoBaseRef: normalizedRepoBaseRef,
    defaultBaseRef,
    compareAgainstUpstream: settings?.sourceControlCompareAgainstUpstream ?? false,
    upstreamName: remoteStatus?.hasUpstream ? (remoteStatus.upstreamName ?? null) : null
  })
  const pickerBaseRef = resolveSourceControlPickerBaseRef({
    pinnedBaseRef,
    effectiveBaseRef,
    reviewSetsBaseRef: false
  })
  const reviewCompareBase = null

  return {
    baseRefOwnedByWorktree,
    compareBaseRef,
    defaultBaseRef,
    effectiveBaseRef,
    normalizedRepoBaseRef,
    normalizedWorktreeBaseRef,
    pickedBaseRefSavesToWorktree,
    pickerBaseRef,
    pinnedBaseRef,
    reviewCompareBase,
    reviewSetsBaseRef: false,
    canUsePrimaryBaseRef: true
  }
}
