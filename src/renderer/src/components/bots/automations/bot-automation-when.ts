import { translate } from '@/i18n/i18n'
import { formatUiAutomationScheduleDescriptor } from '../../automations/details/automation-schedule-label'
import type { AutomationEventKind } from '../../../../../shared/automation-event-triggers'
import { botAutomationWhenParts } from '../../../../../shared/bots/automations/bot-automation-when'
import { placesPhrase, subjectPhrase } from './bot-automation-event-places'
import type {
  BotAutomationFacts,
  BotAutomationTrigger
} from '../../../../../shared/bots/automations/bot-automation-rows'

export function eventLabel(trigger: AutomationEventKind): string {
  switch (trigger.source) {
    case 'webhook':
      return translate('bots.automations.on.webhookCall', 'When its webhook is called')
    case 'gmail':
      return translate('bots.automations.on.gmailNewEmail', 'On a new email')
    case 'calendar':
      return translate('bots.automations.on.calendarStartingSoon', 'Before a meeting starts')
  }
}

/** "On a new email in the inbox in Gmail": an event and where, so two events read apart. */
function eventWithPlace(trigger: BotAutomationTrigger): string {
  const place = subjectPhrase(trigger) ?? placesPhrase(trigger)
  return place ? `${eventLabel(trigger)} ${place}` : eventLabel(trigger)
}

/** When an automation runs, in words: its schedule, then each event that starts it. */
export function botAutomationWhen(automation: BotAutomationFacts): string {
  return botAutomationWhenParts(automation)
    .map((part) =>
      part.kind === 'schedule'
        ? formatUiAutomationScheduleDescriptor(part.schedule)
        : eventWithPlace(part.trigger)
    )
    .join(' · ')
}
