// Bot automations' webhook rules as a hello lists them, and a trigger delivery as the event a run quotes.
import type {
  ConnectorDelivery,
  ConnectorTrigger
} from '../../shared/connectors/connector-cloud-contract'
import type { Automation } from '../../shared/automations/automation-definition'
import type { Bot } from '../../shared/bot-types'
import { isWebhookTrigger, type AutomationRunEvent } from '../../shared/automation-event-triggers'
import { hookIdOfRule, webhookActorId } from '../../shared/connector-webhook-contract'

type TriggerDelivery = Extract<ConnectorDelivery, { kind: 'trigger' }>

/**
 * Enabled bot automations' webhook rules; a paused one lists none, so nothing is queued for it.
 * Google rules are checked on this host and never sent. Its webhook
 * rule stays only until the cloud confirms the hook's own pause, so the pause, not the hello, stops it.
 */
export function connectorTriggers(
  automations: readonly Pick<
    Automation,
    'id' | 'enabled' | 'bot' | 'on' | 'missedRunGraceMinutes'
  >[],
  pausing: (hookId: string) => boolean = () => false
): ConnectorTrigger[] {
  return automations.flatMap(({ id, enabled, bot, on, missedRunGraceMinutes }) =>
    bot
      ? (on ?? [])
          .filter(isWebhookTrigger)
          .filter((trigger) => enabled || pausing(hookIdOfRule(trigger.id) ?? ''))
          .map((trigger) => ({
            ...trigger,
            automationId: id,
            botId: bot.botId,
            graceMinutes: missedRunGraceMinutes
          }))
      : []
  )
}

/**
 * Source and kind come from this Orca's own rule, never from the delivery. Null once the rule is gone,
 * the automation runs as another bot, or the caller isn't the rule's own hook: the cloud checked the
 * caller held the hook's key, so only its own hook may act.
 */
export function triggerRunEvent(
  automations: readonly Pick<Automation, 'id' | 'bot' | 'on'>[],
  bots: readonly Pick<Bot, 'id'>[],
  delivery: Pick<TriggerDelivery, 'automationId' | 'triggerId' | 'botId' | 'event'> &
    Partial<Pick<TriggerDelivery, 'conversation' | 'inThread' | 'owner'>>
): AutomationRunEvent | null {
  // A hook's call carries no run event of its own beyond its key and subject.
  const { actorId, webhook: _webhook, ...event } = delivery.event
  const automation = automations.find((entry) => entry.id === delivery.automationId)
  const bot = bots.find((entry) => entry.id === delivery.botId)
  const trigger =
    bot && automation?.bot?.botId === bot.id
      ? automation.on?.find((rule) => rule.id === delivery.triggerId)
      : undefined
  if (!trigger || !bot || !isWebhookTrigger(trigger)) {
    return null
  }
  const hookId = hookIdOfRule(trigger.id)
  if (hookId === null || _webhook === undefined || actorId !== webhookActorId(hookId)) {
    return null
  }
  return {
    ...event,
    triggerId: trigger.id,
    source: trigger.source,
    event: trigger.event
  }
}

/** A trigger delivery's run: a hook's call through its ledger, any other event straight to its
 *  automation. False when no rule here takes it. */
export async function runTriggerDelivery(
  deps: {
    automations: readonly Pick<Automation, 'id' | 'bot' | 'on'>[]
    bots: readonly Pick<Bot, 'id'>[]
    webhook: (delivery: TriggerDelivery, event: AutomationRunEvent) => boolean | Promise<boolean>
    run: (automationId: string, event: AutomationRunEvent) => Promise<unknown>
  },
  delivery: TriggerDelivery
): Promise<boolean> {
  const event = triggerRunEvent(deps.automations, deps.bots, delivery)
  if (!event) {
    return false
  }
  // Its ledger, not the run, confirms a call.
  if (event.source === 'webhook') {
    return deps.webhook(delivery, event)
  }
  return Boolean(await deps.run(delivery.automationId, event))
}
