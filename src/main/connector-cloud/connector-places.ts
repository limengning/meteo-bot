// A place is the bot home a connector start runs in; its id names the bot with no lookup.
import { teamSharingOn } from '../bots/team-share/team-sharing-switch'
import { z } from 'zod'
import { lazyZodSchema } from '../../shared/schema/lazy-zod-schema'
import {
  CONNECTOR_CLIENT_LIMITS,
  type ConnectorBot,
  type ConnectorBotWorkspace
} from '../../shared/connectors/connector-cloud-contract'
import {
  botDiscordServers,
  discordMembersOf,
  type Bot,
  type BotMember
} from '../../shared/bot-types'
import {
  DISCORD_MEMBER_PATTERN,
  DISCORD_SNOWFLAKE_PATTERN,
  DISCORD_WORKSPACE
} from '../../shared/connector-bot-discord-contract'
import type { ExternalConversationBot } from '../../shared/connectors/external-conversation-link'
import {
  BOT_MAX_SHARES,
  botShareUsable,
  type BotShare
} from '../../shared/bots/sharing/bot-team-shares'
import {
  ConnectorBotShareSchema,
  type ConnectorBotShare
} from '../../shared/connector-share-contract'
import type { AgentCard } from '../../shared/bots/sharing/agent-card-contract'
import { agentCardOf } from '../../shared/bots/shared-with-me/shared-agent-card'
import type { RuntimeStore } from '../runtime/construction/runtime-store-contract'

const Place = lazyZodSchema(() => z.tuple([z.enum(['bot', 'bot-chat']), z.string().min(1)]))
type Place = z.infer<typeof Place>

export type ConnectorPlacesStore = Pick<RuntimeStore, 'getBots'>

function decodePlace(placeId: string): Place | null {
  try {
    const parsed = Place.safeParse(JSON.parse(Buffer.from(placeId, 'base64url').toString('utf8')))
    return parsed.success ? parsed.data : null
  } catch {
    return null
  }
}

/** The bot home a start's place names; null for any other place. */
export function placeLaunchTarget(placeId: string): ExternalConversationBot | null {
  const place = decodePlace(placeId)
  return place ? { kind: place[0], botId: place[1] } : null
}

// Ids JSON writes byte for byte, so the bots' share of a hello stays within its cap.
const PLAIN_ID = /^[\w.:-]+$/

// Room a hello keeps for everything but its bots and triggers (capabilities, host name…).
const HELLO_ENVELOPE_RESERVE_BYTES = 8 * 1024
// Room kept for triggers: maxHelloTriggers rules with every field at its cap, in plain text, fit in it.
const HELLO_TRIGGERS_RESERVE_BYTES = 256 * 1024
/** Each bot's share of a hello or bot page, so maxHelloBots of them fit beside the rest. */
export const BOT_HELLO_BUDGET_BYTES = Math.floor(
  (CONNECTOR_CLIENT_LIMITS.maxRequestBytes -
    HELLO_ENVELOPE_RESERVE_BYTES -
    HELLO_TRIGGERS_RESERVE_BYTES) /
    CONNECTOR_CLIENT_LIMITS.maxHelloBots
)

// Each as the contract reads it, at most its maxBotShares, so one bad record never voids the hello.
// Absent when there are none, which the cloud reads as not shared.
function sharedWith(shares: readonly BotShare[] | undefined): { sharedWith?: ConnectorBotShare[] } {
  // Off, the cloud hears of no share, and keeps the ones it has as they are.
  if (!teamSharingOn()) {
    return {}
  }
  const people = (shares ?? [])
    // A declined share is not shared: the cloud hears nothing of it.
    .filter((share) => share.kind !== 'account' || botShareUsable(share))
    .map((share) =>
      share.kind === 'account'
        ? { shareId: share.shareId, accountId: share.accountId }
        : { shareId: share.shareId, email: share.email }
    )
    .filter((share) => ConnectorBotShareSchema.safeParse(share).success)
    .slice(0, BOT_MAX_SHARES)
  return people.length > 0 ? { sharedWith: people } : {}
}

// Only a shared bot's, so none while sharing is off.
function purposeField(botPurpose: string | undefined): { botPurpose?: string } {
  return botPurpose && teamSharingOn() ? { botPurpose } : {}
}

// Only an agent the hello lists as shared: nobody else is shown it.
function cardField(bot: Bot, google: boolean): { agentCard?: AgentCard } {
  const agentCard = sharedWith(bot.shares).sharedWith ? agentCardOf(bot, google) : undefined
  return agentCard ? { agentCard } : {}
}

/** Drops trailing Discord rows when an entry exceeds its hello byte budget. */
function withinBotBudget(bot: ConnectorBot): ConnectorBot {
  const workspaces = [...(bot.sharedAppWorkspaces ?? [])]
  while (
    workspaces.at(-1)?.source === 'discord' &&
    Buffer.byteLength(JSON.stringify({ ...bot, sharedAppWorkspaces: workspaces })) >
      BOT_HELLO_BUDGET_BYTES
  ) {
    workspaces.pop()
  }
  return { ...bot, sharedAppWorkspaces: workspaces }
}

/**
 * The bots on this machine as a hello lists them, cut to the contract's caps so one never voids the hello.
 */
export function connectorBots(
  store: ConnectorPlacesStore,
  botsEnabled = true,
  /** Unused since the hosted-provider rows went; kept so callers keep their shape. */
  _gitHubInstallationIds: readonly string[] = [],
  /** What the cloud's last hello answer listed; null before one. */
  _cloudFeatures: ReadonlySet<string> | null = null,
  /** A shared bot's purpose (`ConnectorBotPurposes`); absent, none goes. */
  purposeOf: (botId: string) => string | undefined = () => undefined,
  /** Whether a shared bot's Google works (`ConnectorBotGoogle`); absent, its card names none. */
  googleWorks: (botId: string) => boolean = () => false
): ConnectorBot[] {
  const {
    maxHelloBots,
    maxBotPages,
    maxBotIdLength,
    maxBotMembers,
    maxBotMemberIdLength,
    maxBotWorkspaceMemberIdLength,
    maxBotWorkspaceMembers,
    maxBotHandleLength,
    maxBotWorkspaces
  } = CONNECTOR_CLIENT_LIMITS
  const plain = (id: string, max: number): boolean => id.length <= max && PLAIN_ID.test(id)
  const memberIds = (members: BotMember[], maxLength: number, maxCount: number): string[] =>
    members
      .map((member) => member.id)
      .filter((id) => plain(id, maxLength))
      .slice(0, maxCount)
  // The DM row first among Discord rows; roles (&<roleId>) bypass PLAIN_ID.
  const discordWorkspaces = (bot: Bot): ConnectorBotWorkspace[] => {
    const seen = new Set<string>()
    const servers = botDiscordServers(bot).filter((server) => {
      if (!DISCORD_SNOWFLAKE_PATTERN.test(server.guildId) || seen.has(server.guildId)) {
        return false
      }
      seen.add(server.guildId)
      return true
    })
    if (servers.length === 0) {
      return []
    }
    return [
      { source: 'discord' as const, workspaceId: DISCORD_WORKSPACE, members: [] },
      ...servers.map((server) => ({
        source: 'discord' as const,
        workspaceId: server.guildId,
        members: discordMembersOf(bot.members, server.guildId)
          .map((member) => member.id)
          .filter(
            (id) =>
              id.length <= maxBotWorkspaceMemberIdLength &&
              DISCORD_MEMBER_PATTERN.test(id) &&
              id !== `&${server.guildId}`
          )
          .slice(0, maxBotWorkspaceMembers)
      }))
    ]
  }
  // Every bot a cloud's pages take; the hello picks an older cloud's first maxHelloBots.
  return (store.getBots?.() ?? [])
    .filter((bot) => plain(bot.id, maxBotIdLength))
    .slice(0, maxHelloBots * maxBotPages)
    .map((bot) => ({
      id: bot.id,
      name: displayText(bot.name),
      agent: bot.agent,
      members: memberIds([...bot.members], maxBotMemberIdLength, maxBotMembers),
      // Bots off reads as every bot paused: the cloud keeps the bot, so a running turn's Stop still arrives.
      paused: bot.paused || !botsEnabled,
      ...(plain(bot.folder, maxBotHandleLength) ? { handle: bot.folder } : {}),
      sharedAppWorkspaces: discordWorkspaces(bot).slice(0, maxBotWorkspaces),
      ...sharedWith(bot.shares),
      ...purposeField(purposeOf(bot.id)),
      ...cardField(bot, googleWorks(bot.id))
    }))
    .map(withinBotBudget)
}

/** At most the contract's display length, never splitting a surrogate pair. */
export function displayText(text: string): string {
  const max = CONNECTOR_CLIENT_LIMITS.maxDisplayTextLength
  if (text.length <= max) {
    return text
  }
  const cut = text.slice(0, max)
  return /[\uD800-\uDBFF]$/.test(cut) ? cut.slice(0, -1) : cut
}
