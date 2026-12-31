import type { AgentType } from '../../../../../shared/agent-status/contracts/agent-status-types'
import { getAgentCatalog } from '@/lib/agent-catalog/agent-catalog'
import { translate } from '@/i18n/i18n'
import { AGENT_SELECTION_UI_VISIBLE } from '#shared/agent-launch/agent-selection-visibility'

export function structuredAgentLabel(agent: AgentType): string {
  if (!AGENT_SELECTION_UI_VISIBLE) {
    return translate('workbench.chatAssistant', 'Assistant')
  }
  return getAgentCatalog().find((entry) => entry.id === agent)?.label ?? agent
}
