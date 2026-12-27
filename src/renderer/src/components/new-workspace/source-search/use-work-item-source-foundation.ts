import { useMemo } from 'react'
import { useWorkItemSourceState } from './use-work-item-source-state'
import { useSmartWorkspaceFieldAvailability } from './use-smart-workspace-field-availability'
import type { RepoOption } from '@/lib/workspace/creation/smart-workspace-name-field-model'

export type WorkItemSourceSearchProps = {
  repos?: readonly RepoOption[]
  selectedRepo?: RepoOption | null
  repoId?: string
  value: string
  disabled?: boolean
  textOnly?: boolean
  branchesEnabled?: boolean
  repoBackedSourcesDisabled?: boolean
  typedTextEnabled?: boolean
}

export function useWorkItemSourceFoundation({
  repos = [],
  repoId,
  selectedRepo: selectedRepoOverride,
  value,
  disabled = false,
  textOnly = false,
  branchesEnabled = true,
  repoBackedSourcesDisabled = false,
  typedTextEnabled = false
}: WorkItemSourceSearchProps) {
  const selectedRepo = useMemo(
    () =>
      selectedRepoOverride !== undefined
        ? selectedRepoOverride
        : (repos.find((repo) => repo.id === repoId) ?? null),
    [selectedRepoOverride, repoId, repos]
  )
  const state = useWorkItemSourceState(textOnly, value)
  const availability = useSmartWorkspaceFieldAvailability({
    props: {
      disabled,
      textOnly,
      branchesEnabled,
      repoBackedSourcesDisabled,
      typedTextEnabled,
      value
    },
    state
  })

  return {
    value,
    disabled,
    textOnly,
    branchesEnabled,
    repoBackedSourcesDisabled,
    typedTextEnabled,
    selectedRepo,
    ...state,
    ...availability
  }
}

export type WorkItemSourceFoundation = ReturnType<typeof useWorkItemSourceFoundation>
