export const GITHUB_PR_REVIEW_EVENTS = ['COMMENT', 'APPROVE', 'REQUEST_CHANGES'] as const

export type GitHubPRReviewEvent = (typeof GITHUB_PR_REVIEW_EVENTS)[number]

/** Where the reading account stands on a PR. */
export type GitHubPRViewerReview = {
  /** GitHub refuses Approve and Request changes from the PR's own author. */
  didAuthor: boolean
  /** An approval GitHub still counts; a dismissed or replaced one is not. */
  approved?: boolean
}
