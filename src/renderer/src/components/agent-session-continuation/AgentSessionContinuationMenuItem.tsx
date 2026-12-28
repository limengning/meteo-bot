import { MessageSquarePlus } from 'lucide-react'
import { DropdownMenuItem } from '@/components/ui/dropdown-menu'
import { useTranslate } from '@/i18n/use-translate'
import { AGENT_SELECTION_UI_VISIBLE } from '../../../../shared/agent-launch/agent-selection-visibility'

type AgentSessionContinuationMenuItemProps = {
  disabled?: boolean
  onSelect: () => void
}

export function AgentSessionContinuationMenuItem({
  onSelect,
  disabled = false
}: AgentSessionContinuationMenuItemProps): React.JSX.Element | null {
  const t = useTranslate()
  if (!AGENT_SELECTION_UI_VISIBLE) {
    return null
  }
  return (
    <DropdownMenuItem disabled={disabled} onSelect={onSelect}>
      <MessageSquarePlus />
      {t('components.agentSessionContinuation.handOffToAnotherAgent', 'Hand Off to Agent')}
    </DropdownMenuItem>
  )
}
