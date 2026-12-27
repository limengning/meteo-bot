// `bots.links.*` and `bots.connect.*`: a host's linked accounts and connect trips, run as that
// host's own Orca account for whichever client asks.
import * as z from 'zod'
import { lazyZodSchema } from '../schema/lazy-zod-schema'
import { DISCORD_SNOWFLAKE_PATTERN } from '../connector-bot-discord-contract'
import { TELEGRAM_NUMERIC_ID_PATTERN } from '../connector-bot-telegram-contract'
import { LarkRegionSchema } from '../connector-bot-lark-contract'
import { CONNECTOR_CONNECT_SOURCES } from '../connectors/connector-cloud-contract'
import { CONNECTOR_CONNECT_CODE_PATTERN } from '../connectors/connector-return-link-url'
import { CONNECTOR_LINK_SOURCES } from '../connectors/connector-links-contract'

const Id = lazyZodSchema(() => z.string().min(1).max(256))
const Query = lazyZodSchema(() => z.string().max(200))

const DiscordSnowflake = lazyZodSchema(() => z.string().regex(DISCORD_SNOWFLAKE_PATTERN))
export const BotDiscordGuild = lazyZodSchema(() => z.object({ guildId: DiscordSnowflake }))
export const BotDiscordUnlink = lazyZodSchema(() => z.object({ userId: DiscordSnowflake }))
export const BotDiscordPeople = lazyZodSchema(() =>
  z.object({ guildId: DiscordSnowflake, query: Query })
)
export const BotDiscordDefaultBot = lazyZodSchema(() =>
  z.object({
    botId: Id.nullable(),
    guildId: DiscordSnowflake.optional(),
    userId: DiscordSnowflake.optional()
  })
)

export const BotLarkStartQr = lazyZodSchema(() => z.object({ botId: Id, region: LarkRegionSchema }))
export const BotLarkQrSession = lazyZodSchema(() => z.object({ sessionId: Id }))
export const BotLarkConnectManual = lazyZodSchema(() =>
  z.object({
    botId: Id,
    region: LarkRegionSchema,
    appId: z.string().trim().min(1).max(128),
    appSecret: z.string().trim().min(1).max(256),
    /** Update an existing app's secret in place; must match appId and its saved region. */
    replaceAppId: z.string().trim().min(1).max(128).optional()
  })
)
export const BotLarkAppId = lazyZodSchema(() => z.object({ appId: Id }))
export const BotLarkPeople = lazyZodSchema(() => z.object({ appId: Id, query: Query }))
export const BotLarkDisconnect = lazyZodSchema(() => z.object({ botId: Id, appId: Id }))

const Source = lazyZodSchema(() => z.enum(CONNECTOR_CONNECT_SOURCES))
const ClientLoopback = lazyZodSchema(() =>
  z.object({
    port: z.number().int().min(1024).max(65_535),
    nonce: z.string().regex(CONNECTOR_CONNECT_CODE_PATTERN)
  })
)

/** `switchAccount` is "Not you?", which lets the person pick another account. */
export const ConnectorConnectStart = lazyZodSchema(() =>
  z.object({
    source: Source,
    switchAccount: z.boolean(),
    /** The asking device opens the page in its own browser and brings the result back here. */
    returnTo: z.literal('client').optional(),
    /** Paired desktop's own loopback listener for `returnTo: 'client'`; older hosts ignore it. */
    clientLoopback: ClientLoopback.optional()
  })
)
export const ConnectorConnectWait = lazyZodSchema(() => z.object({ tripId: z.uuid() }))
export const ConnectorConnectCancel = lazyZodSchema(() => z.object({ source: Source }))
/** The "Open Orca" fallback's result, from orca://<source>/link; the host checks its shape. */
export const ConnectorConnectRedeemParams = lazyZodSchema(() =>
  z.object({
    source: Source,
    result: z.string().max(512)
  })
)

/** One of the host account's linked people. */
export const BotLinkedAccount = lazyZodSchema(() =>
  z.object({
    source: z.enum(CONNECTOR_LINK_SOURCES),
    workspaceId: Id,
    userId: Id
  })
)

const TelegramNumericId = lazyZodSchema(() => z.string().regex(TELEGRAM_NUMERIC_ID_PATTERN))
/** Bounded JPEG profile photo for new one-tap Telegram creation (fits paired 1 MB RPC frame). */
export const TELEGRAM_INITIAL_PHOTO_MAX_BYTES = 512 * 1024
export const TELEGRAM_INITIAL_PHOTO_MAX_BASE64_CHARS =
  Math.ceil(TELEGRAM_INITIAL_PHOTO_MAX_BYTES / 3) * 4

/** `replaceTelegramBotId`: Reconnect; that link and its people move to the new bot once it pairs. */
export const BotTelegramStartPairing = lazyZodSchema(() =>
  z.object({
    botId: Id,
    replaceTelegramBotId: TelegramNumericId.optional(),
    profilePhotoJpeg: z.string().min(1).max(TELEGRAM_INITIAL_PHOTO_MAX_BASE64_CHARS).optional()
  })
)
/** A pasted @BotFather token; it goes only to Telegram and this host's own credential store. */
export const BotTelegramConnectToken = lazyZodSchema(() =>
  z.object({
    botId: Id,
    token: z.string().trim().min(1).max(200),
    replaceTelegramBotId: TelegramNumericId.optional()
  })
)
export const BotTelegramPairingId = lazyZodSchema(() => z.object({ pairingId: Id }))
export const BotTelegramId = lazyZodSchema(() => z.object({ telegramBotId: TelegramNumericId }))
export const BotTelegramPeople = lazyZodSchema(() =>
  z.object({ telegramBotId: TelegramNumericId, query: Query })
)
export const BotTelegramDisconnect = lazyZodSchema(() =>
  z.object({ botId: Id, telegramBotId: TelegramNumericId })
)

export const BotIMessageSetup = lazyZodSchema(() =>
  z.discriminatedUnion('action', [
    z.object({ action: z.literal('state') }),
    z.object({
      action: z.literal('manage'),
      botId: Id,
      generation: Id,
      operation: z.enum(['pause', 'resume', 'remove', 'open', 'allow', 'refresh', 'diagnostics'])
    }),
    z.object({ botId: Id, action: z.literal('check') }),
    z.object({ botId: Id, action: z.literal('allow') }),
    z.object({ botId: Id, action: z.literal('connect'), login: Id, owner: Id.optional() }),
    z.object({ botId: Id, action: z.literal('poll'), token: Id }),
    z.object({ botId: Id, action: z.literal('cancel'), token: Id }),
    z.object({ botId: Id, action: z.literal('disconnect') })
  ])
)
export type IMessageManagement = Extract<z.infer<typeof BotIMessageSetup>, { action: 'manage' }>
export type IMessageAction = Exclude<
  z.infer<typeof BotIMessageSetup>,
  { action: 'state' | 'manage' }
>
