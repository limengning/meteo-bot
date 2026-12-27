import { displayNameUpdatePinsLabel } from '#shared/worktree/metadata/display-name-provenance'
import { normalizeWorkspaceAttachmentUpdate } from '#shared/workspace-attachments/workspace-attachments'
import type { WorkspaceAttachmentMutation } from '#shared/workspace-attachments/workspace-attachment-mutation'
import { ORCA_SIDEBAR_INPUTS_IS_MAIN } from '#shared/sidebar-list/feed/sidebar-inputs-switch'
import type { WorktreeMeta } from '#shared/worktree/meta-types'
import type { Worktree } from '#shared/worktree/types'

export type WorktreeMetaUpdatePlan = {
  updates: Partial<WorktreeMeta>
}

export function branchNameOf(worktree: Pick<Worktree, 'branch'>): string {
  return worktree.branch.replace(/^refs\/heads\//, '')
}

/** Everything one metadata edit writes, given the worktree as it is now. */
export function planWorktreeMetaUpdate({
  worktree,
  mutation,
  now
}: {
  worktree: Worktree | undefined
  mutation: Partial<WorktreeMeta> & WorkspaceAttachmentMutation
  now: number
}): WorktreeMetaUpdatePlan {
  const requested = normalizeWorkspaceAttachmentUpdate(worktree, mutation)
  return {
    updates: {
      ...requested,
      ...renameFields(requested),
      ...pushTargetFields(worktree, requested),
      // Why: bump on comment edits so the time-decay sort doesn't drop a just-touched worktree, but only
      // until the host owns the stamps: then a comment edit is not a Recent event.
      ...('comment' in requested && !ORCA_SIDEBAR_INPUTS_IS_MAIN ? { lastActivityAt: now } : {})
    }
  }
}

/** A name the user typed ends any rename still waiting on the agent's first message. */
function renameFields(requested: Partial<WorktreeMeta>): Partial<WorktreeMeta> {
  return 'displayName' in requested
    ? {
        displayNameIsPinned: displayNameUpdatePinsLabel(requested.displayName),
        pendingFirstAgentMessageRename: false,
        firstAgentMessageRenameError: null
      }
    : {}
}

/** A push target the user selected names its local branch, so the push lands on this checkout. */
function pushTargetFields(
  worktree: Worktree | undefined,
  requested: Partial<WorktreeMeta>
): Pick<Partial<WorktreeMeta>, 'pushTarget'> {
  if (!worktree || requested.pushTarget === undefined) {
    return {}
  }
  const branch = branchNameOf(worktree)
  return branch && !requested.pushTarget.localBranchName
    ? { pushTarget: { ...requested.pushTarget, localBranchName: branch } }
    : {}
}
