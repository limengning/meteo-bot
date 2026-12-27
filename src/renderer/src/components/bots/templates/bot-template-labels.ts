import type { Translate } from '@/i18n/use-translate'
import type { BotTemplateCategory } from '../../../../../shared/bots/create/bot-templates'

export function botTemplateCategoryLabel(category: BotTemplateCategory, t: Translate): string {
  switch (category) {
    case 'weather':
      return t('bots.templates.category.weather', 'Weather')
    case 'service-center':
      return t('bots.templates.category.service-center', 'Service center')
  }
}
