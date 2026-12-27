import { useAppStoreFields } from '@/store/use-app-store-keys'

import { hasWorktreeCardDetails } from '../metadata/WorktreeCardMetaBadges'
import { usePromptCacheCountdownStartedAt } from '../activity/CacheTimer'
import { useIsWorktreePickingSendTarget } from '../activity/use-worktree-agent-send-targets'
import { useWorktreeAgentExpansionState } from '../activity/worktree-card-agents-expansion-state'
import { useWorktreeAgentRows } from '../activity/useWorktreeAgentRows'
import type { WorktreeCardSecondaryDetailsInputs } from './worktree-card-secondary-details-inputs'
import { useWorktreeBot } from '@/components/bots/workspaces/use-worktree-bot'
import { selectBotsEnabled } from '@/lib/bots-enabled'
import { selectBotsListed } from '@/components/sidebar/sidebar-section-visibility'

export function useWorktreeCardSecondaryDetails({
  worktree,
  showStatus,
  showAutomation,
  showCli,
  showBot = true,
  showComment,
  showPorts,
  newCardStyle,
  newCardStyleV2,
  compactCards,
  cardDetails,
  agentActivityDisplayMode,
  workspacePorts,
  settings
}: WorktreeCardSecondaryDetailsInputs) {
  // Why: unread lives in the left status lane, so the Status toggle owns both the dot slot and unread emphasis.
  const showUnreadEmphasis = showStatus && worktree.isUnread
  const hoverComment = worktree.comment
  const metaAutomationProvenance = showAutomation ? worktree.automationProvenance : null
  const metaCliProvenance = showCli ? worktree.cliProvenance : null
  const showBotOwner = useAppStoreFields(
    ['settings', 'orcaProfileAuthStatus', 'hideBotCreatedWorkspaces'],
    ({ hideBotCreatedWorkspaces, ...state }) =>
      // Bot workspaces list under Projects when the filter is off or the Bots section is hidden.
      selectBotsEnabled(state) && (hideBotCreatedWorkspaces === false || !selectBotsListed(state))
  )
  const metaBot = useWorktreeBot(
    worktree,
    showBot && showBotOwner && settings?.botsEnabled !== false
  )
  const metaComment = showComment ? hoverComment : null
  const showInlineAgentList = cardDetails.inlineAgents
  const inlineAgentRows = useWorktreeAgentRows(
    worktree.id,
    newCardStyle || showInlineAgentList,
    worktree.hostId
  )
  const canFoldInV2 =
    newCardStyleV2 &&
    showInlineAgentList &&
    agentActivityDisplayMode === 'compact' &&
    inlineAgentRows.length > 0
  const { compactRootListExpanded } = useWorktreeAgentExpansionState(
    worktree.id,
    worktree.hostId,
    canFoldInV2
  )
  const pickingSendTarget = useIsWorktreePickingSendTarget(worktree.id, canFoldInV2)
  // Why: must match WorktreeCardAgentsGate's fold, which unfolds while picking a send target.
  const foldedInNewStyle = canFoldInV2 && !pickingSendTarget && !compactRootListExpanded
  const inlineAgentRowsVisible =
    showInlineAgentList &&
    agentActivityDisplayMode === 'compact' &&
    inlineAgentRows.length > 0 &&
    !foldedInNewStyle
  const showAggregateCacheTimer = !compactCards && !inlineAgentRowsVisible
  const hasDetails = hasWorktreeCardDetails({
    comment: metaComment,
    automationProvenance: metaAutomationProvenance,
    cliProvenance: metaCliProvenance,
    bot: metaBot
  })
  const hasPorts = showPorts && workspacePorts.length > 0
  const cacheStartedAt = usePromptCacheCountdownStartedAt(worktree.id, showAggregateCacheTimer)
  // Reuse subscribed card settings to avoid another per-card listener on every store write.
  const cacheTtlMs = showAggregateCacheTimer ? (settings?.promptCacheTtlMs ?? 0) : 0

  return {
    showUnreadEmphasis,
    hoverComment,
    metaAutomationProvenance,
    metaCliProvenance,
    metaBot,
    metaComment,
    showInlineAgentList,
    inlineAgentRows,
    hasDetails,
    hasPorts,
    cacheStartedAt,
    cacheTtlMs
  }
}
