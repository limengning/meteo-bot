import type { ExecutionHostId } from '../../execution-host/execution-host'
import { GITHUB_ISSUE_CLOSE_REASONS } from '../../work-items/issue-mutation-types'
import type { PRCheckDetail } from '../checks/check-types'
import type { GitHubIssueTimelineItem, PRComment } from '../comments/comment-types'
import type {
  CheckStatus,
  GitHubAssignableUser,
  GitHubPRFile,
  GitHubPRMergeMethodSettings,
  GitHubPRReviewSummary,
  PRMergeableState,
  PRReviewDecision,
  ProviderCheckSummary
} from '../pull-requests/pull-request-types'
import type { GitHubPRViewerReview } from '../pull-requests/pr-review-submission'
import type { GitHubRepositoryIdentity } from '../repositories/repository-identity'

export const GITHUB_ISSUE_STATE_REASONS = [...GITHUB_ISSUE_CLOSE_REASONS, 'reopened'] as const
export type GitHubIssueStateReason = (typeof GITHUB_ISSUE_STATE_REASONS)[number]

export type GitHubWorkItem = {
  id: string
  type: 'issue' | 'pr'
  number: number
  title: string
  state: 'open' | 'closed' | 'merged' | 'draft'
  /** Issue-only; older hosts omit it. */
  stateReason?: GitHubIssueStateReason | null
  url: string
  labels: string[]
  /** 6-digit hex color per label name; absent on older hosts or uncolored labels. */
  labelColors?: Record<string, string>
  updatedAt: string
  /** Cross-repo lists merge on it; older hosts omit it. */
  createdAt?: string
  author: string | null
  // Use API avatars for GHE logins absent on github.com (#8784). gh-pr-view omits them; UI falls back through login URL to initials.
  authorAvatarUrl?: string
  branchName?: string
  baseRefName?: string
  // Head SHA enables cached check-run requests instead of per-row gh pr checks.
  headSha?: string
  prRepo?: GitHubRepositoryIdentity
  /** GHES API host that read this issue when its web URL may name another host. */
  apiHost?: string
  additions?: number
  deletions?: number
  changedFiles?: number
  /** Issue-only; older hosts omit it. */
  commentCount?: number
  /** Issue-only; open blocking dependencies, omitted when none or the host lacks the summary. */
  openBlockerCount?: number
  reviewDecision?: PRReviewDecision | null
  reviewRequests?: GitHubAssignableUser[]
  /** Team reviewers have no login, so reviewRequests omits them. */
  hasTeamReviewRequests?: boolean
  latestReviews?: GitHubPRReviewSummary[]
  assignees?: GitHubAssignableUser[]
  checksStatus?: CheckStatus
  checksSummary?: ProviderCheckSummary
  mergeable?: PRMergeableState
  autoMergeEnabled?: boolean
  autoMergeAllowed?: boolean | null
  mergeQueueRequired?: boolean | null
  /** False only when GitHub reports the viewer lacks write access to the PR's repository. */
  viewerCanMerge?: boolean | null
  mergeMethodSettings?: GitHubPRMergeMethodSettings
  mergeStateStatus?: string | null
  maintainerCanModify?: boolean
  // Fork heads use refs/pull/<N>/head for creation and a separate push target in resolvePrBase.
  isCrossRepository?: boolean
  /** Renderer fetches/optimistic stubs stamp origin repo for cross-repo pills and open-in-browser routing. */
  repoId: string
  /** Repo ids can repeat across hosts; stamp the producing host so actions cannot target a same-id twin. */
  repoHostId?: ExecutionHostId
}

export type GitHubWorkItemDetails = {
  // Main lacks Orca Repo.id; renderer stamps it when storing details.
  item: Omit<GitHubWorkItem, 'repoId'>
  body: string
  /** True when the description could not be read, so `body` is not known to be empty. */
  bodyUnavailable?: boolean
  /** Set with `bodyUnavailable` when the comments were still read; false when some of a PR's were not. */
  commentsLoaded?: boolean
  bodyImageUrls?: Record<string, string>
  comments: PRComment[]
  /** Issue-only provider activity such as assignment, references, project moves, and state changes. */
  timelineItems?: GitHubIssueTimelineItem[]
  /** Only set for PRs. Head/base SHAs used by the Files tab to fetch per-file content. */
  headSha?: string
  baseSha?: string
  /** GraphQL node ID required by GitHub's file-viewed mutations. Only set for PRs. */
  pullRequestId?: string
  /** PRs only; absent when GitHub or an older host didn't say. */
  viewerReview?: GitHubPRViewerReview
  checks?: PRCheckDetail[]
  files?: GitHubPRFile[]
  /** Only set for PRs. True when the file fetch failed (rate limit, auth,
   *  unresolved remote) rather than the PR genuinely having no changed files. */
  filesUnavailable?: boolean
  participants?: GitHubAssignableUser[]
  /** Logins of current assignees. Only set for issues. */
  assignees?: string[]
}

export const GITHUB_WORK_ITEMS_BATCH_MAX = 4
