import type { ExecutionHostId } from '../../../../src/shared/execution-host/execution-host'
import type { GhAccountBinding } from '../../../../src/shared/github/accounts/account-binding'
import type { GitHubRepositoryIdentity } from '../../../../src/shared/github/repositories/repository-identity'
import type { GitLabProjectRef } from '../../../../src/shared/gitlab/gitlab-types'
import type { RpcMethodName } from '../../../../src/shared/rpc-contract/rpc-params-catalog.generated'
import type { RpcSendParams } from '../../../../src/shared/rpc-contract/rpc-send-params'
import type { HostedReviewProvider } from '../../../../src/shared/source-control/hosted-review/hosted-review-contracts'

type Repo = { repo: string }
type Worktree = { worktree: string }
type WakeWsl = { wakeWslDistro?: boolean }
type NoCache = { noCache?: boolean }
type GitHubItemType = 'issue' | 'pr'
type GitLabItemType = 'issue' | 'mr'
type GitHubState = 'open' | 'closed'
type GitLabState = 'opened' | 'closed'
type ProjectOwner = {
  owner: string
  ownerType: 'user' | 'organization'
  projectNumber: number
  host?: string
}
type ProjectField = { projectId: string; itemId: string; fieldId: string; host?: string }
type GitHubComment = { commentId: number }
type GitHubItem = Repo & { number: number; type?: GitHubItemType }
type GitHubPullRequestRepo = Repo & { prRepo?: GitHubRepositoryIdentity | null }
type GitHubPullRequest = GitHubPullRequestRepo & { prNumber: number }
type GitHubRefresh = 'manual' | 'active' | 'visible' | 'post-push' | 'swr' | 'watch'
type GitHubReviewers = GitHubPullRequest & { reviewers: string[] }
type GitHubIssueSource = Repo & { ownerRepo?: GitHubRepositoryIdentity }
type GitHubAccount = { expectedGhAccount?: GhAccountBinding | null }
type GitHubList = Repo & WakeWsl & NoCache & { limit?: number; page?: number }
type GitLabProject = Repo & { projectRef?: GitLabProjectRef | null }
type GitLabMergeRequest = GitLabProject & { iid: number }
type MergeMethod = { method?: 'merge' | 'squash' | 'rebase' }
type ExpectedHead = { expectedHeadSha?: string | null }
type CommentBody = { body: string }
type ReviewMetadata = { title?: string; body?: string }
type LabelPatch = { addLabels?: string[]; removeLabels?: string[] }
type AssigneePatch = { addAssignees?: string[]; removeAssignees?: string[] }
type GitHubIssuePatch = ReviewMetadata &
  LabelPatch &
  AssigneePatch & {
    state?: GitHubState
    stateReason?: 'completed' | 'not_planned' | 'duplicate'
    duplicateOf?: number
    baseBody?: string
    unconfirmedBodies?: string[]
  }
type CreateIssue = Repo & CommentBody & { title: string; clientWriteId?: string }
type ReviewBranch = Repo &
  WakeWsl & {
    branch: string
    linkedGitHubPR?: number | null
    fallbackGitHubPR?: number | null
    linkedGitLabMR?: number | null
    linkedBitbucketPR?: number | null
    linkedAzureDevOpsPR?: number | null
    linkedGiteaPR?: number | null
    currentHeadOid?: string | null
  }
type SlackBot = { botId: string; teamId?: string }
type SlackMirror = { sessionId: string }
type LinearWorkspace = { workspaceId?: string }
type LinearIssue = LinearWorkspace & { issueId: string }
type LinearTeam = LinearWorkspace & { teamId: string }
type LinearIssueList = LinearWorkspace & { limit?: number } & (
    | {
        team?: string
        cycle?: string
        label?: string
        query?: string
        state?: string
        cursor?: string
        orderBy?: 'createdAt' | 'updatedAt'
        project?: string
        release?: string
        assignee?: string
        delegate?: string
        parentId?: string
        priority?: number
        createdAt?: string
        updatedAt?: string
        includeArchived?: boolean
      }
    | {
        filter?: 'all' | 'assigned' | 'open' | 'created' | 'completed'
        teamIds?: string[]
        attributeFilter?: {
          stateIds: string[]
          priorities: number[]
          assignee: { kind: 'unassigned' } | { kind: 'user'; id: string } | null
          labelIds: string[]
        }
      }
  )
type JiraSite = { siteId?: string; strict?: boolean }
type JiraIssue = JiraSite & { key: string; mediaFormat?: 'reference' }

/** Sender parameters used only by the phone's pre-workbench paired-host workflows. */
type LegacyPairedHostRpcParams = {
  'bots.github.setDefaultBot': { botId: string | null; userId?: string }
  'bots.github.state': void
  'bots.github.unlink': { userId?: string }
  'bots.github.users': { query: string }
  'bots.linear.members': { workspaceId: string; query: string }
  'bots.linear.setDefaultBot': { workspaceId: string; botId: string | null }
  'bots.linear.state': void
  'bots.linear.unlink': { workspaceId: string }
  'bots.slack.members': SlackBot & { query: string }
  'bots.slack.remove': SlackBot
  'bots.slack.saveGrant': { refreshToken: string }
  'bots.slack.setPostAs': { botId: string; teamId: string } & (
    | { postAs: 'person' | 'computer'; setupState?: string }
    | { cancel: true }
  )
  'bots.slack.setUpApp': {
    botId: string
    teamId: string
    viaOrca?: true
    adminRequest?: 'offer' | 'send'
  }
  'bots.slack.state': SlackBot
  'connector.slackMirror.post': SlackMirror & {
    itemId: string
    action: 'delete' | 'retry' | 'dismiss'
  }
  'connector.slackMirror.set': SlackMirror & { on: boolean }
  'connector.slackMirror.status': SlackMirror
  'git.cancelGeneratePullRequestFields': Worktree
  'git.generatePullRequestFields': Worktree & {
    base: string
    title: string
    body: string
    draft: boolean
    provider?: HostedReviewProvider | 'unsupported'
    useTemplate?: boolean
  }
  'github.addIssueComment': GitHubItem & CommentBody & { prRepo?: GitHubRepositoryIdentity | null }
  'github.addPRReviewComment': GitHubPullRequest &
    CommentBody & { commitId: string; path: string; line: number; startLine?: number }
  'github.addPRReviewCommentReply': GitHubPullRequest &
    GitHubComment &
    CommentBody & { threadId?: string; path?: string; line?: number }
  'github.countWorkItems': Repo & WakeWsl & { query?: string }
  'github.createIssue': CreateIssue & { labels?: string[]; assignees?: string[] }
  'github.listAssignableUsers': GitHubIssueSource & GitHubAccount
  'github.listLabels': GitHubIssueSource & GitHubAccount & { includeColors?: boolean }
  'github.listWorkItems': GitHubList & { query?: string }
  'github.listWorkItemsBatch': GitHubList & { queries: string[] }
  'github.markPRDraft': GitHubPullRequest
  'github.markPRReadyForReview': GitHubPullRequest
  'github.mergePR': GitHubPullRequest & MergeMethod & ExpectedHead
  'github.prCheckDetails': GitHubPullRequestRepo &
    WakeWsl & {
      checkRunId?: number
      workflowRunId?: number
      checkName?: string
      url?: string | null
    }
  'github.prChecks': GitHubPullRequest &
    NoCache &
    WakeWsl & { headSha?: string; userRefresh?: boolean; reason?: GitHubRefresh }
  'github.prComments': GitHubPullRequest & NoCache & WakeWsl
  'github.prFileContents': GitHubPullRequest & {
    path: string
    oldPath?: string
    status: 'changed' | 'modified' | 'added' | 'removed' | 'renamed' | 'copied' | 'unchanged'
    headSha: string
    baseSha: string
  }
  'github.prForBranch': Repo &
    WakeWsl & {
      branch: string
      reason?: GitHubRefresh
      userRefresh?: boolean
      acceptRevalidationOnly?: boolean
      selected?: boolean
      linkedPRNumber?: number | null
      linkedPRUrl?: string
      fallbackPRNumber?: number | null
      acceptMergedFallbackPR?: boolean
      currentHeadOid?: string | null
    }
  'github.project.addIssueCommentBySlug': GitHubRepositoryIdentity &
    CommentBody & { number: number }
  'github.project.clearItemField': ProjectField
  'github.project.deleteIssueCommentBySlug': GitHubRepositoryIdentity & GitHubComment
  'github.project.listAccessible': { host?: string }
  'github.project.listAssignableUsersBySlug': GitHubRepositoryIdentity & { seedLogins?: string[] }
  'github.project.listIssueTypesBySlug': GitHubRepositoryIdentity
  'github.project.listLabelsBySlug': GitHubRepositoryIdentity
  'github.project.listViews': ProjectOwner
  'github.project.resolveRef': { input: string; host?: string }
  'github.project.updateIssueBySlug': GitHubRepositoryIdentity & {
    number: number
    updates: GitHubIssuePatch
  }
  'github.project.updateIssueCommentBySlug': GitHubRepositoryIdentity & GitHubComment & CommentBody
  'github.project.updateIssueTypeBySlug': GitHubRepositoryIdentity & {
    number: number
    issueTypeId: string | null
  }
  'github.project.updateItemField': ProjectField & { value: unknown }
  'github.project.updatePullRequestBySlug': GitHubRepositoryIdentity & {
    number: number
    updates: Pick<GitHubIssuePatch, 'state' | 'title' | 'body' | 'baseBody' | 'unconfirmedBodies'>
  }
  'github.project.viewTable': ProjectOwner & {
    viewId?: string
    viewNumber?: number
    viewName?: string
    queryOverride?: string
  }
  'github.project.workItemDetailsBySlug': GitHubRepositoryIdentity & {
    number: number
    type: GitHubItemType
  }
  'github.removePRReviewers': GitHubReviewers
  'github.repoIssueSource': Repo & {
    repoHostId?: ExecutionHostId
    preference?: 'origin' | 'auto' | 'upstream'
  }
  'github.repoSlug': Repo & WakeWsl
  'github.requestPRReviewers': GitHubReviewers
  'github.rerunPRChecks': GitHubPullRequest & NoCache & { headSha?: string; failedOnly?: boolean }
  'github.resolveReviewThread': GitHubPullRequestRepo & { threadId: string; resolve: boolean }
  'github.setPRAutoMerge': GitHubPullRequest & MergeMethod & { enabled: boolean }
  'github.setPRFileViewed': GitHubPullRequestRepo &
    GitHubAccount & { pullRequestId: string; path: string; viewed: boolean }
  'github.updateIssue': GitHubIssueSource & { number: number; updates: GitHubIssuePatch }
  'github.updatePR': GitHubPullRequest & { updates: ReviewMetadata }
  'github.updatePRState': GitHubPullRequest & { updates: { state: GitHubState } }
  'github.updatePRTitle': GitHubPullRequest & { title: string }
  'github.workItem': GitHubItem
  'github.workItemByOwnerRepo': Repo & {
    owner: string
    ownerRepo: string
    number: number
    type: GitHubItemType
    host?: string
    preview?: boolean
    speculative?: boolean
    omitMergeSettings?: boolean
  }
  'github.workItemDetails': GitHubItem & GitHubIssueSource & GitHubAccount & { canonical?: boolean }
  'gitlab.addIssueComment': GitLabProject & CommentBody & { number: number }
  'gitlab.addMRComment': GitLabMergeRequest & CommentBody
  'gitlab.createIssue': CreateIssue
  'gitlab.jobTrace': GitLabProject & { jobId: number; logExcerpt?: boolean }
  'gitlab.listAssignableUsers': Repo & WakeWsl
  'gitlab.listWorkItems': Repo &
    WakeWsl & {
      state?: GitLabState | 'all' | 'merged'
      page?: number
      perPage?: number
      query?: string
    }
  'gitlab.mergeMR': GitLabMergeRequest & MergeMethod & ExpectedHead
  'gitlab.resolveMRDiscussion': GitLabMergeRequest & { discussionId: string; resolved: boolean }
  'gitlab.retryJob': GitLabProject & { jobId: number }
  'gitlab.todos': Repo & WakeWsl
  'gitlab.updateIssue': GitLabProject & {
    number: number
    updates: ReviewMetadata & LabelPatch & AssigneePatch & { state?: GitLabState }
  }
  'gitlab.updateMR': GitLabMergeRequest & {
    updates: ReviewMetadata & LabelPatch & { readyForReview?: true }
  }
  'gitlab.updateMRReviewers': GitLabMergeRequest & { reviewerIds: number[] }
  'gitlab.updateMRState': GitLabMergeRequest & { state: GitLabState }
  'gitlab.workItemByPath': Repo & { host: string; path: string; iid: number; type: GitLabItemType }
  'gitlab.workItemDetails': GitLabMergeRequest &
    WakeWsl & { type: GitLabItemType; includeReviewDetails?: boolean; markViewerComments?: boolean }
  'hostedReview.create': Repo & {
    provider: string
    base: string
    title: string
    worktree?: string
    head?: string
    body?: string
    draft?: boolean
    useTemplate?: boolean
  }
  'hostedReview.detectProvider': Repo
  'hostedReview.forBranch': ReviewBranch & {
    taskFolderWorktreeId?: string
    force?: boolean
    userRefresh?: boolean
    reportReadOutcome?: boolean
    admissionTier?: 'background' | 'status' | 'interactive'
    active?: boolean
  }
  'hostedReview.getCreationEligibility': ReviewBranch & {
    worktree?: string
    base?: string | null
    hasUncommittedChanges?: boolean
    hasUpstream?: boolean
    ahead?: number
    behind?: number
  }
  'jira.connect': {
    siteUrl: string
    apiToken: string
    email?: string
    authType?: 'server' | 'cloud'
  }
  'jira.getIssue': JiraIssue
  'jira.issueComments': JiraIssue
  'jira.listIssues':
    | (JiraSite & {
        filter?: 'all' | 'done' | 'assigned' | 'reported'
        limit?: number
        filters?: { currentSprint?: boolean; statuses?: string[] }
      })
    | undefined
  'jira.searchIssues': JiraSite & { jql: string; limit?: number }
  'jira.status': void
  'linear.addIssueComment': LinearIssue & CommentBody
  'linear.connect': { apiKey: string }
  'linear.createIssue': LinearTeam & {
    title: string
    description?: string
    parentIssueId?: string
    projectId?: string | null
    stateId?: string
    priority?: number
    assigneeId?: string | null
    labelIds?: string[]
    clientWriteId?: string
  }
  'linear.getIssue': LinearWorkspace & { id: string }
  'linear.issueComments': LinearIssue
  'linear.listIssues': LinearIssueList | undefined
  'linear.listTeams': LinearWorkspace | undefined
  'linear.searchIssues': LinearWorkspace & { query: string; limit?: number }
  'linear.selectWorkspace': { workspaceId: string }
  'linear.status': void
  'linear.teamStates': LinearTeam
  'linear.updateIssue': LinearWorkspace & {
    id: string
    updates: {
      stateId?: string
      title?: string
      description?: string
      assigneeId?: string | null
      estimate?: number | null
      priority?: number
      labelIds?: string[]
      addedLabelIds?: string[]
      removedLabelIds?: string[]
      projectId?: string | null
    }
  }
  'worktree.resolveMrBase': Repo &
    WakeWsl & {
      mrIid: number
      sourceBranch?: string
      targetBranch?: string
      isCrossRepository?: boolean
    }
  'worktree.resolvePrBase': Repo &
    WakeWsl & {
      prNumber: number
      headRefName?: string
      baseRefName?: string
      isCrossRepository?: boolean
    }
}

type LegacyConnectorSource = 'linear' | 'github'
type OlderParams = {
  'bots.connect.start': { source: LegacyConnectorSource; switchAccount: boolean }
  'bots.connect.cancel': { source: LegacyConnectorSource }
}

export type MobileRpcMethodName = RpcMethodName | keyof LegacyPairedHostRpcParams

export type MobileRpcSendParams<Method extends MobileRpcMethodName> = Method extends RpcMethodName
  ? RpcSendParams<Method> | (Method extends keyof OlderParams ? OlderParams[Method] : never)
  : Method extends keyof LegacyPairedHostRpcParams
    ? LegacyPairedHostRpcParams[Method]
    : never
