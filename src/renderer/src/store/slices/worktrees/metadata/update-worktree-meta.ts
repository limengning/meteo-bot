import {
  hasExplicitWorkspaceReviewSelection,
  getWorkspaceReviewPersistenceUpdates
} from './workspace-attachment-review-selection'
import { getWorkspaceAttachments } from '../../../../../../shared/workspace-attachments/workspace-attachments'
import { translate } from '@/i18n/i18n'
import { parseWorkspaceKey } from '../../../../../../shared/workspace/identity/workspace-scope'
import { getRepoIdFromWorktreeId } from '../../../../../../shared/worktree/id'
import {
  findKnownWorktreeById,
  getFolderWorkspaceMetaUpdates
} from '../listing/detected-worktree-meta'
import { persistWorktreeMeta } from './worktree-meta-persist'
import { buildWorktreeMetaStateUpdate } from './worktree-meta-state-update'
import { planWorktreeMetaUpdate } from './worktree-meta-update-plan'
import { withPendingSidebarRowWrites } from '@/store/workspaces/sidebar-feed/sidebar-pending-layer'
import { isRuntimeSelectorNotFoundError } from '../listing/runtime-worktree-rpc-errors'
import { runtimeTargetForWorktreeOwner } from '../listing/worktree-owner-target'
import type { ExecutionHostId } from '../../../../../../shared/execution-host/execution-host'
import { errorMessage } from '../../../../../../shared/errors/error-message'
import type { Worktree } from '../../../../../../shared/worktree/types'
import type { WorktreeSlice } from '../worktree-slice-contract'
import type { AppState, AppStoreGet, AppStoreSet } from '../../../types'

export function createUpdateWorktreeMeta(
  set: AppStoreSet,
  get: AppStoreGet
): WorktreeSlice['updateWorktreeMeta'] {
  const update: WorktreeSlice['updateWorktreeMeta'] = async (worktreeId, updates, options) => {
    const shouldApply = options?.shouldApply
    const existingWorktree = findKnownWorktreeById(get(), worktreeId, options?.executionHostId)
    const executionHostId =
      options?.executionHostId ??
      existingWorktree?.hostId ??
      (get().settings?.activeRuntimeEnvironmentId ? undefined : 'local')
    if (shouldApply && !shouldApply(existingWorktree)) {
      return { ok: true }
    }
    const mutation = withAttachmentBase(updates, existingWorktree)
    const workspaceScope = parseWorkspaceKey(worktreeId)
    if (workspaceScope?.type === 'folder') {
      return updateFolderMeta(get, workspaceScope.folderWorkspaceId, mutation, executionHostId)
    }
    const worktree = get().getKnownWorktreeById(worktreeId, executionHostId)
    if (shouldApply && !shouldApply(worktree)) {
      return { ok: true }
    }
    const plan = planWorktreeMetaUpdate({
      worktree,
      mutation,
      now: Date.now()
    })

    // A failed save must leave the error visible even when the recovery fetch also fails.
    const showOnlyOnceSaved =
      mutation.firstAgentMessageRenameError === null && mutation.displayName === undefined
    let didApply = false
    const applyPlan = (s: AppState) => {
      if (shouldApply && !shouldApply(findKnownWorktreeById(s, worktreeId, executionHostId))) {
        return s
      }
      didApply = true
      return buildWorktreeMetaStateUpdate(s, { worktreeId, executionHostId, ...plan })
    }
    if (!showOnlyOnceSaved) {
      set(applyPlan)
      if (shouldApply && !didApply) {
        return { ok: true }
      }
    }

    try {
      await persistWorktreeMeta(
        runtimeTargetForWorktreeOwner(get(), worktreeId, executionHostId),
        worktreeId,
        getWorkspaceReviewPersistenceUpdates(mutation, plan.updates),
        executionHostId ?? existingWorktree?.hostId,
        worktree?.identity?.key
      )
      if (showOnlyOnceSaved) {
        set(applyPlan)
      }
    } catch (err) {
      if (isRuntimeSelectorNotFoundError(err)) {
        void get().fetchWorktrees(getRepoIdFromWorktreeId(worktreeId))
        return {
          ok: false,
          error: translate(
            'auto.store.slices.worktrees.c6cf133786',
            'This workspace is no longer available.'
          )
        }
      }
      console.error('Failed to update worktree meta:', err)
      void get().fetchWorktrees(getRepoIdFromWorktreeId(worktreeId))
      // Refetch reverted the optimistic write; report failure so callers do not close on an undone save.
      return { ok: false, error: errorMessage(err) }
    }
    return { ok: true }
  }
  // A conditional write may not apply, so only an unconditional one shows ahead of main.
  return (worktreeId, updates, options) =>
    options?.shouldApply
      ? update(worktreeId, updates, options)
      : withPendingSidebarRowWrites(
          () => [
            {
              worktreeId,
              updates,
              executionHostId:
                options?.executionHostId ?? findKnownWorktreeById(get(), worktreeId)?.hostId
            }
          ],
          () => update(worktreeId, updates, options)
        )
}

type WorktreeMetaMutation = Parameters<WorktreeSlice['updateWorktreeMeta']>[1]

/** Records the attachments an edit started from, so the host can merge it with other edits. */
function withAttachmentBase(
  updates: WorktreeMetaMutation,
  worktree: Worktree | undefined
): WorktreeMetaMutation {
  return updates.linkedItems === undefined
    ? updates
    : {
        ...updates,
        linkedItems: updates.linkedItems,
        linkedItemsBase: updates.linkedItemsBase ?? getWorkspaceAttachments(worktree),
        linkedItemsSelectionChanged:
          updates.linkedItemsSelectionChanged ?? hasExplicitWorkspaceReviewSelection(updates)
      }
}

async function updateFolderMeta(
  get: AppStoreGet,
  folderWorkspaceId: string,
  mutation: WorktreeMetaMutation,
  executionHostId: ExecutionHostId | undefined
): ReturnType<WorktreeSlice['updateWorktreeMeta']> {
  const folderUpdates = getFolderWorkspaceMetaUpdates(mutation)
  if (Object.keys(folderUpdates).length === 0) {
    return { ok: true }
  }
  try {
    // Rejected folder updates revert optimistic state; report failure or the dialog closes on an undone save.
    const updated = await get().updateFolderWorkspace(folderWorkspaceId, folderUpdates, {
      executionHostId
    })
    return updated
      ? { ok: true }
      : {
          ok: false,
          error: translate(
            'auto.store.slices.worktrees.a17f4d2e93',
            'Could not update this workspace.'
          )
        }
  } catch (err) {
    console.error('Failed to update folder workspace meta:', err)
    return { ok: false, error: errorMessage(err) }
  }
}
