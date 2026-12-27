import React from 'react'
import { Input } from '@/components/ui/input'
import { WorkspaceEmojiPickerButton } from '@/components/workspace-emoji/WorkspaceEmojiPickerButton'
import { handleSmartWorkspaceNameKeyDown } from './smart-workspace-name-keyboard'
import { isComposerFieldToFieldFocus } from './smart-workspace-source-popover-focus'
import { cn } from '@/lib/class-names'
import type { SmartWorkspaceNameFieldController } from './use-smart-workspace-name-field-controller'

export function renderSmartWorkspaceNameInput(
  controller: SmartWorkspaceNameFieldController
): React.JSX.Element {
  const {
    nameInputFocusRing,
    cancelLocalInputFocusFrame,
    localInputRef,
    inputId,
    ActiveInputIcon,
    showSearchSpinner,
    mode,
    setInputNode,
    value,
    disabled,
    openSourcePopover,
    setEmojiCursor,
    applyEmojiReplacement,
    completeEmojiShortcode,
    handleInputValueChange,
    placeholder
  } = controller
  // Emoji only make sense where the user types a name, not a search query.
  const showEmojiPickerButton = mode === 'smart' || mode === 'text'

  return (
    <>
      <ActiveInputIcon
        className={cn(
          'pointer-events-none absolute left-2.5 top-1/2 size-3.5 -translate-y-1/2 text-muted-foreground',
          showSearchSpinner && mode !== 'text' && 'animate-spin'
        )}
      />
      <Input
        id={inputId}
        ref={setInputNode}
        data-workspace-name-input="true"
        value={value}
        focusFeedback={nameInputFocusRing.focusFeedback}
        onPointerDown={() => {
          nameInputFocusRing.onPointerDown()
          openSourcePopover(mode)
        }}
        onClick={(event) => setEmojiCursor(event.currentTarget.selectionStart)}
        onChange={(event) => {
          const nextValue = event.target.value
          const nextCursor = event.target.selectionStart
          const completedEmoji = completeEmojiShortcode(nextValue, nextCursor)
          if (completedEmoji) {
            applyEmojiReplacement(completedEmoji)
            return
          }
          // A pending emoji caret frame would otherwise yank the caret back mid-typing.
          cancelLocalInputFocusFrame()
          handleInputValueChange(nextValue)
          setEmojiCursor(nextCursor)
          openSourcePopover(mode)
        }}
        onFocus={(event) => {
          nameInputFocusRing.onFocus()
          // Open results only for field-to-field moves; keep dialog autofocus suppressed.
          setEmojiCursor(event.currentTarget.selectionStart)
          if (isComposerFieldToFieldFocus(event)) {
            openSourcePopover(mode)
          }
        }}
        onBlur={nameInputFocusRing.onBlur}
        onKeyDown={(event) => handleSmartWorkspaceNameKeyDown(event, controller)}
        placeholder={placeholder}
        disabled={disabled}
        adornment={showEmojiPickerButton ? 'trailing' : 'none'}
        className="h-9 bg-background pl-8 text-sm"
      />
      {showEmojiPickerButton ? (
        <WorkspaceEmojiPickerButton
          className="absolute top-1/2 right-1.5 -translate-y-1/2"
          disabled={disabled}
          skipTabStop
          inputRef={localInputRef}
          onOpenChange={controller.handleEmojiPickerOpenChange}
          onValueChange={controller.handleEmojiPickerValueChange}
        />
      ) : null}
    </>
  )
}
