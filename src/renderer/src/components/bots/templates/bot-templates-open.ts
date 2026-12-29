import { useAppStore } from '@/store'
import type { Bot } from '#shared/bot-types'
import type { BotTemplateCategory } from '#shared/bots/create/bot-templates'

/** Opens Bot templates over the app, on `templateId` when given, else on the template it last showed.
 *  `category` filters the list when no template is asked. `onCreated` hears of a bot made before it closes. */
export function openBotTemplates(
  options: {
    templateId?: string
    category?: BotTemplateCategory
    onCreated?: (bot: Bot) => void
  } = {}
): void {
  const { templateId, category, onCreated } = options
  useAppStore.getState().openModal('bot-templates', {
    ...(templateId ? { templateId } : category ? { category } : {}),
    ...(onCreated ? { onCreated } : {})
  })
}
