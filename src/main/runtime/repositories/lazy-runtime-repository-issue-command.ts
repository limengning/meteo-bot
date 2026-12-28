import type { RuntimeRepositoryIssueCommand } from './runtime-repository-issue-command'

export type RuntimeRepositoryIssueCommandSurface = Pick<
  RuntimeRepositoryIssueCommand,
  'read' | 'write'
>

type LazyRepositoryIssueCommandDeps = ConstructorParameters<typeof RuntimeRepositoryIssueCommand>[0]

export class LazyRuntimeRepositoryIssueCommand implements RuntimeRepositoryIssueCommandSurface {
  private instancePromise: Promise<RuntimeRepositoryIssueCommand> | null = null

  constructor(private readonly deps: LazyRepositoryIssueCommandDeps) {}

  private load(): Promise<RuntimeRepositoryIssueCommand> {
    return (this.instancePromise ??= import('./runtime-repository-issue-command')
      .then(({ RuntimeRepositoryIssueCommand: Ctor }) => new Ctor(this.deps))
      .catch((error: unknown) => {
        this.instancePromise = null
        throw error
      }))
  }

  read: RuntimeRepositoryIssueCommandSurface['read'] = async (...args) =>
    (await this.load()).read(...args)

  write: RuntimeRepositoryIssueCommandSurface['write'] = async (...args) =>
    (await this.load()).write(...args)
}
