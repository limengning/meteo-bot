import { type BotConnector, botsLinkSummary } from '@/components/bots/connectors/bot-connectors'
import { botDiscordErrorMessage } from '@/components/bots/discord/bot-discord-copy'
import { translate } from '@/i18n/i18n'
import type { BotDiscordView } from '@/lib/bot-discord-state'
import type { Bot } from '../../../../../shared/bot-types'
import { BOT_DISCORD_OFF } from '../../../../../shared/connector-bot-discord-contract'

export function connectorSummary(
  id: Exclude<BotConnector['id'], 'discord'>,
  bots: readonly Bot[],
  googleConnected: boolean
): string {
  if (id === 'telegram' || id === 'lark') {
    return botsLinkSummary(bots, id)
  }
  if (id === 'google' && googleConnected) {
    return translate('settings.bots.slackConnected', 'Connected')
  }
  return translate('settings.bots.googleNotConnected', 'Not connected yet')
}

export function discordConnectorSummary(
  view: BotDiscordView,
  signedOut: boolean,
  hostName: string | null,
  bots: readonly Bot[]
): string {
  if (signedOut) {
    return botDiscordErrorMessage('signed_out', hostName)
  }
  if (view.status === 'loading') {
    return translate('settings.bots.discordStatus.checking', 'Checking')
  }
  if (view.status === 'off') {
    return botDiscordErrorMessage(BOT_DISCORD_OFF, hostName)
  }
  if (view.status === 'failed') {
    return botDiscordErrorMessage(view.error, hostName)
  }
  return view.discord.allowed
    ? botsLinkSummary(bots, 'discord')
    : botDiscordErrorMessage('discord_not_allowed', hostName)
}
