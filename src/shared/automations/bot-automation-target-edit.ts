// How an edit changes a bot automation's target and schedule; the desktop and the phone editors share it.
import type {
  Automation,
  AutomationBotTarget,
  AutomationUpdateInput
} from './automation-definition'
import { EVENT_ONLY_SCHEDULE, hasAutomationSchedule } from '../automation-event-triggers'
import { sameBotAgentSetup } from '../bots/settings/bot-agent-setup'

/** Unchanged targets are left out of an edit. */
export function isSameBotTarget(
  left: AutomationBotTarget | undefined,
  right: AutomationBotTarget
): boolean {
  return (
    left !== undefined &&
    left.botId === right.botId &&
    left.runsIn === right.runsIn &&
    left.chat?.sessionId === right.chat?.sessionId &&
    left.resultsTo === right.resultsTo &&
    Boolean(left.letBotReact) === Boolean(right.letBotReact) &&
    sameBotAgentSetup(left.agentSetup, right.agentSetup)
  )
}

/**
 * The schedule fields an edit sends: none while unchanged, the never-reached one for "Only on events".
 * Saved hours stay in the saved zone; only a first schedule takes `schedule.timezone`, when given.
 */
export function botSchedulePatch(
  eventsOnly: boolean,
  current: Pick<Automation, 'dtstart' | 'rrule'> | null,
  schedule: { rrule: string; dtstart: number; timezone?: string }
): Partial<Pick<AutomationUpdateInput, 'rrule' | 'dtstart' | 'timezone'>> {
  const scheduled = current === null || hasAutomationSchedule(current)
  if (eventsOnly) {
    return scheduled ? { ...EVENT_ONLY_SCHEDULE } : {}
  }
  // A picked schedule is new even when its rule matches the never-reached one.
  if (!scheduled) {
    return schedule
  }
  return current?.rrule === schedule.rrule
    ? {}
    : { rrule: schedule.rrule, dtstart: schedule.dtstart }
}
