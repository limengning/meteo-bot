// Where an automation run that woke a bot's chat had its event: the thread, issue or pull request,
// read from the run the prompt records. No kept event source has a place, so there is none.
import type { BotWakingPlace } from '../../../../../bots/access/bot-request-asker'
import type { AutomationRunMessage } from '../../../../../../shared/automations/automation-run-message'

/** The thread, issue or pull request a running automation run's event happened on. */
export function automationPlace(
  _runtime: unknown,
  _sessionId: string,
  _recorded: AutomationRunMessage | undefined,
  _answers: { source: string; externalId: string } | null
): BotWakingPlace | null {
  return null
}
