import { useTranslate } from '@/i18n/use-translate'
import {
  coerceWorktreeCardVisibleTitle,
  getWorktreeCardTitleDisplay
} from '../identity/worktree-card-title-display'
import { useWorkspaceDeleteModifierPressed } from '../../workspace-actions/deletion/workspace-delete-quick-action'
import { isPersonNamedWorkspace } from '../../../../../../shared/bots/work/bot-worker-title'
import type { WorktreeCardProps } from '../controller/worktree-card-model'
import type { useWorktreeCardFoundation } from '../controller/use-worktree-card-foundation'

type Foundation = ReturnType<typeof useWorktreeCardFoundation>

export function useWorktreeCardLinkedDetails({
  worktree,
  lineTask,
  newCardStyle,
  deleteState,
  branch
}: Pick<WorktreeCardProps, 'worktree' | 'lineTask'> &
  Pick<Foundation, 'newCardStyle' | 'deleteState'> & { branch: string }) {
  const t = useTranslate()
  const storedTitle = newCardStyle
    ? getWorktreeCardTitleDisplay({
        storedDisplayName: worktree.displayName,
        displayNameMode: worktree.displayNameMode,
        branchName: branch
      })
    : coerceWorktreeCardVisibleTitle(worktree.displayName)
  const visibleCardTitle =
    lineTask && !isPersonNamedWorkspace(worktree) ? lineTask.title : storedTitle
  const isDeleting = deleteState?.isDeleting ?? false
  const isQueuedForDeletion = deleteState?.phase === 'queued'
  const deleteLabel = isDeleting
    ? isQueuedForDeletion
      ? t('auto.components.sidebar.WorktreeCard.ef18787206', 'Queued for deletion')
      : t('auto.components.sidebar.WorktreeCard.691ccfd622', 'Deleting…')
    : ''
  const deleteModifierPressed = useWorkspaceDeleteModifierPressed()

  return {
    visibleCardTitle,
    isDeleting,
    isQueuedForDeletion,
    deleteLabel,
    deleteModifierPressed
  }
}
