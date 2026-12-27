import { useCallback, useEffect, useMemo } from 'react'
import { useAppStoreEntry } from '@/store/use-app-store-keys'
import { useUiLanguageRevision } from '@/i18n/use-ui-language-revision'
import { getBranchSearchRequest } from '../../../../../shared/new-workspace/smart-workspace-source-results'
import { getRepoExecutionHostId } from '../../../../../shared/execution-host/execution-host'
import { RESULT_LIMIT } from '@/lib/workspace/creation/smart-workspace-name-field-model'
import { searchRuntimeRepoBaseRefDetails } from '@/runtime/source-control/references/runtime-repo-client'
import { useSourceSearchRecovery } from './use-source-search-recovery'
import { useWorkItemSourceFoundation } from './use-work-item-source-foundation'
import { useWorkItemSourcePresentation } from './use-work-item-source-presentation'
import type { WorkItemSourceSearchProps } from './use-work-item-source-foundation'

export function useWorkItemSourceSearch(props: WorkItemSourceSearchProps) {
  // Why: translate()-based options must refresh on language changes without remounting.
  useUiLanguageRevision()
  const foundation = useWorkItemSourceFoundation(props)
  const repoWorktrees = useAppStoreEntry('worktreesByRepo', foundation.selectedRepo?.id ?? null)
  const detectedRepoWorktrees = useAppStoreEntry(
    'detectedWorktreesByRepo',
    foundation.selectedRepo?.id ?? null
  )
  const excludedBranchNames = useMemo(() => {
    const names = new Set<string>()
    for (const worktree of repoWorktrees ?? []) {
      const branch = worktree.branch.replace(/^refs\/heads\//, '')
      if (branch) {
        names.add(branch)
      }
    }
    for (const worktree of detectedRepoWorktrees?.worktrees ?? []) {
      const branch = worktree.branch.replace(/^refs\/heads\//, '')
      if (branch) {
        names.add(branch)
      }
    }
    return names
  }, [repoWorktrees, detectedRepoWorktrees])
  const {
    disabled,
    selectedRepo,
    setBranches,
    setBranchResultsSource,
    setBranchesLoading,
    branchesEnabled,
    repoBackedSourcesDisabled,
    textOnly,
    mode,
    debouncedQuery
  } = foundation
  const branchSearchRequest = useMemo(
    () =>
      getBranchSearchRequest({
        disabled,
        branchesEnabled: branchesEnabled && !repoBackedSourcesDisabled,
        textOnly,
        mode,
        selectedRepoId: selectedRepo?.id ?? null,
        query: debouncedQuery,
        limit: RESULT_LIMIT,
        excludedCount: excludedBranchNames.size
      }),
    [
      branchesEnabled,
      debouncedQuery,
      disabled,
      excludedBranchNames.size,
      mode,
      repoBackedSourcesDisabled,
      selectedRepo?.id,
      textOnly
    ]
  )
  const selectedRepoHostId = selectedRepo ? getRepoExecutionHostId(selectedRepo) : null
  const branchScope = useMemo(
    () =>
      branchSearchRequest && selectedRepoHostId
        ? { branchSearchRequest, selectedRepoHostId }
        : null,
    [branchSearchRequest, selectedRepoHostId]
  )
  const branchesRecovery = useSourceSearchRecovery(branchScope)
  const { setFailed: setBranchesFailed, takeRetry: takeBranchRetry } = branchesRecovery
  useEffect(() => {
    if (!branchSearchRequest || !selectedRepoHostId) {
      setBranches([])
      setBranchResultsSource(null)
      setBranchesLoading(false)
      return
    }
    let stale = false
    const { repoId, query, limit } = branchSearchRequest
    setBranchesFailed(false)
    setBranchesLoading(true)
    void searchRuntimeRepoBaseRefDetails(selectedRepoHostId, repoId, query, limit, {
      wakeWslDistro: takeBranchRetry()
    })
      .then((results) => {
        if (!stale) {
          setBranches(results)
          setBranchResultsSource({ repoId, query })
        }
      })
      .catch(() => {
        if (!stale) {
          setBranchesFailed(true)
          setBranches([])
          setBranchResultsSource(null)
        }
      })
      .finally(() => {
        if (!stale) {
          setBranchesLoading(false)
        }
      })
    return () => {
      stale = true
    }
  }, [
    branchSearchRequest,
    takeBranchRetry,
    selectedRepoHostId,
    setBranchesFailed,
    setBranches,
    setBranchResultsSource,
    setBranchesLoading
  ])
  const presentation = useWorkItemSourcePresentation(foundation, { excludedBranchNames })
  const failedSources =
    disabled || foundation.value.trim() !== debouncedQuery.trim()
      ? []
      : [
          {
            mode: 'branches' as const,
            failed: branchesRecovery.failed,
            retry: branchesRecovery.retry
          }
        ].filter(({ failed }) => failed)
  const resolveRow = useCallback(() => null, [])
  return {
    ...foundation,
    ...presentation,
    failedSources,
    resolveRow
  }
}

export type WorkItemSourceSearch = ReturnType<typeof useWorkItemSourceSearch>
