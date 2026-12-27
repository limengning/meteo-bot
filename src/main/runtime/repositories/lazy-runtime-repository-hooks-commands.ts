import type { Repo } from '../../../shared/repository/repo-types'
import type { OrcaHooks } from '../../../shared/workspace-setup/orca-yaml-hook-types'
import type { WorkspaceHookOwner } from '../../../shared/workspace-setup/hooks/workspace-hook-owner'
import type { SetupHooksCreateSource } from '../../../shared/worktree/setup-hooks-create-source'
import type { RuntimeRepoSelector } from '../workspaces/catalog/runtime-repo-selector'
import type { RuntimeRepositoryHooksCommands } from './runtime-repository-hooks-commands'

export type RuntimeRepositoryHooksSurface = Pick<
  RuntimeRepositoryHooksCommands,
  'getRepoHooks' | 'checkRepoHooks' | 'inspectRepoSetupScriptImports'
>

type LazyRepositoryHooksCommandsDeps<TRepo extends WorkspaceHookOwner> = {
  resolveRepo: (selector: RuntimeRepoSelector) => Promise<TRepo>
  resolveProjectGroupOwner?: (groupId: string) => WorkspaceHookOwner | null
  readCreateSourceHooks: (
    repo: TRepo,
    source: SetupHooksCreateSource
  ) => Promise<{ hooks: OrcaHooks | null } | undefined>
}

export class LazyRuntimeRepositoryHooksCommands<
  TRepo extends WorkspaceHookOwner = Repo
> implements RuntimeRepositoryHooksSurface {
  private instancePromise: Promise<RuntimeRepositoryHooksCommands<TRepo>> | null = null

  constructor(private readonly deps: LazyRepositoryHooksCommandsDeps<TRepo>) {}

  private load(): Promise<RuntimeRepositoryHooksCommands<TRepo>> {
    return (this.instancePromise ??= import('./runtime-repository-hooks-commands')
      .then(({ RuntimeRepositoryHooksCommands: Ctor }) => new Ctor<TRepo>(this.deps))
      .catch((error: unknown) => {
        this.instancePromise = null
        throw error
      }))
  }

  getRepoHooks: RuntimeRepositoryHooksSurface['getRepoHooks'] = async (...args) =>
    (await this.load()).getRepoHooks(...args)

  checkRepoHooks: RuntimeRepositoryHooksSurface['checkRepoHooks'] = async (...args) =>
    (await this.load()).checkRepoHooks(...args)

  inspectRepoSetupScriptImports: RuntimeRepositoryHooksSurface['inspectRepoSetupScriptImports'] =
    async (...args) => (await this.load()).inspectRepoSetupScriptImports(...args)
}
