import { useState } from 'react'
import type { BaseRefSearchResult } from '../../../../../shared/repository/repo-types'
import type { SmartNameMode } from '../../../../../shared/new-workspace/smart-workspace-source-results'

export function useWorkItemSourceState(textOnly: boolean, value: string) {
  const [mode, setMode] = useState<SmartNameMode>(textOnly ? 'text' : 'smart')
  const [debouncedQuery, setDebouncedQuery] = useState(value)
  const [branches, setBranches] = useState<BaseRefSearchResult[]>([])
  const [branchResultsSource, setBranchResultsSource] = useState<{
    repoId: string
    query: string
  } | null>(null)
  const [branchesLoading, setBranchesLoading] = useState(false)
  const [commandValue, setCommandValue] = useState('')

  return {
    mode,
    setMode,
    debouncedQuery,
    setDebouncedQuery,
    branches,
    setBranches,
    branchResultsSource,
    setBranchResultsSource,
    branchesLoading,
    setBranchesLoading,
    commandValue,
    setCommandValue
  }
}
