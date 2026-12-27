import type { BotAgentSetup } from './bots/settings/bot-agent-setup'

/** 'new': a new conversation in the bot's folder each run; 'chat': continue the bot's Chat, or the
 *  chat the target names. */
export type AutomationBotRunsIn = 'new' | 'chat'
/**
 * 'thread' answers in the thread the event happened on. 'owner' posts to the bot's paired owner DM
 * on Feishu/Lark, Telegram or iMessage.
 */
export type AutomationBotResultsTo = 'chat' | 'owner' | 'none' | 'thread'

/** Where a result posts, by its label. */
export function botResultsPlace(resultsTo: AutomationBotResultsTo): string {
  if (resultsTo === 'owner') {
    return 'your DM'
  }
  return resultsTo
}

/** The bot an automation runs as: its folder, agent and preamble replace the project target. */
export type AutomationBotTarget = {
  botId: string
  runsIn: AutomationBotRunsIn
  /** With runsIn 'chat': the one of the bot's chats runs continue instead of its Home Chat, and its
   *  title when saved. A run whose chat is gone fails rather than going to the Home Chat, unless
   *  homeIfGone: set when Orca chose the chat (a wait runs in the chat that made it), not a person.
   *  toConversation: that wait was made by a turn its chat's thread owns, so its run answers there. */
  chat?: { sessionId: string; title?: string; homeIfGone?: true; toConversation?: true }
  resultsTo: AutomationBotResultsTo
  /** Results to the bot's Chat start a turn, as a message the bot answers; off, they wait there as a
   *  note it reads with the person's next message. Older hosts drop it and always start one. */
  letBotReact?: boolean
  /** Its own agent and launch for runs in a new conversation; absent, the bot's. Kept when the bot
   *  switches agents, since a launch belongs to its agent. Older hosts drop it. */
  agentSetup?: BotAgentSetup
  /** Whose Home Chat its "chat" runs and results use, and whom its runs act for: a teammate's account
   *  id; absent is the owner. Host-set only. Older hosts drop it. */
  home?: string
}
