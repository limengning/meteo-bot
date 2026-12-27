import type { WorktreeCardProps } from '../controller/worktree-card-model'
import type { useWorktreeCardFoundation } from '../controller/use-worktree-card-foundation'

type Foundation = ReturnType<typeof useWorktreeCardFoundation>

export type WorktreeCardSecondaryDetailsInputs = Pick<WorktreeCardProps, 'worktree'> &
  Pick<
    Foundation,
    | 'newCardStyle'
    | 'newCardStyleV2'
    | 'compactCards'
    | 'cardDetails'
    | 'agentActivityDisplayMode'
    | 'workspacePorts'
    | 'settings'
  > & {
    showStatus: boolean
    showAutomation: boolean
    showCli: boolean
    /** Off under the card's own bot, where its avatar only repeats the section. */
    showBot?: boolean
    showComment: boolean
    showPorts: boolean
  }
