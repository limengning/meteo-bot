import type { ExecutionHostId } from '../execution-host/execution-host'
import type { CheckStatus, ProviderCheckSummary } from '../github/pull-requests/pull-request-types'
import type { HostedReviewDecision } from '../source-control/hosted-review/hosted-review-contracts'

// Why: flat owner/repo is inadequate — projects nest (`group/subgroup/project`) and self-hosted hosts must travel with the path for URL/glab targeting.
// `subfolder` is the instance's relative URL root: API paths omit it, web URLs need it.
export type GitLabProjectRef = { host: string; path: string; subfolder?: string }

// Retain GitLab-native opened state rather than ambiguously mapping to GitHub open.

export type MRState = 'opened' | 'closed' | 'merged' | 'locked' | 'draft'
// Why: glab has no structured `mergeable`; we project `detailed_merge_status`/`has_conflicts` onto GitHub's three-value shape.
export type MRMergeableState = 'MERGEABLE' | 'CONFLICTING' | 'UNKNOWN'

// Why: GitLab emoji awards are open-ended, so we carry the raw award name and let the renderer decide.
export type GitLabReaction = {
  name: string
  count: number
}

export type MRComment = {
  id: number
  author: string
  authorAvatarUrl: string
  body: string
  createdAt: string
  url: string
  reactions?: GitLabReaction[]
  /** File path for inline review comments (absent for top-level discussion notes). */
  path?: string
  /** GitLab discussion ID (inline review comments only). Used to resolve/unresolve via `glab api`. */
  threadId?: string
  /** Whether the discussion has been resolved. Only meaningful when threadId is set. */
  isResolved?: boolean
  /** True when the note was placed on an older MR head, so `line` may not match the current code. */
  isOutdated?: boolean
  /** LEFT notes sit on removed lines, so `line` counts old-file lines. Absent for every other note. */
  side?: 'LEFT' | 'RIGHT'
  line?: number
  startLine?: number
  /** True when GitLab marks the author as a bot. Mirrors GitHub PRComment.isBot. */
  isBot?: boolean
  /** True only when the author is the glab account that read the thread; not looked up by Checks polling or desktop detail reads. Mirrors GitHub PRComment.viewerDidAuthor. */
  viewerDidAuthor?: boolean
}

export type GitLabJobTraceResult = { ok: true; trace: string } | { ok: false; error: string }

export type GitLabAssignableUser = {
  id?: number
  username: string
  name: string | null
  avatarUrl: string
  state?: string | null
}

export type GitLabMRApprovalRule = {
  id: number
  name: string
  approvalsRequired: number
  approved: boolean
}

export type GitLabMRApprovalState = {
  approvalsRequired: number | null
  approvalsLeft: number | null
  approvedBy: GitLabAssignableUser[]
  rules: GitLabMRApprovalRule[]
}

export type GitLabWorkItem = {
  id: string
  type: 'issue' | 'mr'
  number: number
  title: string
  state: 'opened' | 'closed' | 'merged' | 'locked' | 'draft'
  url: string
  labels: string[]
  createdAt?: string
  updatedAt: string
  author: string | null
  branchName?: string
  baseRefName?: string
  /** True when an MR's source branch lives in a fork. Fork MRs are disabled in v1 — resolving a fork head from the source branch alone isn't safe. */
  isCrossRepository?: boolean
  /** Stamped by the renderer so cross-project views can attribute rows. Mirrors GitHubWorkItem.repoId. */
  repoId: string
  /** Why: mirrors GitHubWorkItem.repoHostId; the renderer stamps the host whose row returned it,
   *  so a twin's item resolves its own row (`getWorkItemRepo`), never the other host's. */
  repoHostId?: ExecutionHostId
  /** Exact GitLab project that produced this row — mutations/details use it instead of re-resolving the repo preference. */
  projectRef?: GitLabProjectRef
  checksSummary?: ProviderCheckSummary
  mergeable?: MRMergeableState
  reviewDecision?: HostedReviewDecision
  reviewerCount?: number
}

export type GitLabMRFile = {
  path: string
  oldPath?: string
  status: 'added' | 'modified' | 'removed' | 'renamed' | 'copied' | 'changed' | 'unchanged'
  additions: number
  deletions: number
  /** GitLab marks files above its diff size limit as binary; we skip content fetches for these. */
  isBinary: boolean
  diff?: string
}

// Reserve pinned alongside recents, matching GitHub settings without another migration for a future picker.
export type GitLabProjectSettings = {
  pinned: { host: string; path: string }[]
  recent: { host: string; path: string; lastOpenedAt: string }[]
}

// Why: per-job pipeline status for the dialog's Pipeline tab. Mirrors PRCheckDetail so the rendering component is reusable.
export type GitLabPipelineJob = {
  id: number
  pipelineId?: number
  /** Project that owns the job; absent means the MR project. */
  projectRef?: GitLabProjectRef
  name: string
  /** GitLab stage name, e.g. 'build' / 'test' / 'deploy'. */
  stage: string
  /** Raw GitLab job status — 'success' / 'failed' / 'running' / 'pending' / 'canceled' / 'skipped' / 'manual' / 'created' / 'preparing'. */
  status: string
  allowFailure?: boolean
  webUrl: string
  /** Duration in seconds. null when the job hasn't finished. */
  duration: number | null
  /** Provider ISO times; absent from older Orca servers and from jobs that haven't started. */
  startedAt?: string
  finishedAt?: string
}

// The MR's own pipeline; its status is the pipeline verdict even when its job list is partial or empty.
export type GitLabPipeline = {
  id: number
  status: string
  /** Pipeline-level verdict, settled by the MR status rule from the same reply. */
  checkStatus?: CheckStatus
  webUrl?: string | null
  /** Commit and ref the pipeline ran on; absent from older Orca servers. */
  sha?: string
  ref?: string
  startedAt?: string
  finishedAt?: string
}

// Flatten discussions into the work-item details comment list.
export type GitLabWorkItemDetails = {
  /** repoId is stamped by the renderer's caller — the main process doesn't know Orca's Repo.id. */
  item: Omit<GitLabWorkItem, 'repoId'>
  body: string
  comments: MRComment[]
  /** MR-only head/base SHAs used for per-file content retrieval. */
  headSha?: string
  baseSha?: string
  startSha?: string
  files?: GitLabMRFile[]
  pipeline?: GitLabPipeline
  /** MR-only — populated when the MR's head_pipeline exists. */
  pipelineJobs?: GitLabPipelineJob[]
  /** MR-only reviewers and approval status. */
  reviewers?: GitLabAssignableUser[]
  approvalState?: GitLabMRApprovalState
  participants?: GitLabAssignableUser[]
  /** Issue-only — usernames of current assignees. */
  assignees?: string[]
}

export type GitLabMRUpdate = {
  title?: string
  body?: string
  addLabels?: string[]
  removeLabels?: string[]
  readyForReview?: true
}
