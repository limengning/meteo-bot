import type { GlobalSettings } from '../../settings/global-settings-types'
import {
  LOCAL_EXECUTION_HOST_ID,
  normalizeExecutionHostId,
  toSshExecutionHostId
} from '../../execution-host/execution-host'

export type RuntimeFocusSettings =
  | Pick<GlobalSettings, 'activeRuntimeEnvironmentId'>
  | null
  | undefined

export function getGitHubRepoCacheKey(
  repoPath: string,
  repoId: string | undefined,
  suffix: string,
  settings?: RuntimeFocusSettings,
  connectionId?: string | null,
  executionHostId?: string | null,
  hasRepoOwner = false
): string {
  // Scope caches by execution owner: runtime/SSH hosts may observe different remotes at the same repo path.
  return composeRepoCacheKey(
    getGitHubCacheHostScope(settings, connectionId, executionHostId, hasRepoOwner),
    repoId ?? repoPath,
    suffix
  )
}

/** Repo cache keys use [scope::]owner::suffix; absent scope means this computer. repoCacheKeyHostId reads the shape back. */
export function composeRepoCacheKey(
  scope: string | null | undefined,
  owner: string,
  suffix: string
): string {
  return scope ? `${scope}::${owner}::${suffix}` : `${owner}::${suffix}`
}

function getGitHubCacheHostScope(
  settings?: RuntimeFocusSettings,
  connectionId?: string | null,
  executionHostId?: string | null,
  hasRepoOwner = false
): string | null {
  const hostId = normalizeExecutionHostId(executionHostId)
  if (hostId) {
    return hostId === LOCAL_EXECUTION_HOST_ID ? null : hostId
  }
  const sshConnectionId = connectionId?.trim()
  if (sshConnectionId) {
    return toSshExecutionHostId(sshConnectionId)
  }
  // Known repos without remote/runtime ownership are local; only missing owner context inherits focused runtime scope.
  if (hasRepoOwner) {
    return null
  }
  const runtimeEnvironmentId = settings?.activeRuntimeEnvironmentId?.trim()
  if (runtimeEnvironmentId) {
    return `runtime:${encodeURIComponent(runtimeEnvironmentId)}`
  }
  return null
}

export function getLegacyGitHubRepoCacheKey(
  repoPath: string,
  repoId: string | undefined,
  suffix: string
): string {
  return composeRepoCacheKey(null, repoId ?? repoPath, suffix)
}

export function getGitHubPRCacheKey(
  repoPath: string,
  repoId: string | undefined,
  branch: string,
  settings?: RuntimeFocusSettings,
  connectionId?: string | null,
  executionHostId?: string | null,
  hasRepoOwner = false
): string {
  return getGitHubRepoCacheKey(
    repoPath,
    repoId,
    branch,
    settings,
    connectionId,
    executionHostId,
    hasRepoOwner
  )
}

export function getLegacyGitHubPRCacheKey(
  repoPath: string,
  repoId: string | undefined,
  branch: string
): string {
  return getLegacyGitHubRepoCacheKey(repoPath, repoId, branch)
}

/** Every key a repo's branch PR may sit under in the cache, the repo-scoped one first. */
export function getGitHubPRCacheKeyCandidates(
  repo: { path: string; id: string; connectionId?: string | null; executionHostId?: string | null },
  branch: string
): string[] {
  return [
    getGitHubPRCacheKey(
      repo.path,
      repo.id,
      branch,
      null,
      repo.connectionId,
      repo.executionHostId,
      true
    ),
    getLegacyGitHubPRCacheKey(repo.path, repo.id, branch),
    getLegacyGitHubPRCacheKey(repo.path, undefined, branch)
  ]
}
