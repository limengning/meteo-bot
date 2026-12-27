import {
  AUTOMATION_EVENT_KINDS,
  type AutomationEventSource
} from '#shared/automation-event-triggers'

/** A source's events, as this host's Orca Cloud sends them. */
export function offeredEvents(source: AutomationEventSource): readonly string[] {
  return AUTOMATION_EVENT_KINDS[source]
}
