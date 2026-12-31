import { translate } from '@/i18n/i18n'
import type { Translate } from '@/i18n/use-translate'
import type { Bot } from '../../../../../shared/bot-types'
import { WORKBENCH_AGENT } from '#shared/agent-launch/workbench-agent'
import {
  BOT_CHAT_OPTION_ID_PREFIX,
  type TabAgentLaunchOption
} from '../../tab-bar/create-entry/tab-agent-launch-options'

function searchAliases(label: string): string[] {
  const normalized = label.trim().toLowerCase()
  return [normalized, normalized.replace(/[\s_-]+/g, '')]
}

export function buildBotNewChatSearchOptions(
  bot: Bot,
  t: Translate = translate
): TabAgentLaunchOption[] {
  const label = t('bots.newSideChat', 'New side chat')
  const sideChatAliases = searchAliases(t('bots.sideChats', 'Side chats'))
  return [
    {
      agent: WORKBENCH_AGENT,
      id: `${BOT_CHAT_OPTION_ID_PREFIX}new`,
      label,
      aliases: [...searchAliases(label), ...sideChatAliases],
      botChat: { bot, agent: WORKBENCH_AGENT }
    }
  ]
}
