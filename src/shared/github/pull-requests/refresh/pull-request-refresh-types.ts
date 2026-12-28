import type { RepoKind } from '../../../repository/repo-types'
import type { CheckStatus, PRMergeableState, PRState } from '../pull-request-types'

export type PRRevalidationOnly = { revalidation: { invalidated: true; retryAfterMs: number } }

export function isPRRevalidationOnly(value: unknown): value is PRRevalidationOnly {
  if (!value || typeof value !== 'object' || 'kind' in value || !('revalidation' in value)) {
    return false
  }
  const receipt = value.revalidation
  return (
    !!receipt &&
    typeof receipt === 'object' &&
    'invalidated' in receipt &&
    receipt.invalidated === true &&
    'retryAfterMs' in receipt &&
    typeof receipt.retryAfterMs === 'number' &&
    Number.isFinite(receipt.retryAfterMs) &&
    receipt.retryAfterMs >= 0
  )
}

export const PR_REFRESH_BACKEND_READY = 'gh:prRefreshBackendReady'
export const PR_REFRESH_BACKEND_INCARNATION = 'gh:prRefreshBackendIncarnation'

export type GitHubPRRefreshAlias = {
  cacheKey: string
  repoId?: string
  repoPath: string
  branch: string
  worktreeId?: string
  connectionId?: string | null
  executionHostId?: string | null
  linkedPRNumber?: number | null
  /** Saved URL of the linked PR; names its repository when no git remote does. */
  linkedPRUrl?: string
  fallbackPRNumber?: number | null
  fallbackPRSource?: 'explicit' | 'pr-cache' | 'hosted-review' | null
  // Carry request-time HEAD so merged PR containment can confirm divergence before consumers clear durable links.
  currentHeadOid?: string | null
}

export type GitHubPRRefreshCandidate = GitHubPRRefreshAlias & {
  repoKind: RepoKind
  repoId: string
  isBare?: boolean
  isArchived?: boolean
  connectionId?: string | null
  executionHostId?: string | null
  connectionState?: 'connected' | 'disconnected' | 'unknown'
  isSelected?: boolean
  cachedHeadOid?: string | null
  cachedFetchedAt?: number | null
  cachedHasPR?: boolean | null
  cachedPRState?: PRState | null
  cachedChecksStatus?: CheckStatus | null
  cachedMergeable?: PRMergeableState | null
  cachedMergeStateStatus?: string | null
  localGitOptions?: {
    wslDistro?: string
  }
}
