import type { ComposerGroups } from '../composer-groups'
import { useCallback } from 'react'

export function useMultipleCreateReset(
  groups: Pick<ComposerGroups, 'sourceContextState' | 'asyncComposerState'>
) {
  const { setAgentPrompt, setAttachmentPaths, setName, setNote } = groups.sourceContextState
  const { lastAutoNameRef, nameInputRef, setCreateError } = groups.asyncComposerState
  const resetForNextCreate = useCallback(() => {
    setName('')
    lastAutoNameRef.current = ''
    setAgentPrompt('')
    setNote('')
    setAttachmentPaths([])
    setCreateError(null)
    requestAnimationFrame(() => nameInputRef.current?.focus())
  }, [
    lastAutoNameRef,
    nameInputRef,
    setAgentPrompt,
    setAttachmentPaths,
    setCreateError,
    setName,
    setNote
  ])

  return {
    resetForNextCreate
  }
}
