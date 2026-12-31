import { MessageSquarePlus } from 'lucide-react'
import { DropdownMenuItem } from '@/components/ui/dropdown-menu'
import { useTranslate } from '@/i18n/use-translate'
import type { Bot } from '#shared/bot-types'
import { useBotNewChatLaunch } from './use-bot-new-chat-launch'

export function BotNewChatMenuItems({ bot, workspaceId }: { bot: Bot; workspaceId?: string }) {
  const t = useTranslate()
  const { startSideChat } = useBotNewChatLaunch(bot, workspaceId)

  return (
    <DropdownMenuItem variant="create" onSelect={startSideChat}>
      <MessageSquarePlus className="size-4" aria-hidden="true" />
      {t('bots.newSideChat', 'New side chat')}
    </DropdownMenuItem>
  )
}
