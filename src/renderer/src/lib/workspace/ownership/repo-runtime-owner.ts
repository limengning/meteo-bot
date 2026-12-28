import {
  getRepoExecutionHostId,
  parseExecutionHostId
} from '../../../../../shared/execution-host/execution-host'
import type { GlobalSettings } from '../../../../../shared/settings/global-settings-types'
import type { Repo } from '../../../../../shared/repository/repo-types'
import { ipcOrRuntimeTargetForHostId } from '@/runtime/rpc/targets/runtime-client-target'
import type { RuntimeClientTarget } from '../../../../../shared/remote-runtime/host-catalog/runtime-client-target'

type RepoOwnerRow = Pick<Repo, 'id' | 'connectionId' | 'executionHostId'>

export type RepoRuntimeOwnerState<T extends RepoOwnerRow = RepoOwnerRow> = {
  repos?: readonly T[]
  settings?: Pick<GlobalSettings, 'activeRuntimeEnvironmentId'> | null
}

/** The only row with this id; a twin names no owner, as `resolveOwner` reads it, so callers refuse. */
function findRepoOwner(
  state: RepoRuntimeOwnerState,
  repoId: string
): Pick<Repo, 'id' | 'connectionId' | 'executionHostId'> | null {
  const matchingRepos = state.repos?.filter((entry) => entry.id === repoId) ?? []
  return matchingRepos.length === 1 ? matchingRepos[0] : null
}

/** Whether two rows (hosts) publish this repo id, so no host-less caller may pick one. */
export function isTwinRepo(state: RepoRuntimeOwnerState, repoId: string | null | undefined) {
  return (state.repos?.filter((entry) => entry.id === repoId).length ?? 0) > 1
}

/**
 * Transport to a repo row's owner; a row with no owner stamp is local. `null` when no row, or no
 * single row among duplicates, names the repo — {@link isTwinRepo} tells the two apart.
 */
export function runtimeTargetForRepoOwner(
  state: RepoRuntimeOwnerState,
  repoId: string | null | undefined
): RuntimeClientTarget | null {
  const repo = repoId ? findRepoOwner(state, repoId) : null
  return repo ? ipcOrRuntimeTargetForHostId(getRepoExecutionHostId(repo)) : null
}

export function getRuntimeEnvironmentIdForRepo(
  state: RepoRuntimeOwnerState,
  repoId: string | null | undefined
): string | null {
  if (!repoId) {
    return null
  }
  const repo = findRepoOwner(state, repoId)
  if (repo) {
    // Why: an unstamped row is local; the client stamps every server row on arrival.
    const parsed = parseExecutionHostId(getRepoExecutionHostId(repo))
    return parsed?.kind === 'runtime' ? parsed.environmentId : null
  }
  // Why: only a repo with no row yet follows focus; a twin names no server rather than a guessed one.
  return isTwinRepo(state, repoId)
    ? null
    : state.settings?.activeRuntimeEnvironmentId?.trim() || null
}
