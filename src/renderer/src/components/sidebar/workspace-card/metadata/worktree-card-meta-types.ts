import type {
  Worktree,
  AutomationWorkspaceProvenance,
  CliWorkspaceProvenance
} from '../../../../../../shared/worktree/types'
import type { WorktreeCardDetailsHoverControl } from '../details/worktree-card-details-hover-state'
import type { Repo } from '../../../../../../shared/repository/repo-types'
import type { RuntimeClientTarget } from '../../../../../../shared/remote-runtime/host-catalog/runtime-client-target'
import type { WorkspacePort } from '../../../../../../shared/workspace/ports/workspace-ports'
import type { Bot } from '../../../../../../shared/bot-types'
import type { AutoNameFailure } from '../identity/use-auto-name-failure'

export type WorktreeCardMetaBadgesProps = {
  comment: string | null
  automationProvenance?: AutomationWorkspaceProvenance | null
  cliProvenance?: CliWorkspaceProvenance | null
  /** The bot whose worker made the workspace. */
  bot?: Pick<Bot, 'id' | 'name' | 'avatar' | 'hostId'> | null
}

export type WorktreeCardMetaBadgesRootProps = WorktreeCardMetaBadgesProps &
  React.HTMLAttributes<HTMLDivElement>

export type WorktreeCardDetailsHoverProps = WorktreeCardMetaBadgesProps & {
  workspace?: Worktree
  repo?: Repo
  onManageLinks?: (event: React.MouseEvent) => void
  children: React.ReactElement
  branchName?: string
  workspaceTitle?: string
  /** The name a rename starts from, when the title shows something else. */
  renameFrom?: string
  workspaceTitleRenameDisabled?: boolean
  /** Its own section under the identity; shown in whichever card the row has. */
  autoNameFailure?: AutoNameFailure | null
  ports?: readonly WorkspacePort[]
  portTarget?: RuntimeClientTarget | null
  openDelay?: number
  closeDelay?: number
  onRenameWorkspaceTitle?: (displayName: string) => Promise<void> | void
  onWorkspaceTitleEditingChange?: (editing: boolean) => void
  onEditComment?: (event: React.MouseEvent) => void
  onOpenAutomation?: (event: React.MouseEvent) => void
  onOpenAutomationRun?: (event: React.MouseEvent) => void
  hoverControl?: WorktreeCardDetailsHoverControl
}
