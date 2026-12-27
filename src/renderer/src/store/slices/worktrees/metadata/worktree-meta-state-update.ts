import type { WorktreeMetaBatchUpdate } from './worktree-meta-update-options'
import {
  selectWorktreesByRepo,
  selectDetectedWorktreesByRepo
} from '../../../workspaces/catalog/workspace-record-fields'
import { applyWorktreeUpdates } from './worktree-meta-update-application'
import { applyDetectedWorktreeUpdates } from '../listing/detected-worktree-meta'
import type { AppState } from '../../../types'

export function buildWorktreeMetaStateUpdate(
  s: AppState,
  { worktreeId, updates, executionHostId }: WorktreeMetaBatchUpdate
) {
  const worktreesByRepo = selectWorktreesByRepo(s)
  const detectedWorktreesByRepo = selectDetectedWorktreesByRepo(s)
  const nextWorktrees = applyWorktreeUpdates(worktreesByRepo, worktreeId, updates, executionHostId)
  const nextDetectedWorktrees = applyDetectedWorktreeUpdates(
    detectedWorktreesByRepo,
    worktreeId,
    updates,
    executionHostId
  )
  if (nextWorktrees === worktreesByRepo && nextDetectedWorktrees === detectedWorktreesByRepo) {
    return s
  }

  return {
    ...(nextWorktrees !== worktreesByRepo
      ? { worktreesByRepo: nextWorktrees, sortEpoch: s.sortEpoch + 1 }
      : {}),
    ...(nextDetectedWorktrees !== detectedWorktreesByRepo
      ? { detectedWorktreesByRepo: nextDetectedWorktrees }
      : {})
  }
}
