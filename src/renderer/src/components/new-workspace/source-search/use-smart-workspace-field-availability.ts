import { getSmartWorkspaceNameModes } from './smart-workspace-localized-options'
import { SEARCH_DEBOUNCE_MS } from '@/lib/workspace/creation/smart-workspace-name-field-model'
import { useEffect } from 'react'
import { useTranslate } from '../../../i18n/use-translate'
import type { SmartNameMode } from '../../../../../shared/new-workspace/smart-workspace-source-results'

export function useSmartWorkspaceFieldAvailability({
  props,
  state
}: {
  props: {
    disabled: boolean
    textOnly: boolean
    branchesEnabled: boolean
    repoBackedSourcesDisabled: boolean
    typedTextEnabled?: boolean
    value: string
  }
  state: {
    mode: SmartNameMode
    setMode: (mode: SmartNameMode) => void
    setDebouncedQuery: (value: string) => void
  }
}) {
  const t = useTranslate()
  const {
    disabled,
    textOnly,
    branchesEnabled,
    repoBackedSourcesDisabled,
    typedTextEnabled,
    value
  } = props
  const { mode: storedMode, setMode, setDebouncedQuery } = state
  const availableModes = getSmartWorkspaceNameModes(t).filter((item) => {
    if (textOnly) {
      return item.id === 'text'
    }
    if (item.id === 'branches') {
      return branchesEnabled && !repoBackedSourcesDisabled
    }
    return item.id !== 'text' || typedTextEnabled === true
  })
  const mode = availableModes.some((item) => item.id === storedMode)
    ? storedMode
    : (availableModes[0]?.id ?? 'text')
  useEffect(() => {
    if (storedMode !== mode) {
      setMode(mode)
    }
  }, [storedMode, setMode, mode])
  useEffect(() => {
    if (disabled || textOnly) {
      return
    }
    const timer = window.setTimeout(() => setDebouncedQuery(value), SEARCH_DEBOUNCE_MS)
    return () => window.clearTimeout(timer)
  }, [disabled, textOnly, setDebouncedQuery, value])

  return {
    mode,
    availableModes
  }
}
