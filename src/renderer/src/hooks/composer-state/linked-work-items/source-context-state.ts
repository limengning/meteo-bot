import type { ComposerGroups } from '../composer-groups'
import { useCallback, useState } from 'react'

export function useComposerSourceContextState(
  groups: Pick<
    ComposerGroups,
    'composerTargetStore' | 'initialTargetState' | 'runtimeTargetSelection'
  >
) {
  const {
    initialName,
    initialPrompt,
    initialNote,
    newWorkspaceDraft,
    persistDraft,
    onRepoIdOverrideChange
  } = groups.composerTargetStore
  const { setInternalRepoId, setPendingInitialWorkspaceTarget } = groups.initialTargetState
  const setRepoId = useCallback(
    (value: string) => {
      setPendingInitialWorkspaceTarget(null)
      if (onRepoIdOverrideChange) {
        onRepoIdOverrideChange(value)
      } else {
        setInternalRepoId(value)
      }
    },
    [onRepoIdOverrideChange, setInternalRepoId, setPendingInitialWorkspaceTarget]
  )

  const [name, setName] = useState<string>(
    persistDraft ? (newWorkspaceDraft?.name ?? initialName) : initialName
  )

  const [agentPrompt, setAgentPrompt] = useState<string>(
    persistDraft ? (newWorkspaceDraft?.prompt ?? initialPrompt) : initialPrompt
  )

  const [note, setNote] = useState<string>(
    persistDraft ? (newWorkspaceDraft?.note ?? initialNote ?? '') : (initialNote ?? '')
  )

  const [attachmentPaths, setAttachmentPaths] = useState<string[]>(
    persistDraft ? (newWorkspaceDraft?.attachments ?? []) : []
  )

  return {
    setRepoId,
    name,
    setName,
    agentPrompt,
    setAgentPrompt,
    note,
    setNote,
    attachmentPaths,
    setAttachmentPaths
  }
}
