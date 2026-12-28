import type { PreloadApi } from '../../../../preload/api-types'
import { callRuntimeResult } from '../runtime/client/web-runtime-calls'
import { repoHooksCheckWakeParams } from '../../../../shared/workspace-setup/hooks/repo-hooks-check-wake'
import { toRuntimeRepoIdSelector } from '../../../../shared/repository/repo-selector'

export function createHooksApi(): NonNullable<Partial<PreloadApi>['hooks']> {
  return {
    check: async ({ repoId, background, createSource }) =>
      callRuntimeResult('repo.hooksCheck', {
        repo: toRuntimeRepoIdSelector(repoId),
        ...repoHooksCheckWakeParams(background),
        ...(createSource ? { createSource } : {})
      }),
    inspectSetupScriptImports: async ({ repoId }) =>
      callRuntimeResult('repo.setupScriptImports', { repo: toRuntimeRepoIdSelector(repoId) }),
    readIssueCommand: async ({ repoId, wakeWslDistro }) =>
      callRuntimeResult('repo.issueCommandRead', {
        repo: toRuntimeRepoIdSelector(repoId),
        ...(wakeWslDistro ? { wakeWslDistro } : {})
      }),
    writeIssueCommand: async ({ repoId, content, wakeWslDistro }) => {
      await callRuntimeResult('repo.issueCommandWrite', {
        repo: toRuntimeRepoIdSelector(repoId),
        content,
        ...(wakeWslDistro ? { wakeWslDistro } : {})
      })
    }
  }
}
