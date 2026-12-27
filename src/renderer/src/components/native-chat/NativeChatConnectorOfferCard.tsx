// The Connect card a bot asks for with `orca bot connectors --offer`: connects in one click, and reads
// Connected however the connector got added, with the action that adds access to it.
import { useCardBot } from '@/lib/bot-catalog'
import type { ConnectorOffer } from '../../../../shared/bots/connectors/bot-connector-offer'
import { LOCAL_EXECUTION_HOST_ID } from '../../../../shared/execution-host/execution-host'
import { NativeChatGoogleOfferCard } from './NativeChatGoogleOfferCard'
import { ServerSignInOffer, SignInOffer } from './NativeChatSignInOffer'

export function NativeChatConnectorOfferCard({
  offer,
  messageId,
  fallback
}: {
  offer: ConnectorOffer
  messageId: string
  /** The host's line, for a bot this window doesn't list. */
  fallback: string
}): React.JSX.Element {
  // The bot on the host this chat runs on: ids are random per host, so another host's may match.
  const { bot } = useCardBot(offer.botId)
  if (!bot) {
    return <p className="text-sm text-chat-foreground-faint">{fallback}</p>
  }
  if (offer.signIn || offer.source === 'webhook') {
    // Sign in here signs in only this desktop; another host's bot keeps the host's own line.
    return bot.hostId === LOCAL_EXECUTION_HOST_ID ? (
      <SignInOffer bot={bot} offer={offer} messageId={messageId} />
    ) : (
      <ServerSignInOffer bot={bot} offer={offer} messageId={messageId} fallback={fallback} />
    )
  }
  // Google's events come from the host's own Google sign-in, not through Orca Cloud.
  if (offer.source === 'google') {
    return <NativeChatGoogleOfferCard bot={bot} messageId={messageId} />
  }
  return <p className="text-sm text-chat-foreground-faint">{fallback}</p>
}
