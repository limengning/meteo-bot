// The connector and what moves with it, on any host: the desktop app, Electron `orca serve` and orcad.
import { createConnectorCloud } from './connector-cloud-install'
import { ConnectorBotGoogle } from './connector-bot-google'
import { getGoogleConnect, onGoogleAccountWritten } from '../google/google-connect-slot'
import type { ConnectorRuntimeKind } from './connector-machine'
import { connectorAccount, connectorAccountCloudCall } from './connector-token-mint'
import { botAccessHost } from '../bots/access/bot-access-host'
import {
  botAccessSeenFile,
  createBotAccessRequestWatch
} from '../bots/access/bot-access-request-watch'
import {
  notifyBotCouldNotFinish,
  runtimeBotOwnerNotice
} from '../bots/automations/bot-could-not-finish'
import { WebhookHostService } from '../webhooks/webhook-host-service'
import { installComposioUpkeep } from '../runtime/rpc/methods/bots/composio/composio-upkeep'
import { getOrcaCloudAuthConfig } from '../orca-profiles/cloud-auth/profile-cloud-auth-config'
import type { OrcaRuntimeService } from '../runtime/orca-runtime'
import type { Store } from '../persistence/loading-store/store'
import { runtimeConversationHost } from '../external-conversations/external-conversation-runtime-host'
import { imessageConnectorOn } from '../imessage/imessage-switch'
import { installLocalThreadMute } from '../local-connectors/admission'
import { installTelegramHost } from '../telegram/telegram-host-install'
import { installLarkHost } from '../lark/lark-host-install'
import { localLinkThreadMute } from './connector-thread-mute-saves'
import { splitBotsByOlderBuildSupport } from '../../shared/bots/sharing/bot-older-build-support'
import { createPhoneAccountAccess } from '../phone-account-access/phone-account-access-install'
import { ORCA_CLOUD_TEAM_POLICY_FLAGS } from '../../shared/orca-profiles/orca-cloud-team-policy'
import { onTeamFeatureBlockChanged } from '../orca-profiles/cloud-auth/active-team-capabilities'
import { onOrcaCloudSessionInvalidated } from '../orca-profiles/cloud-session/profile-cloud-session-invalidation'

export type ConnectorHostOptions = {
  runtime: OrcaRuntimeService
  store: Store
  /** This host's own data folder, so the connector mints as its own account and install id. */
  userDataPath: string
  /** From the caller: a server never says it is a desktop. */
  kind: ConnectorRuntimeKind
  /** Quitting or relaunching: nothing new starts. */
  isFenced: () => boolean
}

export type ConnectorHost = {
  /** Phones signed in to this account may open this computer, once the network is ready. */
  startPhoneAccess: () => void
  /** Stops the host work's timers, for a host that stops without exiting. */
  stop: () => void
}

/**
 * Sets the runtime's connector before any account hook can fire. Install even while signed out:
 * the connector is null only without Orca Cloud auth config, so a later sign-in needs no reinstall.
 */
export function installConnectorHost({
  runtime,
  store,
  userDataPath,
  kind,
  isFenced
}: ConnectorHostOptions): ConnectorHost {
  const account = () => connectorAccount(userDataPath)
  // The connector's own account sends a share's invite email too, so every host kind emails it.
  const authConfig = getOrcaCloudAuthConfig()
  runtime.botCloudAuth = authConfig.configured
    ? connectorAccountCloudCall(authConfig.config, userDataPath)
    : null
  const google = new ConnectorBotGoogle({
    bots: () => store.getBots(),
    accounts: () => getGoogleConnect()?.accounts() ?? null
  })
  const warnDropped = (error: unknown) =>
    console.warn('[webhooks] could not drop a deleted hook from its automation', error)
  const botFolder = (botId: string): string | null => {
    const bot = store.getBots().find((entry) => entry.id === botId)
    const folder = store.getFolderWorkspaces().find((entry) => entry.id === bot?.folderWorkspaceId)
    // Bot homes live under this host's ~/.orca/bots; a remote path is never written as a local one.
    return folder && !folder.connectionId ? folder.folderPath : null
  }
  const webhooks = new WebhookHostService({
    userDataPath,
    account,
    cloud: () => runtime.getConnectorCloud(),
    automations: {
      list: () => store.listAutomations(),
      runs: (automationId) => store.listAutomationRuns(automationId),
      setTriggers: (id, on) => {
        runtime.updateAutomation(id, { on }).catch(warnDropped)
      },
      remove: (id) => {
        runtime.deleteAutomation(id).catch(warnDropped)
      }
    },
    botFolder,
    botFolders: () =>
      store.getBots().flatMap((bot) => {
        const folder = botFolder(bot.id)
        return folder ? [folder] : []
      }),
    botExists: (botId) => store.getBots().some((entry) => entry.id === botId),
    newerAgentBotIds: () =>
      new Set(splitBotsByOlderBuildSupport(store.getBots()).newer.map((bot) => bot.id)),
    bot: (botId) => store.getBots().find((entry) => entry.id === botId),
    notifyOwner: (bot, automation, notice) =>
      notifyBotCouldNotFinish(runtimeBotOwnerNotice(runtime), bot, automation, notice),
    runForEvent: (automationId, event, gate) =>
      runtime.runAutomationForEvent(automationId, event, gate)
  })
  runtime.setConnectorCloud(
    createConnectorCloud({
      runtime,
      store,
      userDataPath,
      kind,
      isFenced,
      webhooks,
      google
    })
  )
  const stops: (() => void)[] = []
  // Only a host with Orca Cloud makes webhooks, as it alone hosts the connector.
  const connector = runtime.getConnectorCloud()
  const phoneAccess = createPhoneAccountAccess(runtime, kind, authConfig, userDataPath, account)
  runtime.phoneAccess = phoneAccess
  stops.push(() => phoneAccess?.stop())
  if (connector) {
    runtime.setWebhooks(webhooks)
    const composio = installComposioUpkeep(runtime, webhooks)
    stops.push(
      () => webhooks.stop(),
      () => composio.stop(),
      // A sign-in or sign-out writes an account; Google on, its accounts or a share is a bot write.
      onGoogleAccountWritten(() => void google.refresh()),
      // A revoked sign-in runs no account hook, so clients would keep showing this host signed in.
      onOrcaCloudSessionInvalidated(() => runtime.notifyConnectorStatusChanged()),
      onTeamFeatureBlockChanged(ORCA_CLOUD_TEAM_POLICY_FLAGS.bots, () => {
        connector.helloInputsChanged()
        runtime.notifyBotsChanged({ kinds: ['settings', 'bot'] })
      })
    )
    runtime.onClientEvent(
      (event) => {
        if (event.type === 'automationsChanged' || event.type === 'reposChanged') {
          webhooks.changed()
        }
        // A deleted bot, hook or automation leaves Composio triggers to remove.
        if (event.type === 'automationsChanged') {
          composio.soon()
        }
      },
      { consumesTerminalSideEffects: false }
    )
    runtime.onBotsWritten(() => webhooks.botsWritten())
    void webhooks.start()
  }
  // Turning bots on or off: clients hear it, so a window that this host told its bots were off
  // asks for their drawings again.
  stops.push(
    store.onSettingsChanged((updates) => {
      if (updates.botsEnabled !== undefined) {
        runtime.notifyBotsChanged({ kinds: ['settings'] })
      }
    })
  )
  // The host's store of Request access asks for its bots: their list, and the phones' push of new ones.
  const accessWatch = createBotAccessRequestWatch({
    ...botAccessHost(runtime),
    botsEnabled: () => runtime.bots.enabled(),
    notify: runtimeBotOwnerNotice(runtime).notify,
    changed: () => runtime.notifyBotAccessRequestsChanged(),
    seen: botAccessSeenFile(userDataPath),
    now: () => Date.now()
  })
  runtime.botAccessWatch = accessWatch
  stops.push(accessWatch.start())
  if (imessageConnectorOn()) {
    let stopped = false
    void import('../imessage/imessage-host')
      .then(({ installIMessageHost }) => {
        if (!stopped && !isFenced() && imessageConnectorOn()) {
          runtime.imessageHost = installIMessageHost({
            runtime,
            store,
            userDataPath,
            isFenced,
            kind
          })
        }
      })
      .catch(() => {})
    stops.push(() => {
      stopped = true
      runtime.imessageHost?.stop()
      runtime.imessageHost = null
    })
  }
  for (const source of ['telegram', 'lark'] as const) {
    installLocalThreadMute(source, localLinkThreadMute(store, source))
  }
  stops.push(() => {
    installLocalThreadMute('telegram', null)
    installLocalThreadMute('lark', null)
  })
  const telegramInstall = installTelegramHost({
    deps: {
      userDataPath,
      getBots: () => store.getBots(),
      seam: () => runtime.getExternalConversationSeam(),
      host: () => runtimeConversationHost(runtime),
      updateBot: (id, updater) => runtime.bots.update(id, updater),
      onStateChanged: () => runtime.notifyBotsChanged({ kinds: ['settings'] })
    },
    onInstance: (service) => {
      runtime.telegramHost = service
    }
  })
  runtime.telegramHostLifecycle = telegramInstall
  stops.push(() => {
    runtime.telegramHostLifecycle = null
    telegramInstall.stop()
  })
  const larkInstall = installLarkHost({
    deps: {
      userDataPath,
      getBots: () => store.getBots(),
      seam: () => runtime.getExternalConversationSeam(),
      host: () => runtimeConversationHost(runtime),
      onStateChanged: () => runtime.notifyBotsChanged({ kinds: ['settings'] }),
      onOwnerPaired: async (botId, appId, ownerOpenId, metadata) => {
        await runtime.bots
          .update(botId, (saved) => ({
            larkApps: (saved.larkApps ?? []).map((entry) =>
              entry.appId === appId
                ? {
                    ...entry,
                    ownerOpenId,
                    ...(metadata?.botName ? { botName: metadata.botName } : {})
                  }
                : entry
            )
          }))
          .catch(() => undefined)
      }
    },
    onInstance: (service) => {
      runtime.larkHost = service
    }
  })
  runtime.larkHostLifecycle = larkInstall
  stops.push(() => {
    runtime.larkHostLifecycle = null
    larkInstall.stop()
  })
  return {
    startPhoneAccess: () => phoneAccess?.start(),
    stop: () => {
      stops.splice(0).forEach((stop) => stop())
    }
  }
}
