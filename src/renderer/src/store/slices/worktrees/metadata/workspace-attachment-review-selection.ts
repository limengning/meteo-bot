import type { WorkspaceAttachmentMutation } from '../../../../../../shared/workspace-attachments/workspace-attachment-mutation'
import type { WorktreeMeta } from '../../../../../../shared/worktree/meta-types'

const REVIEW_SLOTS = [
  'linkedPR',
  'linkedGitLabMR',
  'linkedBitbucketPR',
  'linkedAzureDevOpsPR',
  'linkedGiteaPR'
] as const

export function hasExplicitWorkspaceReviewSelection(updates: Partial<WorktreeMeta>): boolean {
  return (
    REVIEW_SLOTS.some((slot) => typeof updates[slot] === 'number' && updates[slot] > 0) ||
    REVIEW_SLOTS.every((slot) => updates[slot] === null)
  )
}

export function getWorkspaceReviewPersistenceUpdates(
  mutation: Partial<WorktreeMeta> & WorkspaceAttachmentMutation,
  normalized: Partial<WorktreeMeta>
): Partial<WorktreeMeta> & WorkspaceAttachmentMutation {
  // Keep the original delta; generated review slots guard its derived push target on the host.
  return {
    ...mutation,
    ...Object.fromEntries(
      Object.entries(normalized).filter(
        ([key]) =>
          !key.startsWith('linked') ||
          (mutation.linkedItems !== undefined &&
            REVIEW_SLOTS.some((slot) => slot === key) &&
            !(key in mutation))
      )
    )
  }
}
