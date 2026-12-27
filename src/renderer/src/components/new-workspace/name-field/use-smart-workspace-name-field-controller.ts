import { useCallback, useEffect, useMemo, useRef } from 'react'
import {
  getActiveWorkspaceEmojiShortcode,
  replaceCompletedWorkspaceEmojiShortcode,
  searchWorkspaceEmojiShortcodes,
  type WorkspaceEmojiReplacement
} from '@/lib/workspace/display/workspace-emoji-shortcodes'
import {
  isWorkspaceEmojiShortcodeDatasetLoaded,
  loadWorkspaceEmojiShortcodeDataset,
  useWorkspaceEmojiShortcodeDataset
} from '@/lib/workspace/display/workspace-emoji-shortcode-dataset'
import { useCompleteShortcodesOnLoad } from '@/components/workspace-emoji/emoji-replacement-input'
import type { StandardEmojiShortcodeEntry } from '../../../../../shared/text/emoji-shortcode-catalog'
import type { SmartWorkspaceNameFieldProps } from '@/lib/workspace/creation/smart-workspace-name-field-model'
import { useWorkItemSourceSearch } from '../source-search/use-work-item-source-search'
import { useSmartWorkspaceFieldFocusControls } from './use-smart-workspace-field-focus-controls'
import { useSmartWorkspaceNameFieldActions } from './use-smart-workspace-name-field-actions'
import { getSmartWorkspaceNameFieldCopy } from './smart-workspace-name-field-copy'
import { useLatestHandler } from '@/lib/use-latest-handler'
import { useTranslate } from '@/i18n/use-translate'

export function useSmartWorkspaceNameFieldController(props: SmartWorkspaceNameFieldProps) {
  const t = useTranslate()
  const resultsListRef = useRef<HTMLDivElement>(null)
  const showResultsLoadingRef = useRef<() => void>(null)
  const resultsRetryRef = useRef<HTMLButtonElement>(null)
  const search = useWorkItemSourceSearch({
    selectedRepo: props.selectedRepo,
    repos: props.repos,
    repoId: props.repoId,
    value: props.value,
    disabled: props.disabled,
    textOnly: props.textOnly,
    branchesEnabled: props.branchesEnabled,
    repoBackedSourcesDisabled: props.repoBackedSourcesDisabled,
    typedTextEnabled: true
  })
  const focus = useSmartWorkspaceFieldFocusControls({
    disabled: search.disabled,
    inputRef: props.inputRef
  })
  const { value, disabled = false } = props
  const { mode: sourceMode } = search
  // Why: the composer's value handler changes identity per keystroke; a stable wrapper lets the memoized emoji button skip re-renders.
  const handleEmojiPickerValueChange = useLatestHandler((nextValue: string) => {
    props.pendingEmojiShortcodes.edit(nextValue)
    props.onValueChange(nextValue)
  })
  const { emojiCursor, emojiCommandValue, localInputRef } = focus
  const activeEmojiShortcode = useMemo(
    () => getActiveWorkspaceEmojiShortcode(value, emojiCursor),
    [emojiCursor, value]
  )
  const emojiDatasetReady = useWorkspaceEmojiShortcodeDataset(!disabled)
  const emojiSuggestions: StandardEmojiShortcodeEntry[] = useMemo(
    () =>
      activeEmojiShortcode && emojiDatasetReady
        ? searchWorkspaceEmojiShortcodes(activeEmojiShortcode.query)
        : [],
    [activeEmojiShortcode, emojiDatasetReady]
  )
  const emojiMenuOpen = !disabled && activeEmojiShortcode !== null && emojiSuggestions.length > 0
  const resolvedEmojiCommandValue = emojiSuggestions.some(
    (suggestion) => `emoji:${suggestion.shortcode}` === emojiCommandValue
  )
    ? emojiCommandValue
    : emojiSuggestions[0]
      ? `emoji:${emojiSuggestions[0].shortcode}`
      : ''
  const selectedEmojiSuggestion =
    emojiSuggestions.find(
      (suggestion) => `emoji:${suggestion.shortcode}` === resolvedEmojiCommandValue
    ) ?? null
  useEffect(() => {
    props.onActiveSourceModeChange?.(sourceMode)
  }, [sourceMode, props.onActiveSourceModeChange])
  const handleModeChange = (mode: typeof search.mode): void => {
    search.setMode(mode)
    if (!search.disabled && mode !== 'text') {
      focus.openSourcePopover(mode)
    } else {
      focus.setOpen(false)
    }
    focus.cancelLocalInputFocusFrame()
    focus.localInputFocusFrameRef.current = requestAnimationFrame(() => {
      focus.localInputFocusFrameRef.current = null
      focus.localInputRef.current?.focus({ preventScroll: true })
    })
  }
  const handleInputValueChange = useCallback(
    (next: string): void => {
      props.onValueChange(next)
    },
    [props]
  )
  const completeCurrentValue = useCallback((): void => {}, [])
  const foundation = {
    ...props,
    ...search,
    ...focus,
    completeCurrentValue,
    allowCrossRepoProjectAdd: props.allowCrossRepoProjectAdd ?? true
  }
  const actions = useSmartWorkspaceNameFieldActions(foundation, { ...search, activeEmojiShortcode })
  const { applyEmojiReplacement } = actions
  useCompleteShortcodesOnLoad({
    applyReplacement: applyEmojiReplacement,
    datasetReady: emojiDatasetReady,
    inputRef: localInputRef,
    pendingShortcodes: props.pendingEmojiShortcodes,
    value
  })
  const completeEmojiShortcode = useCallback(
    (nextValue: string, nextCursor: number | null): WorkspaceEmojiReplacement | null => {
      if (!isWorkspaceEmojiShortcodeDatasetLoaded()) {
        void loadWorkspaceEmojiShortcodeDataset()
      }
      props.pendingEmojiShortcodes.edit(nextValue, nextCursor, localInputRef.current?.selectionEnd)
      return replaceCompletedWorkspaceEmojiShortcode(nextValue, nextCursor)
    },
    [localInputRef, props]
  )
  const copy = getSmartWorkspaceNameFieldCopy(
    {
      disabled,
      disabledPlaceholder: props.disabledPlaceholder,
      mode: sourceMode
    },
    t
  )
  return {
    ...foundation,
    resultsListRef,
    showResultsLoadingRef,
    resultsRetryRef,
    textOnly: props.textOnly ?? false,
    ...actions,
    ...copy,
    handleModeChange,
    handleInputValueChange,
    handleEmojiPickerValueChange,
    completeEmojiShortcode,
    activeEmojiShortcode,
    emojiSuggestions,
    emojiMenuOpen,
    resolvedEmojiCommandValue,
    selectedEmojiSuggestion,
    open: focus.open && !search.disabled && search.mode !== 'text'
  }
}

export type SmartWorkspaceNameFieldController = ReturnType<
  typeof useSmartWorkspaceNameFieldController
>
