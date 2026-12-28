// Cloud uses email/token Basic auth and REST v3; Server/Data Center uses PAT Bearer auth and REST v2. Legacy absent values mean cloud.
export type JiraAuthType = 'cloud' | 'server'

export type JiraSite = {
  id: string
  siteUrl: string
  email: string
  displayName: string
  accountId: string
  authType?: JiraAuthType
  // REST gateway for scoped Cloud tokens; siteUrl remains the browse-link origin.
  apiBaseUrl?: string
}

export type JiraSiteSelection = (string & {}) | 'all'

export type JiraProject = {
  id: string
  key: string
  name: string
  siteId?: string
  siteName?: string
}

export type JiraIssueType = {
  id: string
  name: string
  description?: string
  iconUrl?: string
  subtask?: boolean
}

export type JiraUser = {
  accountId: string
  displayName: string
  email?: string | null
  avatarUrl?: string
}

export type JiraPriority = {
  id: string
  name: string
  iconUrl?: string
}

export type JiraStatus = {
  id: string
  name: string
  categoryKey: string
  categoryName: string
  colorName?: string
}

export type JiraIssue = {
  id: string
  key: string
  siteId?: string
  siteName?: string
  title: string
  description?: string
  url: string
  project: JiraProject
  issueType: JiraIssueType
  status: JiraStatus
  labels: string[]
  assignee?: JiraUser
  reporter?: JiraUser
  priority?: JiraPriority
  /** Parent issue (epic for stories, parent story for subtasks). */
  parent?: { key: string; title: string; issueTypeName?: string }
  sprint?: string
  storyPoints?: number
  originalEstimateSeconds?: number
  remainingEstimateSeconds?: number
  updatedAt: string
  createdAt: string
}

export type JiraIssueFilter = 'assigned' | 'reported' | 'all' | 'done'
