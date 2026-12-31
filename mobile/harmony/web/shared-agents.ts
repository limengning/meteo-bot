import {
  PhoneSharedAgents,
  phoneSharedAgents
} from '../../src/bots/shared-agents/phone-shared-agents'
import { PhoneSharedAgentStore } from '../../src/bots/shared-agents/phone-shared-agent-store'
import { accountScope, accountStoragePrefix } from './device-state'

const byAccount = new Map<string, PhoneSharedAgents>()

export function sharedAgentsFor(openedBy?: string): PhoneSharedAgents {
  if (!openedBy) {
    return phoneSharedAgents()
  }
  const scope = accountScope(openedBy)
  let agents = byAccount.get(scope)
  if (!agents) {
    agents = new PhoneSharedAgents(Date.now, new PhoneSharedAgentStore(accountStoragePrefix(scope)))
    byAccount.set(scope, agents)
  }
  return agents
}

export async function closeAccountAgents(scope: string): Promise<void> {
  const agents = byAccount.get(scope)
  await agents?.close()
  if (byAccount.get(scope) === agents) {
    byAccount.delete(scope)
  }
}
