// `--on "<source>.<event> in=... contains=... subject=..."`: one event trigger, written by a bot or a person.
import {
  isWebhookTrigger,
  type AutomationEventTrigger
} from '../../shared/automation-event-triggers'
import { RuntimeClientError } from '../runtime/connection/types'
import {
  describeWebhookTrigger,
  formatWebhookTrigger,
  parseWebhookTrigger
} from '../webhooks/webhook-trigger-spec'
import {
  describeGoogleTrigger,
  formatGoogleTrigger,
  parseGoogleTrigger
} from '../google/google-event-trigger-spec'
import { offeredEvents } from './automation-offered-events'

export { offeredEvents }

// A word, or key="quoted value" where \", \\ and \! drop the backslash (interactive bash keeps the one in \!).
const TOKEN = /([a-z-]+)="((?:[^"\\]|\\.)*)"|(\S+)/g

function invalid(message: string): RuntimeClientError {
  return new RuntimeClientError('invalid_argument', message)
}

function tokensOf(spec: string): RegExpMatchArray[] {
  const tokens = [...spec.matchAll(TOKEN)]
  for (const token of tokens) {
    if (token.index > 0 && !/\s/.test(spec[token.index - 1])) {
      throw invalid(`--on "${spec}" needs whitespace between filters.`)
    }
    // An unfinished quoted value must not fall through to the bare-word alternative.
    if (token[3] && /^[a-z-]+="/.test(token[3])) {
      throw invalid(`--on "${spec}" needs a closing double quote for its filter value.`)
    }
  }
  return tokens
}

/** Each `key=value` after the event, in order, with how it was written. */
function entriesOf(
  spec: string,
  tokens: RegExpMatchArray[]
): [key: string, value: string, written: string][] {
  return tokens.map(([, quotedKey, quoted, word]) => {
    if (quotedKey !== undefined) {
      return [quotedKey, quoted.replace(/\\(["\\!])/g, '$1'), quotedKey]
    }
    if (!word.includes('=')) {
      throw invalid(`Unknown filter "${word}" in --on "${spec}". Filters are written key=value.`)
    }
    return [word.slice(0, word.indexOf('=')), word.slice(word.indexOf('=') + 1), word]
  })
}

/** The trigger as an --on value; parsing it gives the same trigger back. */
export function formatAutomationEventTrigger(trigger: AutomationEventTrigger): string {
  if (isWebhookTrigger(trigger)) {
    return formatWebhookTrigger(trigger)
  }
  return formatGoogleTrigger(trigger)
}

export function parseAutomationEventTrigger(spec: string): AutomationEventTrigger {
  const [head, ...rest] = tokensOf(spec)
  if (!head || head[3] === undefined) {
    throw invalid(`--on needs an event such as gmail.new_email, not "${spec}".`)
  }
  if (head[3] === 'webhook.call') {
    return parseWebhookTrigger(spec, entriesOf(spec, rest))
  }
  if (head[3] === 'gmail.new_email' || head[3] === 'calendar.starting_soon') {
    return parseGoogleTrigger(spec, head[3], entriesOf(spec, rest))
  }
  throw invalid(
    `Unknown event "${head[3]}". Run \`orca automations trigger-options\` for the events each source has.`
  )
}

/** What starts it, in words: "an email from your owner arrives, containing "deploy"". */
export function describeAutomationEventTrigger(trigger: AutomationEventTrigger): string {
  if (isWebhookTrigger(trigger)) {
    return describeWebhookTrigger(trigger)
  }
  return describeGoogleTrigger(trigger)
}
