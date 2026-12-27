import { useCallback } from 'react'
import {
  applyWorkspaceEmojiSuggestion,
  type WorkspaceEmojiReplacement,
  type getActiveWorkspaceEmojiShortcode
} from '@/lib/workspace/display/workspace-emoji-shortcodes'
import type { StandardEmojiShortcodeEntry } from '../../../../../shared/text/emoji-shortcode-catalog'
import type { RowEntry } from '@/lib/workspace/creation/smart-workspace-name-field-model'
import {
  scheduleReplacementFocus,
  writeReplacementToFocusedInput
} from '@/components/workspace-emoji/emoji-replacement-input'
import type { useSmartWorkspaceFieldFocusControls } from './use-smart-workspace-field-focus-controls'

type Focus = ReturnType<typeof useSmartWorkspaceFieldFocusControls>

type ActionsFoundation = {
  value: string
  completeCurrentValue: () => void
  onBranchSelect: (refName: string, localBranchName: string) => void
  onValueChange: (value: string) => void
  setOpen: (open: boolean) => void
  setEmojiCursor: (cursor: number | null) => void
} & Focus

export function useSmartWorkspaceNameFieldActions(
  foundation: ActionsFoundation,
  presentation: {
    activeEmojiShortcode: ReturnType<typeof getActiveWorkspaceEmojiShortcode>
  }
) {
  const {
    completeCurrentValue,
    onBranchSelect,
    onValueChange,
    setOpen,
    setEmojiCursor,
    cancelLocalInputFocusFrame,
    localInputFocusFrameRef,
    localInputRef,
    value
  } = foundation
  const { activeEmojiShortcode } = presentation

  const handleSelect = useCallback(
    (row: RowEntry) => {
      // Why: held rows remain selectable while the live query leads debounce.
      if (row.kind === 'use-name' || row.kind === 'create-branch') {
        onValueChange(row.name)
      } else if (row.kind === 'branch') {
        onBranchSelect(row.refName, row.localBranchName)
      } else {
        completeCurrentValue()
      }
      setOpen(false)
    },
    [completeCurrentValue, onBranchSelect, onValueChange, setOpen]
  )
  const applyEmojiReplacement = useCallback(
    (replacement: WorkspaceEmojiReplacement, refocus = true): void => {
      writeReplacementToFocusedInput(localInputRef.current, replacement)
      onValueChange(replacement.value)
      setEmojiCursor(null)
      cancelLocalInputFocusFrame()
      if (refocus) {
        scheduleReplacementFocus(localInputFocusFrameRef, localInputRef, replacement)
      }
    },
    [
      cancelLocalInputFocusFrame,
      localInputFocusFrameRef,
      localInputRef,
      onValueChange,
      setEmojiCursor
    ]
  )
  const handleEmojiSelect = useCallback(
    (suggestion: StandardEmojiShortcodeEntry): void => {
      if (!activeEmojiShortcode) {
        return
      }
      applyEmojiReplacement(applyWorkspaceEmojiSuggestion(value, activeEmojiShortcode, suggestion))
    },
    [activeEmojiShortcode, applyEmojiReplacement, value]
  )

  return {
    handleSelect,
    applyEmojiReplacement,
    handleEmojiSelect
  }
}
