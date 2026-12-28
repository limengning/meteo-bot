import type { GitPushTarget } from '../../../shared/worktree/types'

export type SelectedReviewBranchInput = {
  branchNameOverride?: string
  linkedPR?: number | null
  linkedGitLabMR?: number | null
  linkedBitbucketPR?: number | null
  linkedAzureDevOpsPR?: number | null
  linkedGiteaPR?: number | null
  pushTarget?: GitPushTarget
}

type SelectedReviewBranch = {
  provider: 'github' | 'gitlab' | 'bitbucket' | 'azure-devops' | 'gitea'
  number: number
}

/** Provider reviews left with the integrations: a create never adopts one, whatever a request says. */
export function getSelectedReviewBranch(
  _args: SelectedReviewBranchInput
): SelectedReviewBranch | null {
  return null
}
