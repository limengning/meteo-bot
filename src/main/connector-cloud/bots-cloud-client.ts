// A bot's Discord link and the account's pending access requests, as the signed-in account sees
// them in Orca Cloud.
import * as z from 'zod'
import { discordCloudAnswer, discordCloudClient } from './connector-discord-cloud-client'
import {
  ConnectorAccessRequest,
  ConnectorAccessRequestList,
  type BotAccessDecision
} from '../../shared/connector-bot-access-contract'
import {
  CONNECTOR_PATHS,
  type ConnectorConnectSource
} from '../../shared/connectors/connector-cloud-contract'
import {
  ConnectorConnectRedeemRequestSchema,
  ConnectorConnectRedeemSchema,
  ConnectorConnectStartRequestSchema,
  ConnectorConnectStartSchema
} from '../../../cloud/packages/connector-contract/src/connect-messages'
import { botsCloudAnswer as answer } from './bots-cloud-answer'
import { connectorLinksClient } from './connector-links-cloud-client'
import type { CloudAnswerResult } from '../../shared/connector-cloud-answer-result'
import type { ConnectorCloud } from './connector-cloud'
import type { ConnectorResult } from './connector-cloud-request'

/** A cloud with bots off, or from before access requests, has none to list. */
function accessListAnswer(
  result: ConnectorResult<ConnectorAccessRequestList>
): CloudAnswerResult<ConnectorAccessRequestList> {
  return !result.ok && result.status === 404 && result.error === null
    ? { ok: true, value: { requests: [] } }
    : answer(result)
}

export function botsCloudClient(cloud: Pick<ConnectorCloud, 'call'>) {
  return {
    /** Starts the one-trip sign-in; it returns to `loopback` or, without one, to orca://<source>/link. */
    startConnect: async (
      source: ConnectorConnectSource,
      options: {
        loopback: { port: number; nonce: string } | null
        switchAccount: boolean
        loginKey?: string
        addAccess?: { workspace?: string }
      }
    ) =>
      discordCloudAnswer(
        await cloud.call(
          `${CONNECTOR_PATHS[source]}/connect`,
          // The contract's own check: a loopback whole or not at all, switchAccount only when set.
          ConnectorConnectStartRequestSchema.parse({
            v: 1,
            ...(options.loopback
              ? { loopbackPort: options.loopback.port, loopbackNonce: options.loopback.nonce }
              : {}),
            ...(options.switchAccount ? { switchAccount: true } : {}),
            ...(options.loginKey ? { loginKey: options.loginKey } : {}),
            ...(options.addAccess ? { addAccess: options.addAccess } : {})
          }),
          ConnectorConnectStartSchema
        )
      ),
    /** Spends the trip's one-time result and links its account, in one step. */
    redeemConnect: async (source: ConnectorConnectSource, result: string) =>
      discordCloudAnswer(
        await cloud.call(
          `${CONNECTOR_PATHS[source]}/connect/redeem`,
          ConnectorConnectRedeemRequestSchema.parse({ v: 1, result }),
          ConnectorConnectRedeemSchema
        )
      ),
    /** The account's pending access requests, newest first. */
    accessRequests: async () =>
      accessListAnswer(
        await cloud.call(CONNECTOR_PATHS.accessRequests, undefined, ConnectorAccessRequestList, {
          method: 'GET'
        })
      ),
    /** Opens a request from the owner's link, once; the cloud refuses any other account, and leaves a token for a bot not in botIds unspent. */
    redeemAccessRequest: async (token: string, botIds: readonly string[]) =>
      answer(
        await cloud.call(
          `${CONNECTOR_PATHS.accessRequests}/redeem`,
          { v: 1, token, botIds },
          ConnectorAccessRequest
        )
      ),
    decideAccessRequest: async (requestId: string, decision: BotAccessDecision) =>
      answer(
        await cloud.call(
          `${CONNECTOR_PATHS.accessRequests}/${encodeURIComponent(requestId)}/decision`,
          { v: 1, decision },
          z.undefined()
        )
      ),
    /** The account's linked people per connector. */
    links: connectorLinksClient(cloud),
    ...discordCloudClient(cloud)
  }
}

export type BotsCloudClient = ReturnType<typeof botsCloudClient>

/** Signed-out answer code, mirroring the removed Slack client's desktop errors. */
const CLOUD_SIGNED_OUT_ERROR = 'signed_out'

/** Runs `run` as the signed-in account; signed out, answers so without calling the cloud. */
export async function withBotsCloudClient<T>(
  cloud: Pick<ConnectorCloud, 'call'> | null,
  run: (client: BotsCloudClient) => Promise<CloudAnswerResult<T>>
): Promise<CloudAnswerResult<T>> {
  return cloud ? await run(botsCloudClient(cloud)) : { ok: false, error: CLOUD_SIGNED_OUT_ERROR }
}
