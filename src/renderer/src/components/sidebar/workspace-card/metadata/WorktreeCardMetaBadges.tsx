import React from 'react'
import { CalendarClock, SquareTerminal, StickyNote } from 'lucide-react'
import { cn } from '@/lib/class-names'
import { MetaIconBadge } from './WorktreeCardMetadataControls'
import type {
  WorktreeCardMetaBadgesProps,
  WorktreeCardMetaBadgesRootProps
} from './worktree-card-meta-types'
import { useTranslate } from '@/i18n/use-translate'
import { BotAvatar } from '@/components/bots/avatars/BotAvatar'

export function hasComment(comment: string | null): boolean {
  return (comment ?? '').trim().length > 0
}

export function hasWorktreeCardDetails({
  comment,
  automationProvenance,
  cliProvenance,
  bot
}: WorktreeCardMetaBadgesProps): boolean {
  return Boolean(hasComment(comment) || automationProvenance || cliProvenance || bot)
}

export const WorktreeCardMetaBadges = React.forwardRef<
  HTMLDivElement,
  WorktreeCardMetaBadgesRootProps
>(function WorktreeCardMetaBadges(
  { comment, automationProvenance, cliProvenance, bot, className, ...props },
  ref
): React.JSX.Element | null {
  const t = useTranslate()
  if (!hasWorktreeCardDetails({ comment, automationProvenance, cliProvenance, bot })) {
    return null
  }

  return (
    // Radix asChild needs trigger props/ref forwarded to the DOM node for attachment-only hover.
    <div
      ref={ref}
      {...props}
      className={cn('ml-auto flex shrink-0 items-center gap-1 pr-1.5', className)}
      aria-label={t('auto.components.sidebar.WorktreeCardMeta.3e65e11cc6', 'Workspace metadata')}
    >
      {hasComment(comment) && (
        <MetaIconBadge
          label={t('auto.components.sidebar.WorktreeCardMeta.fe075cb851', 'Workspace notes')}
        >
          <StickyNote className="text-muted-foreground" />
        </MetaIconBadge>
      )}
      {automationProvenance && (
        <MetaIconBadge
          label={t(
            'auto.components.sidebar.WorktreeCardMeta.automationCreated',
            'Created by automation'
          )}
        >
          <CalendarClock className="text-muted-foreground" />
        </MetaIconBadge>
      )}
      {bot && (
        <MetaIconBadge label={t('bots.workspaces.madeBy', 'Made by {{name}}', { name: bot.name })}>
          <BotAvatar bot={bot} className="size-3.5 rounded-sm border-0 text-[9px]" />
        </MetaIconBadge>
      )}
      {/* A bot's worker makes its workspaces through the CLI, so the bot is the origin worth showing. */}
      {cliProvenance && !bot && (
        <MetaIconBadge
          label={t('auto.components.sidebar.WorktreeCardMeta.cliCreated', 'Created by AICloud CLI')}
        >
          <SquareTerminal className="text-muted-foreground" />
        </MetaIconBadge>
      )}
    </div>
  )
})
