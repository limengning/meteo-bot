// A host's connector setup (`bots.discord/telegram/links/connect.*`), run on that host as its own Orca
// account: this app's runtime for its own bots, a paired server's for the server's.
import { callRuntimeRpc } from '@/runtime/rpc/calls/runtime-rpc-call'
import { RuntimeRpcCallError } from '@/runtime/rpc/calls/runtime-rpc-result'
import type { RpcMethodName } from '../../../shared/rpc-contract/rpc-params-catalog.generated'
import type { ExecutionHostId } from '../../../shared/execution-host/execution-host'
import type {
  ConnectorDiscordDisconnectResponse,
  ConnectorDiscordGuildsResponse,
  ConnectorDiscordInstallResponse,
  ConnectorDiscordJoinGuildResponse,
  ConnectorDiscordPeopleResponse,
  ConnectorDiscordState
} from '../../../shared/connector-bot-discord-contract'
import type {
  ConnectorTelegramCheckPrivacyResult,
  ConnectorTelegramClaimResult,
  ConnectorTelegramDiagnosticsResult,
  ConnectorTelegramFinishConnectResult,
  ConnectorTelegramPairingPollResult,
  ConnectorTelegramPairingStartResult,
  ConnectorTelegramPeopleResult,
  ConnectorTelegramState
} from '../../../shared/connector-bot-telegram-contract'
import type { ConnectorConnectSource } from '../../../shared/connectors/connector-cloud-contract'
import type {
  ConnectorLinkKey,
  ConnectorLinksResponse
} from '../../../shared/connectors/connector-links-contract'
import type { ConnectorConnectRedeem } from '../../../../cloud/packages/connector-contract/src/connect-messages'
import { CONNECT_UPDATE_HOST } from '@/lib/host-copy/bot-host-copy'
import { botHostTarget } from './bot-hosts'
import { CONNECTOR_DESKTOP_ERRORS, type ConnectorCallResult } from './connector-call-result'

/** A trip's end: the linked account, or null when it ends at "Open Orca" and its deep link redeems. */
export type ConnectorTripResult = ConnectorCallResult<ConnectorConnectRedeem | null>
export type ConnectorTripWait =
  | { state: 'waiting' }
  | { state: 'done'; result: ConnectorTripResult }

// A wait slice is 45 s on the host; the call allows for the trip there and back.
const TRIP_WAIT_TIMEOUT_MS = 60_000
export const CONNECTOR_TRIP_EXPIRED = 'expired'
export const CONNECTOR_TRIP_CANCELLED = 'cancelled'

export { call as connectorHostCall }

/** An unreachable host, or one too old to have the method, reads as the cloud's plain failure. */
function call<T>(
  hostId: ExecutionHostId,
  method: RpcMethodName,
  params?: unknown,
  timeoutMs?: number,
  scope?: { expectedEnvironmentPairingRevision?: number }
): Promise<ConnectorCallResult<T>> {
  const target = botHostTarget(hostId)
  return callRuntimeRpc<ConnectorCallResult<T>>(target, method, params, {
    timeoutMs,
    ...(scope?.expectedEnvironmentPairingRevision === undefined
      ? {}
      : { expectedEnvironmentPairingRevision: scope.expectedEnvironmentPairingRevision })
  }).catch(() => ({
    ok: false,
    error: CONNECTOR_DESKTOP_ERRORS.failed
  }))
}

export function botDiscordCalls(hostId: ExecutionHostId) {
  return {
    /** A server too old to have Discord reads as needing an update, not a plain failure. */
    state: () =>
      callRuntimeRpc(botHostTarget(hostId), 'bots.discord.state').catch(
        (error: unknown): ConnectorCallResult<ConnectorDiscordState> => ({
          ok: false,
          error:
            error instanceof RuntimeRpcCallError && error.code === 'method_not_found'
              ? CONNECT_UPDATE_HOST
              : CONNECTOR_DESKTOP_ERRORS.failed
        })
      ),
    install: () => call<ConnectorDiscordInstallResponse>(hostId, 'bots.discord.install'),
    guilds: () => call<ConnectorDiscordGuildsResponse>(hostId, 'bots.discord.guilds'),
    join: (args: { guildId: string }) =>
      call<ConnectorDiscordJoinGuildResponse>(hostId, 'bots.discord.join', args),
    people: (args: { guildId: string; query: string }) =>
      call<ConnectorDiscordPeopleResponse>(hostId, 'bots.discord.people', args),
    setDefaultBot: (args: { botId: string | null; guildId?: string; userId?: string }) =>
      call<undefined>(hostId, 'bots.discord.setDefaultBot', args),
    disconnect: (args: { guildId: string }) =>
      call<ConnectorDiscordDisconnectResponse>(hostId, 'bots.discord.disconnect', args),
    unlink: (args: { userId: string }) => call<undefined>(hostId, 'bots.discord.unlink', args)
  }
}

export function botTelegramCalls(hostId: ExecutionHostId) {
  return {
    state: () => call<ConnectorTelegramState>(hostId, 'bots.telegram.state'),
    startPairing: (args: {
      botId: string
      replaceTelegramBotId?: string
      profilePhotoJpeg?: string
    }) => call<ConnectorTelegramPairingStartResult>(hostId, 'bots.telegram.startPairing', args),
    pollPairing: (args: { pairingId: string }) =>
      call<ConnectorTelegramPairingPollResult>(hostId, 'bots.telegram.pollPairing', args),
    cancelPairing: (args: { pairingId: string }) =>
      call<undefined>(hostId, 'bots.telegram.cancelPairing', args),
    clearWebhookAndConnect: (args: { pairingId: string }) =>
      call<ConnectorTelegramFinishConnectResult>(
        hostId,
        'bots.telegram.clearWebhookAndConnect',
        args
      ),
    connectToken: (args: { botId: string; token: string; replaceTelegramBotId?: string }) =>
      call<ConnectorTelegramClaimResult>(hostId, 'bots.telegram.connectToken', args),
    claimState: (args: { telegramBotId: string }) =>
      call<ConnectorTelegramClaimResult>(hostId, 'bots.telegram.claimState', args),
    checkPrivacy: (args: { telegramBotId: string }) =>
      call<ConnectorTelegramCheckPrivacyResult>(hostId, 'bots.telegram.checkPrivacy', args),
    retry: (args: { telegramBotId: string }) =>
      call<undefined>(hostId, 'bots.telegram.retry', args),
    people: (args: { telegramBotId: string; query: string }) =>
      call<ConnectorTelegramPeopleResult>(hostId, 'bots.telegram.people', args),
    disconnect: (args: { botId: string; telegramBotId: string }) =>
      call<undefined>(hostId, 'bots.telegram.disconnect', args),
    exportDiagnostics: (args: { telegramBotId: string }) =>
      call<ConnectorTelegramDiagnosticsResult>(hostId, 'bots.telegram.exportDiagnostics', args)
  }
}

export function connectorLinksCalls(hostId: ExecutionHostId) {
  return {
    list: () => call<ConnectorLinksResponse>(hostId, 'bots.links.list'),
    unlink: (link: ConnectorLinkKey) => call<undefined>(hostId, 'bots.links.unlink', link)
  }
}

export function connectorTripCalls(
  hostId: ExecutionHostId,
  source: ConnectorConnectSource,
  expectedEnvironmentPairingRevision?: number
) {
  const scope =
    expectedEnvironmentPairingRevision === undefined
      ? undefined
      : { expectedEnvironmentPairingRevision }
  return {
    /** The page to open once the host listens for its return; `addAccess` / `clientLoopback` come
     *  back from a host that has them. */
    start: (
      switchAccount: boolean,
      returnTo?: 'client',
      clientLoopback?: { port: number; nonce: string }
    ) =>
      call<{ tripId: string; authorizeUrl: string; clientLoopback?: true }>(
        hostId,
        'bots.connect.start',
        {
          source,
          switchAccount,
          ...(returnTo ? { returnTo } : {}),
          ...(returnTo === 'client' && clientLoopback ? { clientLoopback } : {})
        },
        undefined,
        scope
      ),
    /** One slice of waiting for the trip's end. */
    wait: (tripId: string): Promise<ConnectorTripWait> =>
      callRuntimeRpc<ConnectorTripWait>(
        botHostTarget(hostId),
        'bots.connect.wait',
        { tripId },
        { timeoutMs: TRIP_WAIT_TIMEOUT_MS, ...scope }
      ),
    cancel: () =>
      (scope
        ? callRuntimeRpc(botHostTarget(hostId), 'bots.connect.cancel', { source }, scope)
        : callRuntimeRpc(botHostTarget(hostId), 'bots.connect.cancel', { source })
      ).catch(() => {}),
    redeem: (result: string) =>
      call<ConnectorConnectRedeem>(
        hostId,
        'bots.connect.redeem',
        { source, result },
        undefined,
        scope
      )
  }
}

/** Follows the host's wait slices while this window still owns the trip. */
export async function waitForConnectorTrip(
  calls: ReturnType<typeof connectorTripCalls>,
  tripId: string,
  isCurrent: () => boolean,
  until: number
): Promise<ConnectorTripResult> {
  while (isCurrent()) {
    const waited = await calls.wait(tripId).catch(() => null)
    if (waited?.state === 'done') {
      return waited.result
    }
    if (Date.now() > until) {
      return { ok: false, error: CONNECTOR_TRIP_EXPIRED }
    }
    if (!waited) {
      // The host keeps the trip during a dropped connection.
      await new Promise((resolve) => setTimeout(resolve, 2_000))
    }
  }
  return { ok: false, error: CONNECTOR_TRIP_CANCELLED }
}
