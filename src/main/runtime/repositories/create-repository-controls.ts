import { projectGroupHookOwner } from '#shared/workspace-setup/hooks/workspace-hook-owner'
import { getWorktreeCreatePrefetchGitOptions } from '../../workspaces/execution-host/project-runtime-git-options'
import type { RuntimeCommandsDeps } from '../construction/runtime-commands-contract'
import { LazyRuntimeRepositoryHooksCommands } from './lazy-runtime-repository-hooks-commands'

export type RepositoryControls = {
  repositoryHooks: LazyRuntimeRepositoryHooksCommands
}

/** Wires a repository's orca.yaml hooks. */
export function createRepositoryControls({
  host,
  catalog,
  workspaces
}: Pick<RuntimeCommandsDeps, 'host' | 'catalog' | 'workspaces'>): RepositoryControls {
  return {
    repositoryHooks: new LazyRuntimeRepositoryHooksCommands({
      resolveRepo: (selector) => catalog.resolveRepoSelector(selector),
      resolveProjectGroupOwner: (groupId) => {
        const group = host.store?.getProjectGroups().find((entry) => entry.id === groupId)
        return group ? projectGroupHookOwner(group) : null
      },
      readCreateSourceHooks: async (repo, source) => {
        const { readCreateSourceSetupHooks } =
          await import('../../workspace-hooks/create-source-setup-hooks')
        return readCreateSourceSetupHooks({
          repo,
          source,
          runtime: workspaces().remoteFetches,
          gitOptions: getWorktreeCreatePrefetchGitOptions(host.requireStore(), repo)
        })
      }
    })
  }
}
