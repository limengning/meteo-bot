import type { AdmittedMessage } from '../native-chat/agent-session-wire/host/structured-agent-session-host-types'
import type { ConnectorAsker } from '../../shared/connector-asker-contract'
import type { LinkedConversation } from './external-conversation-links'
import type { SlackMirrorTurn } from './external-conversation-turn-ends'

/** Optional mirror hooks the seam calls; null without a channel that mirrors Orca-typed messages. */
export type ConversationMirrorHooks = {
  opened: (
    linked: LinkedConversation | null,
    asker: ConnectorAsker,
    fresh: boolean
  ) => LinkedConversation | null
  admitted: (message: AdmittedMessage) => void
  turnPosted: (sessionId: string) => boolean
  turnEnded: (sessionId: string) => SlackMirrorTurn | null
}
