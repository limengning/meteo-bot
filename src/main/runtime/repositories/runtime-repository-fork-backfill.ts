import type { Repo } from '../../../shared/repository/repo-types'
import type { RuntimeStore } from '../construction/runtime-store-contract'

/** Hosted-provider metadata backfill is retired with the provider integrations: repos keep the
 *  upstream identity their remote URL already yielded, and avatars fall back to their letter icon. */
export class RuntimeRepositoryForkBackfill {
  constructor(_getStore: () => RuntimeStore | null, _notifyChanged: () => void) {}

  start(): void {}

  run(): Promise<void> {
    return Promise.resolve()
  }

  async enqueue(_repos: readonly Repo[]): Promise<boolean> {
    return false
  }

  async resolve(_repo: Repo): Promise<boolean> {
    return false
  }

  async proveOriginIsNotFork(_repo: Repo, _projectId: string): Promise<boolean> {
    return true
  }
}
