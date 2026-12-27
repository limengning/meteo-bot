// What a connect trip (Connect Discord) says when it ends, and where its account shows afterwards,
// per source: every surface that runs or finishes one reads it here.
import { translate } from '@/i18n/i18n'
import type { ConnectorConnectSource } from '../../../../../shared/connectors/connector-cloud-contract'
import { botDiscordErrorMessage } from '../discord/bot-discord-copy'

const TRIP_ERRORS: Record<
  ConnectorConnectSource,
  (code: string, hostName: string | null) => string
> = {
  discord: botDiscordErrorMessage
}

export function connectorTripErrorMessage(
  source: ConnectorConnectSource,
  code: string,
  hostName: string | null
): string {
  return TRIP_ERRORS[source](code, hostName)
}

export function connectorConnectedMessage(source: ConnectorConnectSource): string {
  switch (source) {
    case 'discord':
      return translate('bots.discord.connect.linked', 'Discord linked.')
  }
}

/** Discord shows under Settings › Bots. */
export const CONNECTOR_SETTINGS_PANE = {
  discord: 'bots'
} as const satisfies Record<ConnectorConnectSource, string>
