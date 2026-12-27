import { useCallback, useEffect, useRef, useState } from 'react'
import type React from 'react'
import { useOpeningFocusRing } from '@/lib/keyboard/use-opening-focus-ring'
import type { SmartNameMode } from '../../../../../shared/new-workspace/smart-workspace-source-results'

export function useSmartWorkspaceFieldFocusControls({
  disabled,
  inputRef
}: {
  disabled: boolean
  inputRef?: React.RefObject<HTMLInputElement | null>
}) {
  const [open, setOpen] = useState(false)
  // The composer dialog opens focused on the name input, unless a disconnected project leaves it
  // disabled (focus() on a disabled input does nothing).
  const nameInputFocusRing = useOpeningFocusRing(!disabled)
  const [emojiCommandValue, setEmojiCommandValue] = useState('')
  const [emojiCursor, setEmojiCursor] = useState<number | null>(null)
  const fieldRef = useRef<HTMLDivElement | null>(null)
  const localInputRef = useRef<HTMLInputElement | null>(null)
  const tabsListRef = useRef<HTMLDivElement | null>(null)
  const localInputFocusFrameRef = useRef<number | null>(null)
  const deferSourcePopoverUntilInteractionRef = useRef(true)
  useEffect(() => {
    if (disabled) {
      setOpen(false)
    }
  }, [disabled])
  const cancelLocalInputFocusFrame = useCallback((): void => {
    if (localInputFocusFrameRef.current === null) {
      return
    }
    cancelAnimationFrame(localInputFocusFrameRef.current)
    localInputFocusFrameRef.current = null
  }, [localInputFocusFrameRef])
  const openSourcePopover = useCallback(
    (nextMode: SmartNameMode): void => {
      if (!disabled && nextMode !== 'text') {
        deferSourcePopoverUntilInteractionRef.current = false
        setOpen(true)
      }
    },
    [disabled]
  )
  const handleSourcePopoverOpenChange = useCallback(
    (next: boolean): void => {
      if (disabled) {
        setOpen(false)
        return
      }
      if (next && deferSourcePopoverUntilInteractionRef.current) {
        return
      }
      setOpen(next)
    },
    [deferSourcePopoverUntilInteractionRef, disabled, setOpen]
  )
  // Stable so the memoized emoji picker button skips re-rendering on every keystroke.
  const handleEmojiPickerOpenChange = useCallback((pickerOpen: boolean): void => {
    if (pickerOpen) {
      // Why: the source results list and `:` suggestions would otherwise sit under the picker.
      setOpen(false)
      setEmojiCursor(null)
    }
  }, [])
  const setInputNode = useCallback(
    (node: HTMLInputElement | null) => {
      if (node === null) {
        cancelLocalInputFocusFrame()
      }
      localInputRef.current = node
      if (inputRef) {
        inputRef.current = node
      }
    },
    [cancelLocalInputFocusFrame, inputRef, localInputRef]
  )

  return {
    open,
    setOpen,
    nameInputFocusRing,
    emojiCommandValue,
    setEmojiCommandValue,
    emojiCursor,
    setEmojiCursor,
    fieldRef,
    localInputRef,
    tabsListRef,
    localInputFocusFrameRef,
    cancelLocalInputFocusFrame,
    openSourcePopover,
    handleSourcePopoverOpenChange,
    handleEmojiPickerOpenChange,
    setInputNode
  }
}
