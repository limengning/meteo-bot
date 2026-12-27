// Who can ask the bot, every connector at once: each Discord server, Telegram bot and Feishu/Lark app's own whole list.
import type {
  Bot,
  BotDiscordServer,
  BotLarkApp,
  BotTelegramLink
} from '../../../../../shared/bot-types'
import { BotNoConnectors } from '../../settings/bots/BotConnectorsSection'
import { type BotConnectorEntry, useBotConnectorEntries } from '../connectors/bot-connector-entries'
import { botConnectorTitleText } from '../connectors/bot-connector-titles'
import { ACCOUNT_CONNECTORS } from '../connectors/bot-connectors'
import { BotWhoCanAskList, type BotWhoCanAskService } from '../access/BotWhoCanAskList'
import { useDiscordCard } from '../discord/BotDiscordCard'
import { LarkHearAppsNote } from '../lark/LarkHearAppsNote'
import { useLarkWhoCanAsk } from '../lark/use-lark-who-can-ask'
import { useTelegramWhoCanAsk } from '../telegram/use-telegram-who-can-ask'

type PeopleEntry = Extract<BotConnectorEntry, { kind: 'discord' | 'telegram' | 'lark' }>

function ConnectorPeople({
  bot,
  entry,
  people,
  note
}: {
  bot: Bot
  entry: PeopleEntry
  people: BotWhoCanAskService
  note?: React.ReactNode
}): React.JSX.Element {
  const connector = ACCOUNT_CONNECTORS.find((candidate) => candidate.id === entry.kind)
  return (
    <section className="flex min-w-0 flex-col gap-2">
      <h3 className="flex items-center gap-2 text-xs font-medium text-muted-foreground">
        {connector ? <connector.Icon className="size-3.5 shrink-0" /> : null}
        <span className="min-w-0 truncate">{botConnectorTitleText(entry.title)}</span>
      </h3>
      <div className="rounded-[10px] bg-foreground/[0.035] p-3">
        <BotWhoCanAskList bot={bot} service={people} />
        {note}
      </div>
    </section>
  )
}

function DiscordPeople(p: { bot: Bot; entry: PeopleEntry; server: BotDiscordServer }) {
  return (
    <ConnectorPeople bot={p.bot} entry={p.entry} people={useDiscordCard(p.bot, p.server).people} />
  )
}

function TelegramPeople({
  bot,
  entry,
  link
}: {
  bot: Bot
  entry: PeopleEntry
  link: BotTelegramLink
}): React.JSX.Element {
  return <ConnectorPeople bot={bot} entry={entry} people={useTelegramWhoCanAsk(bot, link)} />
}

function LarkPeople({
  bot,
  entry,
  app
}: {
  bot: Bot
  entry: PeopleEntry
  app: BotLarkApp
}): React.JSX.Element {
  return (
    <ConnectorPeople
      bot={bot}
      entry={entry}
      people={useLarkWhoCanAsk(bot, app)}
      note={<LarkHearAppsNote bot={bot} app={app} className="mt-2 text-xs text-muted-foreground" />}
    />
  )
}

export function BotWhoCanAskPage({ bot }: { bot: Bot }): React.JSX.Element {
  const entries = useBotConnectorEntries(bot).filter(
    (entry): entry is PeopleEntry =>
      entry.kind === 'discord' || entry.kind === 'telegram' || entry.kind === 'lark'
  )
  if (entries.length === 0) {
    return <BotNoConnectors bot={bot} />
  }
  return (
    <>
      {entries.map((entry) => {
        switch (entry.kind) {
          case 'discord':
            return <DiscordPeople key={entry.key} bot={bot} entry={entry} server={entry.discord} />
          case 'telegram':
            return <TelegramPeople key={entry.key} bot={bot} entry={entry} link={entry.telegram} />
          case 'lark':
            return <LarkPeople key={entry.key} bot={bot} entry={entry} app={entry.lark} />
        }
      })}
    </>
  )
}
