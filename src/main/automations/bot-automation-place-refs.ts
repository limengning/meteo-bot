import type { Automation } from '../../shared/automations/automation-definition'
import type { AutomationUpdateInput } from '../../shared/automations/automation-definition'
import type { ConnectorRefResolver } from '../connector-cloud/connector-ref-resolution'

const AUTOMATION_CHANGED = 'automation_changed'

/** Whether two reads of an automation have the same rules and bot target. */
export const sameBotPlaces = (
  a: Pick<Automation, 'on' | 'bot'>,
  b: Pick<Automation, 'on' | 'bot'>
) => JSON.stringify([a.on, a.bot]) === JSON.stringify([b.on, b.bot])

export function assertBotPlacesUnchanged(
  now: Pick<Automation, 'on' | 'bot'>,
  since: Pick<Automation, 'on' | 'bot'> | undefined
): void {
  if (since && !sameBotPlaces(now, since)) {
    throw new Error(AUTOMATION_CHANGED)
  }
}

/** Place refs resolved through the connector cloud; no channels remain to look up. */
export async function withPatchPlaceRefs(
  _resolve: ConnectorRefResolver | null | undefined,
  _botId: string,
  patch: Pick<AutomationUpdateInput, 'on' | 'bot'>,
  _saved?: Pick<Automation, 'on' | 'bot'>
): Promise<Pick<AutomationUpdateInput, 'on' | 'bot'>> {
  return patch
}
