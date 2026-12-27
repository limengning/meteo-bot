// The room's pinned workflow card: the owner's instructions, collapsed to a line until opened.
import { useState } from 'react'
import { ChevronDown, ChevronRight, Pencil } from 'lucide-react'
import { Button } from '@/components/ui/button'
import { Tooltip, TooltipContent, TooltipTrigger } from '@/components/ui/tooltip'
import { useTranslate } from '@/i18n/use-translate'
import type { BotGroup } from '#shared/bots/groups/bot-group'
import { NativeChatMarkdown } from '../../native-chat/markdown/NativeChatMarkdown'

export function BotGroupWorkflowCard({
  group,
  onEdit
}: {
  group: BotGroup
  onEdit: () => void
}): React.JSX.Element {
  const t = useTranslate()
  const [open, setOpen] = useState(false)
  const title = t('bots.groups.workflow.title', 'Workflow')
  const editLabel = t('bots.groups.workflow.editLabel', 'Edit workflow')
  return (
    <div
      data-bot-group-workflow=""
      className="mx-2 mb-1 shrink-0 rounded-md border border-input text-sm"
    >
      <div className="flex h-8 items-center gap-0.5 px-1">
        <button
          type="button"
          onClick={() => setOpen(!open)}
          aria-expanded={open}
          className="flex min-w-0 flex-1 items-center gap-1 rounded px-1 py-1 text-left text-xs font-medium text-muted-foreground hover:bg-muted"
        >
          {open ? (
            <ChevronDown className="size-3.5 shrink-0" />
          ) : (
            <ChevronRight className="size-3.5 shrink-0" />
          )}
          <span className="truncate">{title}</span>
        </button>
        <Tooltip>
          <TooltipTrigger asChild>
            <Button variant="ghost-muted" size="icon-xs" aria-label={editLabel} onClick={onEdit}>
              <Pencil className="size-3.5" />
            </Button>
          </TooltipTrigger>
          <TooltipContent side="bottom" sideOffset={4}>
            {editLabel}
          </TooltipContent>
        </Tooltip>
      </div>
      {open ? (
        <div className="scrollbar-sleek max-h-48 overflow-y-auto px-3 pb-2">
          <NativeChatMarkdown content={group.workflow ?? ''} />
        </div>
      ) : null}
    </div>
  )
}
