// Bot-item PR ref collection and cross-platform file-link path containment for bot cleanup.
import { botItemPrRefOfUrl } from '#shared/bots/items/bot-items'
import type { PRInfo } from '#shared/github/pull-requests/pull-request-types'
import type { Repo } from '#shared/repository/repo-types'
import {
  readWorkspaceReviewPR,
  type PRCacheView
} from '#shared/sidebar-list/feed-facts/workspace-review-facts'
import { getReadonlyWorkspaceAttachments } from '#shared/workspace-attachments/workspace-attachments'
import type { WorkspaceAttachment, Worktree } from '#shared/worktree/types'
import {
  buildHeldFileAncestorKeySet,
  normalizePathForContainment
} from '../../../bots/items/bot-item-file-path-containment'

export { normalizePathForContainment } from '../../../bots/items/bot-item-file-path-containment'

export type WorktreeReviewView = Pick<
  Worktree,
  | 'branch'
  | 'linkedPR'
  | 'suppressedGitHubPR'
  | 'linkedItems'
  | 'linkedWorkItem'
  | 'linkedTaskSourceContext'
  | 'linkedGitLabMR'
  | 'linkedBitbucketPR'
  | 'linkedAzureDevOpsPR'
  | 'linkedGiteaPR'
>

export function toWorktreeReviewView(
  branch: string,
  meta: Partial<Omit<WorktreeReviewView, 'branch'>> | undefined
): WorktreeReviewView {
  return {
    branch,
    linkedPR: meta?.linkedPR ?? null,
    suppressedGitHubPR: meta?.suppressedGitHubPR,
    linkedItems: meta?.linkedItems,
    linkedWorkItem: meta?.linkedWorkItem,
    linkedTaskSourceContext: meta?.linkedTaskSourceContext,
    linkedGitLabMR: meta?.linkedGitLabMR,
    linkedBitbucketPR: meta?.linkedBitbucketPR,
    linkedAzureDevOpsPR: meta?.linkedAzureDevOpsPR,
    linkedGiteaPR: meta?.linkedGiteaPR
  }
}

function attachmentSourceContextRepo(
  attachment: WorkspaceAttachment
): { host: string; owner: string; repo: string } | null {
  const identity = attachment.taskSourceContext?.providerIdentity
  if (!identity || identity.provider !== 'github') {
    return null
  }
  const owner = identity.owner?.trim().toLowerCase()
  const repo = identity.repo?.trim().toLowerCase()
  if (!owner || !repo) {
    return null
  }
  const host = (identity.host?.trim() || 'github.com').toLowerCase()
  return { host, owner, repo }
}

function addPrUrlAndCanonicalRef(refs: Set<string>, rawUrl: string): void {
  const trimmed = rawUrl.trim()
  if (!trimmed) {
    return
  }
  refs.add(trimmed)
  const canonical = botItemPrRefOfUrl(trimmed)
  if (canonical) {
    refs.add(canonical)
  }
}

/** Collects canonical (`owner/repo#n`) and URL PR refs a worktree can match in `item_links(kind='pr'|'url')`. */
export function collectWorktreePrItemRefs(
  worktree: WorktreeReviewView,
  repo: Pick<Repo, 'id' | 'path' | 'connectionId' | 'executionHostId'>,
  prCache: PRCacheView<PRInfo>
): string[] {
  const refs = new Set<string>()
  const pr = readWorkspaceReviewPR(worktree, repo, prCache)
  if (pr?.url) {
    addPrUrlAndCanonicalRef(refs, pr.url)
  }
  for (const attachment of getReadonlyWorkspaceAttachments(worktree)) {
    if (attachment.type !== 'pr' && attachment.type !== 'mr') {
      continue
    }
    if (attachment.url) {
      addPrUrlAndCanonicalRef(refs, attachment.url)
    }
    const sourceRepo = attachmentSourceContextRepo(attachment)
    if (sourceRepo && attachment.number !== undefined) {
      refs.add(`${sourceRepo.owner}/${sourceRepo.repo}#${attachment.number}`)
    }
  }
  return [...refs]
}

/** O(worktrees + fileLinks × pathDepth) containment index: which worktrees contain an active bot-item file link. */
export function buildHeldFileWorktreeIds(
  worktrees: readonly { worktreeId: string; path: string }[],
  filePaths: readonly string[]
): ReadonlySet<string> {
  if (worktrees.length === 0 || filePaths.length === 0) {
    return new Set()
  }
  const ancestorKeys = buildHeldFileAncestorKeySet(filePaths)
  const held = new Set<string>()
  for (const wt of worktrees) {
    const key = normalizePathForContainment(wt.path)
    if (key && ancestorKeys.has(key)) {
      held.add(wt.worktreeId)
    }
  }
  return held
}
