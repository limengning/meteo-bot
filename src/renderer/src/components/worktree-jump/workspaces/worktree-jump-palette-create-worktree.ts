import { useAppStore } from '@/store/index'
import {
  CREATE_WORKTREE_ITEM_ID,
  isWorktreePaletteCreateActivationAllowed
} from '@/lib/workspace/search/worktrees/worktree-palette-create-action'
import type { WorktreeJumpPaletteCreateWorktreeInput } from './worktree-jump-palette-create-worktree-input'

export function createWorktreeJumpPaletteWorktreeHandler({
  openSession,
  dismissForSelection,
  createWorktreeName,
  liveQueryRef,
  openModal,
  pendingShortcodes,
  prefetchCreateWorkspaceBaseForComposer,
  recordFeatureInteraction,
  explicitSelectionRef,
  taskSourceUrl
}: WorktreeJumpPaletteCreateWorktreeInput): () => void {
  return () => {
    const trimmed = createWorktreeName.trim()
    const isCurrent = (): boolean => {
      const { activeModal, modalData } = useAppStore.getState()
      return (
        activeModal === 'worktree-palette' &&
        modalData === openSession &&
        liveQueryRef.current.trim() === trimmed
      )
    }
    if (!isCurrent()) {
      return
    }
    if (
      !isWorktreePaletteCreateActivationAllowed({
        hasTaskUrlIntent: taskSourceUrl !== null,
        selectionMovedByUser:
          explicitSelectionRef.current?.query === liveQueryRef.current &&
          explicitSelectionRef.current.itemId === CREATE_WORKTREE_ITEM_ID
      })
    ) {
      return
    }
    const openComposer = (data: Record<string, unknown>): void => {
      prefetchCreateWorkspaceBaseForComposer(
        typeof data.initialRepoId === 'string' ? data.initialRepoId : undefined
      )
      dismissForSelection()
      recordFeatureInteraction('cmd-j-create-workspace')
      queueMicrotask(() => {
        if (useAppStore.getState().activeModal === 'none') {
          openModal('new-workspace-composer', { ...data, telemetrySource: 'command_palette' })
        }
      })
    }
    openComposer(
      trimmed
        ? { prefilledName: trimmed, prefilledNameShortcodes: pendingShortcodes.carryTo(trimmed) }
        : {}
    )
  }
}
