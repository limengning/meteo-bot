// Which event sources reach a bot: each one's events arrive only through that connector, set up for that bot.
import {
  AUTOMATION_EVENT_KINDS,
  hasAutomationSchedule,
  type AutomationEventSource,
  type AutomationEventTrigger
} from './automation-event-triggers'
import { isGoogleTrigger } from './automation-google-triggers'
import type { Automation } from './automations/automation-definition'
import type { Bot } from './bot-types'
import { quotePosixDoubleQuotedUnlessPlain } from './shell/launch/shell-argument-quoting'
import {
  hostNotSignedIn,
  unknownHostSignInHint,
  withServerSignInSteps
} from './bots/hosts/host-orca-sign-in'

// An older host's bots omit the connectors it doesn't have. webhooks: whether the Orca Cloud of the
// bot's host takes webhooks; a webhook needs no account, so the cloud alone decides.
// cloudSignedOut: the bot's host isn't signed in to Orca Cloud (orcaCloudNeedsSignIn), so nothing
// reaches it through Orca Cloud.
export type BotConnectors = Pick<Bot, 'name'> &
  Partial<Pick<Bot, 'google'>> & {
    webhooks?: boolean
    cloudSignedOut?: boolean
    /** Its host is a headless Orca server by this name, whose signed-out copy names it; null on a
     *  computer with Orca's window; absent from an older host, which didn't say. */
    signInServer?: string | null
  }

type EventRule = Pick<AutomationEventTrigger, 'source' | 'event'>

const WEBHOOKS_OFF = "Orca Cloud doesn't support webhooks yet"

/** The sources whose events can start this bot's automations. */
export function botEventSources(bot: BotConnectors): AutomationEventSource[] {
  const connected: Record<AutomationEventSource, unknown> = {
    webhook: bot.webhooks === true,
    // Google events come from this host's own sign-in, once the owner turns Google on for the bot.
    gmail: bot.google === true,
    calendar: bot.google === true
  }
  return Object.keys(connected)
    .filter(isEventSource)
    .filter((source) => Boolean(connected[source]))
}

function isEventSource(key: string): key is AutomationEventSource {
  return key in AUTOMATION_EVENT_KINDS
}

/** The rules whose connector this bot doesn't have, so they never start it. */
export function unheardEventTriggers<Rule extends EventRule>(
  bot: BotConnectors,
  triggers: readonly Rule[]
): Rule[] {
  const heard = botEventSources(bot)
  return triggers.filter((trigger) => !heard.includes(trigger.source))
}

const googleOff = (bot: BotConnectors) =>
  `Google is off for ${bot.name}; its owner can turn it on with \`orca google bot ${quotePosixDoubleQuotedUnlessPlain(bot.name)} --on\``

/** The rules whose events come through Orca Cloud: webhooks. */
export function cloudEventRules<Rule extends EventRule>(triggers: readonly Rule[]): Rule[] {
  return triggers.filter(({ source }) => source === 'webhook')
}

function signedOutRefusal(bot: BotConnectors, rules: readonly EventRule[]): string {
  return withServerSignInSteps(
    [
      `${hostNotSignedIn(bot.signInServer)}, and ${cloudEventNames(rules)} reach ${bot.name} through Orca Cloud, so nothing was saved.`,
      `Run \`orca bot connectors --offer webhook\` to show your owner a Sign in line in this chat, then save it again once they say they're signed in.`,
      unknownHostSignInHint(bot.signInServer)
    ]
      .filter(Boolean)
      .join(' '),
    bot.signInServer,
    bot.name,
    'bot'
  )
}

// "webhooks", "webhooks and Gmail events".
function cloudEventNames(rules: readonly EventRule[]): string {
  const names = [
    ...(rules.some(({ source }) => source === 'webhook') ? ['webhooks'] : []),
    ...((['gmail', 'calendar'] as const).some((source) =>
      rules.some(({ source: ruleSource }) => ruleSource === source)
    )
      ? ['Google events']
      : [])
  ]
  return names.join(' and ')
}

/** `trigger-options`' line for a bot whose host isn't signed in to Orca Cloud. */
export function signedOutTriggerOptionsNote(bot: BotConnectors): string {
  return withServerSignInSteps(
    [
      `${hostNotSignedIn(bot.signInServer)}, and webhook events reach ${bot.name} through Orca Cloud: before saving one, run \`orca bot connectors --offer webhook\` so your owner sees a Sign in line in this chat, and save it once they say they're signed in.`,
      // An older host doesn't say whether it is a headless server: keep its terminal sign-in in view.
      unknownHostSignInHint(bot.signInServer)
    ]
      .filter(Boolean)
      .join(' '),
    bot.signInServer,
    bot.name,
    'bot'
  )
}

/** Why these rules can't start this bot and what can instead; null when every rule can. */
export function botEventTriggerRefusal(
  bot: BotConnectors,
  triggers: readonly EventRule[]
): string | null {
  // Asked before anything else: signed in, the rest may be fine, and the owner signs in from the chat.
  const cloud = bot.cloudSignedOut ? cloudEventRules(triggers) : []
  if (cloud.length > 0) {
    return signedOutRefusal(bot, cloud)
  }
  const unheard = unheardEventTriggers(bot, triggers)
  if (unheard.some(({ source }) => source === 'webhook')) {
    return `${WEBHOOKS_OFF}, so webhook.call would never start ${bot.name}.`
  }
  if (unheard.length === 0) {
    return null
  }
  const google = unheard.filter(({ source }) => isGoogleTrigger({ source }))
  if (google.length === unheard.length) {
    const events = [...new Set(google.map(({ source, event }) => `${source}.${event}`))]
    return `${googleOff(bot)}. Until then ${events.join(', ')} would never start it.`
  }
  return `It can start on a schedule or once at a time (\`--once --by\`); \`orca automations trigger-options --bot ${quotePosixDoubleQuotedUnlessPlain(bot.name)}\` lists them.`
}

/** Why a saved rule never fires, for a listing; null when it can. */
export function wontFireNote(bot: BotConnectors, triggers: readonly EventRule[]): string | null {
  const cloud = bot.cloudSignedOut ? cloudEventRules(triggers) : []
  if (cloud.length > 0) {
    return `won't fire until ${bot.signInServer ?? 'this computer'} signs in to Orca Cloud (${cloud.map(({ source, event }) => `${source}.${event}`).join(', ')})`
  }
  // Only a host that says its cloud stopped taking webhooks; an older one doesn't say.
  const unheard = unheardEventTriggers({ ...bot, webhooks: bot.webhooks ?? true }, triggers)
  const google = unheard.filter(({ source }) => isGoogleTrigger({ source }))
  const reasons = [
    ...(google.length > 0
      ? [
          `Google is off for ${bot.name} (${google.map(({ source, event }) => `${source}.${event}`).join(', ')})`
        ]
      : []),
    ...(unheard.some(({ source }) => source === 'webhook')
      ? [`${WEBHOOKS_OFF} (webhook.call)`]
      : [])
  ]
  return reasons.length > 0 ? `won't fire: ${reasons.join('; ')}` : null
}

/** A bot automation's event sources its bot has no connector for; null when it hears them all or
 *  the bot is not listed (deleted, or another host's). `scheduled`: its schedule still runs it. */
export function automationUnheardSources<B extends BotConnectors & Pick<Bot, 'id'>>(
  automation: Pick<Automation, 'dtstart'> & {
    bot?: { botId: string }
    on?: readonly EventRule[]
  },
  bots: readonly B[]
): { bot: B; sources: AutomationEventSource[]; scheduled: boolean } | null {
  const botId = automation.bot?.botId
  const bot = botId ? bots.find((entry) => entry.id === botId) : undefined
  if (!bot) {
    return null
  }
  // As in wontFireNote: a list that doesn't say whether the cloud takes webhooks lets them fire.
  const heard = { ...bot, webhooks: bot.webhooks ?? true }
  const sources = [
    ...new Set(unheardEventTriggers(heard, automation.on ?? []).map((t) => t.source))
  ]
  return sources.length > 0 ? { bot, sources, scheduled: hasAutomationSchedule(automation) } : null
}
