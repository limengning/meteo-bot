// `orca automations trigger-options`: each source's events and the filters an --on rule takes.
import type { AutomationEventSource } from '../../shared/automation-event-triggers'
import { RuntimeClientError } from '../runtime/connection/types'
import { WEBHOOK_TRIGGER_OPTIONS } from '../webhooks/webhook-trigger-spec'
import { GOOGLE_TRIGGER_OPTIONS } from '../google/google-event-trigger-spec'
import { GOOGLE_EVENT_SOURCES } from '../../shared/automation-google-triggers'

// Offered only for a bot whose host's Orca Cloud takes webhooks.
const ALL_SOURCES: readonly AutomationEventSource[] = [...GOOGLE_EVENT_SOURCES, 'webhook']

function isKnownSource(raw: string): raw is AutomationEventSource {
  return ALL_SOURCES.some((source) => source === raw)
}

export function offeredEventSources(
  only?: AutomationEventSource,
  bot?: { webhooks?: boolean }
): readonly AutomationEventSource[] {
  const offered = ALL_SOURCES.filter((source) => source !== 'webhook' || bot?.webhooks === true)
  return only ? offered.filter((source) => source === only) : offered
}

/** Each source's events and filters, for `orca automations trigger-options`. */
export function formatAutomationTriggerOptions(
  only?: AutomationEventSource,
  bot?: { webhooks?: boolean; name?: string }
): string {
  const sources = offeredEventSources(only, bot).map((source) => {
    if (source === 'webhook') {
      return WEBHOOK_TRIGGER_OPTIONS
    }
    return GOOGLE_TRIGGER_OPTIONS[source]
  })
  return [
    ...sources,
    "Besides these, only a time starts one: `--trigger` for a schedule, or `--once --by <ISO time>` alone for a one-time reminder (\"in 10 minutes\"; take the time from `date` with the UTC offset in effect at the target time, as daylight saving may differ from today's). Without `--by`, an `--once` wait wakes on the event or once after 7 days if nothing came (tell whoever asked). When you create or edit an automation, tell whoever asked where it runs (a new conversation, this chat, or Home Chat) and where its results go. For an event that isn't listed, tell your owner instead of polling for it on a schedule. This list grows as connectors and AICloud update: run this again before saying an event can't start one.",
    "A run gets your prompt, then the event: its source, kind and time; then, quoted, who did it, where, a link and the text. `orca skills get orca-cli --reference automations` has each source's fields."
  ].join('\n\n')
}

export function parseAutomationEventSource(
  raw: string | undefined
): AutomationEventSource | undefined {
  if (raw === undefined) {
    return undefined
  }
  if (!isKnownSource(raw)) {
    throw new RuntimeClientError(
      'invalid_argument',
      `--source must be one of ${ALL_SOURCES.join(', ')}`
    )
  }
  return raw
}
