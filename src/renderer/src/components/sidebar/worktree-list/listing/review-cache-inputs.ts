export type WorktreeListReviewCacheInputs = {
  prCache: null
  hostedReviewCache: null
}

export const EMPTY_WORKTREE_LIST_REVIEW_CACHE_INPUTS: WorktreeListReviewCacheInputs = Object.freeze(
  {
    prCache: null,
    hostedReviewCache: null
  }
)

export function selectWorktreeListReviewCacheInputs(): WorktreeListReviewCacheInputs {
  // PR grouping and the card PR lane read a removed cache; the reader treats null as no facts.
  return EMPTY_WORKTREE_LIST_REVIEW_CACHE_INPUTS
}
