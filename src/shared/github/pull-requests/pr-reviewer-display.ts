import type { GitHubAssignableUser } from './pull-request-types'
import type { GitHubWorkItem } from '../work-items/work-item-types'

type ReviewDisplayItem = Pick<GitHubWorkItem, 'reviewDecision' | 'reviewRequests' | 'latestReviews'>
export type GitHubPRPrimaryReviewer = Pick<GitHubAssignableUser, 'login' | 'avatarUrl'> & {
  name?: string | null
}
export type GitHubPRReviewerRow = GitHubPRPrimaryReviewer & {
  stateLabel: string
}

function formatReviewState(state: string | null | undefined): string {
  switch (state) {
    case 'APPROVED':
      return 'Approved'
    case 'CHANGES_REQUESTED':
      return 'Changes requested'
    case 'COMMENTED':
      return 'Commented'
    case 'DISMISSED':
      return 'Dismissed'
    case 'PENDING':
      return 'Pending'
    case null:
    case undefined:
    default:
      return 'Reviewed'
  }
}

export function getGitHubPRPrimaryReviewer(
  item: ReviewDisplayItem
): GitHubPRPrimaryReviewer | null {
  const requested = (item.reviewRequests ?? []).find((user) => user.login.trim())
  if (requested) {
    return requested
  }
  const reviewed = (item.latestReviews ?? []).find((review) => review.login.trim())
  if (reviewed) {
    return {
      login: reviewed.login,
      avatarUrl: reviewed.avatarUrl ?? '',
      name: null
    }
  }
  return null
}

export function getGitHubPRReviewerRows(item: ReviewDisplayItem): GitHubPRReviewerRow[] {
  const byLogin = new Map<string, GitHubPRReviewerRow>()
  for (const user of item.reviewRequests ?? []) {
    const login = user.login.trim()
    if (!login) {
      continue
    }
    byLogin.set(login.toLowerCase(), {
      login,
      name: user.name,
      avatarUrl: user.avatarUrl,
      stateLabel: 'Requested'
    })
  }
  for (const review of item.latestReviews ?? []) {
    const login = review.login.trim()
    const key = login.toLowerCase()
    if (!login || byLogin.has(key)) {
      continue
    }
    byLogin.set(key, {
      login,
      name: null,
      avatarUrl: review.avatarUrl ?? '',
      stateLabel: formatReviewState(review.state)
    })
  }
  return Array.from(byLogin.values())
}
