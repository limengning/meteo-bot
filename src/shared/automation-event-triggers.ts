import type { Automation } from './automations/automation-definition'
import type { AutomationRun } from './automations/history/automation-run'
import { hookIdOfRule, type WebhookFilters } from './connector-webhook-contract'
import type { ConnectorSource } from './connectors/external-conversation-link'
import { assertAutomationOnce } from './automation-once'
import {
  assertGoogleTrigger,
  isGoogleTrigger,
  type AutomationGoogleTrigger,
  type GoogleEventSource
} from './automation-google-triggers'

/**
 * What each source can start a bot automation on. Anyone in a place the bot and its owner are in may
 * fire one, unless its `from` names people; Who can ask gates only asking the bot.
 */
export const AUTOMATION_EVENT_KINDS = {
  // The automation's own URL; whoever holds its key or signature can call it.
  webhook: ['call'],
  // Checked on the host that holds the Google sign-in; never sent to Orca Cloud.
  gmail: ['new_email'],
  calendar: ['starting_soon']
} as const

export type AutomationEventSource = keyof typeof AUTOMATION_EVENT_KINDS
/** The sources AICloud Cloud delivers: a connector app's events. */
export type ConnectorEventSource = Exclude<AutomationEventSource, 'webhook' | GoogleEventSource>
/** One source's event, as `AUTOMATION_EVENT_KINDS` lists it. */
export type AutomationEventKind = {
  [Source in AutomationEventSource]: {
    source: Source
    event: (typeof AUTOMATION_EVENT_KINDS)[Source][number]
  }
}[AutomationEventSource]

/** A source and event read as text (a shared bot's suggestion), when they name a real event. */
export function automationEventKind(source: string, event: string): AutomationEventKind | null {
  if (!Object.hasOwn(AUTOMATION_EVENT_KINDS, source)) {
    return null
  }
  const kinds: Record<string, readonly string[]> = AUTOMATION_EVENT_KINDS
  if (!kinds[source].includes(event)) {
    return null
  }
  // oxlint-disable-next-line typescript/consistent-type-assertions -- SAFETY: source is a key of AUTOMATION_EVENT_KINDS and event is in its list, checked just above.
  return { source, event } as AutomationEventKind
}

/** One rule that starts the automation; the filters narrow where it listens. */
export type AutomationEventTrigger = AutomationWebhookTrigger | AutomationGoogleTrigger

/**
 * The automation's webhook, id webhookRuleId(hookId); at most one per automation. A new one is sent
 * with id '' and rev 0, and the host fills both in when Orca Cloud makes the hook.
 */
export type AutomationWebhookTrigger = WebhookFilters & {
  id: string
  source: 'webhook'
  event: 'call'
  /** Raised on each filter edit; the id, and so the URL, stays. */
  rev: number
}

export function isWebhookTrigger(
  trigger: AutomationEventTrigger
): trigger is AutomationWebhookTrigger {
  return trigger.source === 'webhook'
}

/** The automation's webhook rule, if it has one. */
export function automationWebhookTrigger(
  automation: Pick<Automation, 'on'>
): AutomationWebhookTrigger | undefined {
  return automation.on?.find(isWebhookTrigger)
}

/** The hook that starts the automation, if one does. */
export function automationHookId(automation: {
  on?: readonly { id: string; source: string }[]
}): string | null {
  const rule = automation.on?.find((trigger) => trigger.source === 'webhook')
  return rule ? hookIdOfRule(rule.id) : null
}

/** What Orca alone knows about a webhook call, shown outside the quote. */
export type AutomationRunWebhookCall = {
  hookId: string
  callId: string
  /** The call's body, relative to the bot's folder; null when it couldn't be written. */
  file: string | null
  sample?: true
  /** The hook's first call that isn't a sample. */
  firstCall?: true
}

/** The event a run was started by. Its text is someone else's words, so it is only ever quoted. */
export type AutomationRunEvent = {
  triggerId: string
  source: AutomationEventSource
  event: AutomationEventTrigger['event']
  /** The source's own id for the event; one run per key. */
  key: string
  /** The thread, PR or issue; later events on it fold into its unfinished run. */
  subject?: string
  occurredAt: number
  /** Display strings: who did it and where ("Dana Lee", "#infra"). */
  actor?: string
  /** The service's id for who did it, and whether that was the bot's owner, as the cloud stamped them;
   *  a bot request from the run is for that person. Absent on a webhook's call and older runs. */
  actorId?: string
  fromOwner?: true
  place?: string
  url?: string
  text?: string
  webhook?: AutomationRunWebhookCall
  /** A Gmail or Calendar event: the account it came on and Orca's ref for the mail or event. */
  google?: { account: string; ref: string }
  /** The cloud conversation the event came in; a run that answers in the thread links to it. */
  conversation?: { source: ConnectorSource; externalId: string }
  /** The chat that already owns that thread, and whom it acts for (null: not recorded, so the owner
   *  only), as the cloud found it; a run may go into it instead of taking the thread. */
  threadOwner?: {
    conversation: { source: ConnectorSource; externalId: string }
    actsFor: string | null
  }
}

// Said where --results-to thread is refused because the host's Orca Cloud can't bind the thread.
export const THREAD_REPLIES_UNSUPPORTED =
  "AICloud doesn't support this yet: results can't go to the event's thread. Send them to the Chat or a channel instead."

export const MAX_AUTOMATION_EVENT_TRIGGERS = 20
// A run remembers this many folded events; a resend older than that is past any source's retries.
const MAX_RUN_EVENT_KEYS = 50
export const MAX_AUTOMATION_EVENT_TEXT_LENGTH = 4096

/** An automation that starts only on events keeps a schedule no Orca reaches, so an older Orca never runs it. */
export const EVENT_ONLY_SCHEDULE = {
  rrule: 'FREQ=DAILY;BYHOUR=0;BYMINUTE=0',
  dtstart: Date.UTC(9999, 0, 1)
} as const

export function hasAutomationSchedule(automation: Pick<Automation, 'dtstart'>): boolean {
  return automation.dtstart < EVENT_ONLY_SCHEDULE.dtstart
}

/** Nothing but its webhook starts it, so the automation can't outlive the webhook. */
export function webhookIsOnlyStart(
  automation: Pick<Automation, 'on' | 'dtstart' | 'once'>
): boolean {
  return (
    !hasAutomationSchedule(automation) &&
    automation.once?.by === undefined &&
    (automation.on ?? []).every((trigger) => isWebhookTrigger(trigger))
  )
}

/** Whether the source event already reached this run, as its latest event or a folded one. */
export function runHasEvent(run: Pick<AutomationRun, 'event' | 'eventKeys'>, key: string): boolean {
  return run.event?.key === key || (run.eventKeys?.includes(key) ?? false)
}

/**
 * The run after folding `event` into it. It keeps the latest event by when it happened, so a late
 * resend of an older one never replaces it, and remembers every other event's key.
 */
export function withFoldedEvent<Run extends Pick<AutomationRun, 'event' | 'eventKeys'>>(
  run: Run,
  event: AutomationRunEvent
): Run {
  const [latest, older] =
    run.event && run.event.occurredAt > event.occurredAt ? [run.event, event] : [event, run.event]
  return {
    ...run,
    event: latest,
    eventKeys: [...(run.eventKeys ?? []), ...(older ? [older.key] : [])].slice(-MAX_RUN_EVENT_KEYS)
  }
}

// What works instead: a wait made in a thread's chat answers there with no flags.
const CALLER_THREAD_WAIT =
  'For a reminder or wait made while replying in a thread, leave out --runs-in and --results-to (and --agent, --model and --effort): it answers in that thread.'

// A thread is only an event's: a schedule, a webhook call or the bot's Chat has none to answer in.
function assertThreadResults(automation: Automation): void {
  const triggers = automation.on ?? []
  const refuse = (why: string) => new Error(automation.once ? `${why} ${CALLER_THREAD_WAIT}` : why)
  if (hasAutomationSchedule(automation) || triggers.length === 0) {
    throw refuse(
      "--results-to thread answers in each event's thread, so only events can start the automation."
    )
  }
  if (triggers.some(isWebhookTrigger)) {
    throw refuse('A webhook call has no thread; send its results somewhere else.')
  }
  if (triggers.some((trigger) => isGoogleTrigger(trigger))) {
    throw refuse('A Gmail or Calendar event has no thread; send its results somewhere else.')
  }
  if (automation.bot?.runsIn !== 'new') {
    throw refuse(
      "A run that answers in the event's thread needs its own conversation (--runs-in new)."
    )
  }
}

export function assertAutomationEventTriggers(automation: Automation): void {
  if (automation.bot?.resultsTo === 'thread') {
    assertThreadResults(automation)
  }
  const triggers = automation.on ?? []
  if (automation.once) {
    assertOnceStarts(automation)
  } else if (!hasAutomationSchedule(automation) && triggers.length === 0) {
    throw new Error('An automation needs a schedule or an event to start it.')
  }
  if (triggers.length === 0) {
    return
  }
  if (!automation.bot) {
    throw new Error('Only bot automations can start on events.')
  }
  if (triggers.length > MAX_AUTOMATION_EVENT_TRIGGERS) {
    throw new Error(`An automation can have at most ${MAX_AUTOMATION_EVENT_TRIGGERS} events.`)
  }
  const ids = new Set<string>()
  for (const trigger of triggers) {
    const kinds: readonly string[] | undefined = AUTOMATION_EVENT_KINDS[trigger.source]
    if (!kinds?.includes(trigger.event)) {
      throw new Error(`Unknown event: ${trigger.source}.${trigger.event}`)
    }
    if (!trigger.id || ids.has(trigger.id)) {
      throw new Error('Each event trigger needs its own id.')
    }
    ids.add(trigger.id)
    if (isWebhookTrigger(trigger)) {
      assertWebhookTrigger(trigger, triggers)
      continue
    }
    if (isGoogleTrigger(trigger)) {
      assertGoogleTrigger(trigger)
    }
  }
}

// Its filters and size are checked in main, beside the one matcher (automation-webhook-rule.ts).
function assertWebhookTrigger(
  trigger: AutomationWebhookTrigger,
  triggers: readonly AutomationEventTrigger[]
): void {
  if (triggers.filter(isWebhookTrigger).length > 1) {
    throw new Error('An automation can have only one webhook.')
  }
  if (hookIdOfRule(trigger.id) === null || !Number.isInteger(trigger.rev) || trigger.rev < 1) {
    throw new Error('This webhook has not been made yet.')
  }
}

// Its deadline is its only time; a schedule would start it again after the deadline.
function assertOnceStarts(automation: Automation): void {
  if (!automation.bot) {
    throw new Error('Only bot automations can run once.')
  }
  if (hasAutomationSchedule(automation)) {
    throw new Error('A run-once automation starts on an event or at its --by time, not a schedule.')
  }
  if (!automation.on?.length && automation.once?.by === undefined) {
    throw new Error('A run-once automation needs an event (--on) or a time (--by).')
  }
  assertAutomationOnce(automation)
}

export function isConnectorSource(source: AutomationEventSource): source is ConnectorEventSource {
  return source !== 'webhook' && !isGoogleTrigger({ source })
}
