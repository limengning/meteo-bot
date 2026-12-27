import { useMobileTranslation } from '../../i18n/use-mobile-translation'
import type { BotTemplateCategory } from '../../../../src/shared/bots/create/bot-templates'

/** A template category's name, as the desktop page says it. */
export function useBotTemplateCategoryLabel(): (category: BotTemplateCategory) => string {
  const t = useMobileTranslation()
  return (category) => {
    switch (category) {
      case 'weather':
        return t('bots.templates.category.weather', 'Weather')
      case 'service-center':
        return t('bots.templates.category.service-center', 'Service center')
    }
  }
}
