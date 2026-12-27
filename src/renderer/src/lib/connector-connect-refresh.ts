// What a connect trip's link changes on the host: its linked accounts, and the source's own state.
import type { ConnectorConnectSource } from '../../../shared/connectors/connector-cloud-contract'
import type { ExecutionHostId } from '../../../shared/execution-host/execution-host'
import { refreshBotDiscord } from './bot-discord-state'
import { refreshConnectorLinks } from './connector-links-state'

const REFRESH: Record<ConnectorConnectSource, (hostId: ExecutionHostId) => Promise<unknown>> = {
  discord: (hostId) => Promise.all([refreshBotDiscord(hostId), refreshConnectorLinks(hostId)])
}

export function refreshAfterConnectorConnect(
  source: ConnectorConnectSource,
  hostId: ExecutionHostId
): Promise<unknown> {
  return REFRESH[source](hostId)
}
