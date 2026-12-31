import { ConnectorBotPurposes } from './connector-bot-purposes'
import { onTeamSharingSwitched, teamSharingOn } from '../bots/team-share/team-sharing-switch'
import type { ConnectorBotGoogle } from './connector-bot-google'
import {
  CONNECTOR_REPLIES_STOP_COVERED_FEATURE,
  leaveThreadCloudFeature
} from '../../shared/connector-cloud-features'
import { installConnectorStopCoverage } from '../native-chat/agent-session-journal/connector-replies/journal-connector-stop-coverage'
import { getAppEnvironment } from '../../shared/app-lifecycle/app-environment'
import { runtimeConversationHost } from '../external-conversations/external-conversation-runtime-host'
import { takesSharePhones } from './connector-share-phones'
import { getOrcaCloudAuthConfig } from '../orca-profiles/cloud-auth/profile-cloud-auth-config'
import type { OrcaRuntimeService } from '../runtime/orca-runtime'
import type { RuntimeStore } from '../runtime/construction/runtime-store-contract'
import { ConnectorCloud } from './connector-cloud'
import { resolveConnectorOrigin } from './connector-origin'
import type { ConnectorRuntimeKind } from './connector-machine'
import { connectorBots, displayText, type ConnectorPlacesStore } from './connector-places'
import { connectorAccount, desktopConnectorCredentials } from './connector-token-mint'
import * as shares from '../bots/sharing/bot-team-share-deliveries'
import { connectorTriggers, runTriggerDelivery } from './connector-triggers'
import { hostNeedsConnector } from './connector-connection-need'
import type { WebhookHostService } from '../webhooks/webhook-host-service'
import { turnAutomations } from './connector-turn-automations'
import { eventRun, takingAutomation } from '../automations/automation-trigger-runs'
import {
  handleBotItemAnswerDelivery,
  runtimeBotItemAnswerDeps
} from '../bots/items/bot-item-answer-admission'
import { cancelConnectorConnectsForAccountChange } from './connector-connect'
import { getStructuredAgentSessionHost } from '../native-chat/agent-session-wire/host/structured-agent-session-registry'
import { handleThreadMute, type ThreadMuteDeps } from './connector-thread-mute'
import { threadMuteSaves, threadMuteSaving } from './connector-thread-mute-saves'
import { readThreadMute } from '../external-conversations/external-conversation-link-writes'
import type { ExternalConversationLinkStore } from '../external-conversations/external-conversation-links'

export type ConnectorCloudStore = ConnectorPlacesStore &
  ExternalConversationLinkStore &
  Pick<
    RuntimeStore,
    | 'getSettings'
    | 'onSettingsChanged'
    | 'flushPendingOrThrowAsync'
    | 'listAutomations'
    | 'listAutomationRuns'
  >

export type ConnectorCloudHost = {
  runtime: OrcaRuntimeService
  store: ConnectorCloudStore
  /** This host's own data folder: its Orca account and install id, never another computer's. */
  userDataPath: string
  kind: ConnectorRuntimeKind
  isFenced: () => boolean
  webhooks: Pick<
    WebhookHostService,
    'receive' | 'notice' | 'helloAnswered' | 'pausing' | 'onConfirmed'
  >
  google: ConnectorBotGoogle
  /** Called right after a PUT /hello succeeds on the cloud. */
  onHelloAnswered?: () => void
}

/** The connector acts as this host's own signed-in Orca account; null without Orca Cloud auth config. */
export function createConnectorCloud({
  runtime,
  store,
  userDataPath,
  kind,
  isFenced,
  webhooks,
  google,
  onHelloAnswered
}: ConnectorCloudHost): ConnectorCloud | null {
  const auth = getOrcaCloudAuthConfig()
  if (!auth.configured) {
    return null
  }
  const environment = getAppEnvironment()
  const purposes = new ConnectorBotPurposes({ bots: () => store.getBots?.() ?? [] })
  // A share or a bot's edit is a bot write; a SOUL.md edit alone is read on the next one.
  runtime.onBotsWritten(() => void purposes.refresh())
  installConnectorStopCoverage(
    () =>
      runtime.getConnectorCloud()?.cloudFeatures()?.has(CONNECTOR_REPLIES_STOP_COVERED_FEATURE) ===
      true
  )
  const muteDeps = threadMuteDeps(runtime, store)
  const botInventory = () => {
    const bots = store.getBots?.() ?? []
    const enabled = runtime.bots.enabled()
    const features = runtime.getConnectorCloud()?.cloudFeatures() ?? null
    return connectorBots(
      { getBots: () => bots },
      enabled,
      [],
      features,
      (botId) => purposes.of(botId),
      (botId) => google.works(botId)
    )
  }
  return new ConnectorCloud({
    userDataPath,
    origin: resolveConnectorOrigin(process.env, environment.isPackaged()),
    computersOrigin: new URL(auth.config.apiBaseUrl).origin,
    isFenced,
    account: () => connectorAccount(userDataPath),
    ...desktopConnectorCredentials(auth.config, userDataPath),
    onStatusChanged: () => runtime.notifyConnectorStatusChanged(),
    onAccountSwitched: () => cancelConnectorConnectsForAccountChange(),
    replyJournal: () => getStructuredAgentSessionHost()?.deps.store.connectorReplies() ?? null,
    botItemNumbers: () => runtime.botItems.numbers.known(),
    machine: {
      runtime: kind,
      orcaVersion: environment.getVersion(),
      hostName: () => runtime.readMachineName(),
      ownerName: () => displayText(runtime.getConnectorCloud()?.orcaAccountName() ?? ''),
      seam: () => runtime.getExternalConversationSeam(),
      resetConversations: () => runtime.getExternalConversationSeam()?.resetAccount(),
      conversationHost: () => runtimeConversationHost(runtime),
      bots: botInventory,
      beforeFirstHello: async () => {
        await Promise.all([runtime.machineNameReady(), purposes.refresh(), google.refresh()])
      },
      triggers: () =>
        connectorTriggers(store.listAutomations(), (hookId) => webhooks.pausing(hookId)),
      runTrigger: (delivery) =>
        runTriggerDelivery(
          {
            automations: store.listAutomations(),
            bots: store.getBots?.() ?? [],
            webhook: (call, event) => webhooks.receive(call, event),
            run: (id, event) => runtime.runAutomationForEvent(id, event)
          },
          delivery
        ),
      turnAutomations: (entries) =>
        turnAutomations(store.listAutomations(), store.getBots?.() ?? [], entries, {
          takes: (id, event) =>
            takingAutomation(store, id, event) !== null && !eventRun(store, id, event),
          run: (id, event, inTurn) => runtime.runAutomationForEvent(id, event, inTurn)
        }),
      // Connectors off: no seam, so no bot thread to mute.
      threadMute: (delivery, record, carriedBefore) =>
        runtime.getExternalConversationSeam()
          ? handleThreadMute(muteDeps, delivery, record, carriedBefore)
          : null,
      webhookNotice: async (delivery) => webhooks.notice(delivery),
      shareResolved: (delivery) => shares.resolveBotShareInvite(runtime.bots, delivery),
      shareAccept: (delivery) =>
        shares.acceptBotShare(
          {
            bots: runtime.bots,
            mintOffer: async (ask) => {
              if (!runtime.botShareDevices) {
                throw new Error('share_offer_unavailable')
              }
              return await runtime.botShareDevices.mintBotShareOffer(ask)
            },
            revokeDevices: async (botId, accountId) =>
              (await runtime.botShareDevices?.revokeBotShareDevices(botId, accountId)) ?? false,
            putOffer: (...offer) => shares.putBotShareOffer(runtime.getConnectorCloud(), ...offer),
            markAccepted: (answer) => shares.answerBotShare(runtime.bots, answer, Date.now())
          },
          delivery
        ),
      takesSharePhones: () => takesSharePhones(runtime, kind),
      shareDeclined: (delivery) =>
        shares.answerBotShare(runtime.bots, { ...delivery, answer: 'declined' }, Date.now()),
      shareSend: {
        hostKey: () =>
          teamSharingOn() ? (runtime.botShareDevices?.getE2EEPublicKey() ?? null) : null,
        deliver: async (delivery) =>
          runtime.botShareDevices
            ? await runtime.botShareDevices.deliverBotShareHeldMessage(delivery)
            : { outcome: 'refused', reason: 'unknown_device' }
      },
      itemAnswer: (delivery) =>
        handleBotItemAnswerDelivery(runtimeBotItemAnswerDeps(runtime), delivery),
      helloAnswered: (answer, webhookEndsTo) => {
        webhooks.helloAnswered(answer, webhookEndsTo)
        if (teamSharingOn()) {
          void shares.markReachedBotShares(
            runtime.bots,
            runtime.botShareDevices?.reachedAccounts() ?? new Map(),
            Date.now()
          )
        }
        onHelloAnswered?.()
      },
      wantsConnection: () =>
        hostNeedsConnector(
          store.getBots?.() ?? [],
          connectorTriggers(store.listAutomations(), (hookId) => webhooks.pausing(hookId))
        ),
      onHelloInputsChanged: (listener) => {
        // One hello per write, once Google's read has what it changed.
        runtime.onBotsWritten(() => void google.botsWritten(listener))
        runtime.onBotShareHostKeyReady(listener)
        // Shares, purposes, cards, the host key and whether to hold the connection all follow
        // sharing on or off: the purposes and cards are read again (or dropped) first.
        onTeamSharingSwitched(
          () => void Promise.all([purposes.refresh(), google.refresh()]).finally(listener)
        )
        runtime.onClientEvent(
          (event) => {
            if (event.type === 'reposChanged' || event.type === 'automationsChanged') {
              listener()
            }
          },
          { consumesTerminalSideEffects: false }
        )
        store.onSettingsChanged?.(() => listener())
        purposes.onChange(listener)
        google.onChange(listener)
        webhooks.onConfirmed(listener)
      }
    }
  })
}

/** A bot thread's mute as its link keeps it. */
function threadMuteDeps(runtime: OrcaRuntimeService, store: ConnectorCloudStore): ThreadMuteDeps {
  return {
    waiting: new Map(),
    read: (key) => readThreadMute(store, key),
    write: threadMuteSaves(store),
    saving: threadMuteSaving,
    // Not known yet (no client runs): keep muting; only a cloud known to lack it lets replies on.
    mentionsKnown: (source = 'slack') =>
      runtime.getConnectorCloud()?.cloudFeatures()?.has(leaveThreadCloudFeature(source)) ?? true,
    queued: (key, work) =>
      runtime.getExternalConversationSeam()?.queued(key, work) ??
      Promise.resolve(work?.()).then(() => undefined)
  }
}
