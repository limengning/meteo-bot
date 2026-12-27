import type { PendingWorkspaceEmojiShortcodes } from '@/lib/workspace/display/pending-workspace-emoji-shortcodes'
import type { WorktreeJumpPaletteStoreState } from '../state/use-worktree-jump-palette-store-state'
import type { WorktreeJumpPaletteLocalState } from '../state/use-worktree-jump-palette-local-state'
import type { WorktreeJumpPaletteQuickActions } from './use-worktree-jump-palette-quick-actions'

export type WorktreeJumpPaletteCreateWorktreeInput = Pick<
  WorktreeJumpPaletteStoreState,
  'openModal' | 'recordFeatureInteraction'
> &
  Pick<
    WorktreeJumpPaletteLocalState,
    'openSession' | 'createWorktreeName' | 'liveQueryRef' | 'explicitSelectionRef' | 'taskSourceUrl'
  > &
  Pick<WorktreeJumpPaletteQuickActions, 'prefetchCreateWorkspaceBaseForComposer'> & {
    dismissForSelection: () => void
    pendingShortcodes: PendingWorkspaceEmojiShortcodes
  }
