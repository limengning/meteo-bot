import { Bot as BotIcon, Plus } from 'lucide-react'
import type { LucideIcon } from 'lucide-react'
import { Button } from '@/components/ui/button'
import { BotAvatar } from '@/components/bots/avatars/BotAvatar'
import { openBotFromSidebar } from '@/components/bots/sidebar/rows/BotRow'
import { botRefKey } from '@/lib/bot-hosts'
import { useBots, useBotsEnabled } from '@/lib/bot-catalog'
import { openBotTemplates } from '@/components/bots/templates/bot-templates-open'
import { botTemplateCategoryLabel } from '@/components/bots/templates/bot-template-labels'
import { CATEGORY_ICONS } from '@/components/bots/templates/BotTemplatesToolbar'
import { useTranslate, type Translate } from '@/i18n/use-translate'
import {
  BOT_TEMPLATE_CATEGORIES,
  botTemplate,
  type BotTemplateCategory
} from '#shared/bots/create/bot-templates'
import type { Bot } from '#shared/bot-types'

type LandingBotGroup = {
  key: string
  label: string
  icon: LucideIcon | null
  category: BotTemplateCategory | null
  bots: Bot[]
}

function landingBotGroups(bots: readonly Bot[], t: Translate): LandingBotGroup[] {
  const byCategory = new Map<BotTemplateCategory, Bot[]>()
  const custom: Bot[] = []
  for (const bot of bots) {
    const category = botTemplate(bot.templateId)?.category
    if (category) {
      byCategory.set(category, [...(byCategory.get(category) ?? []), bot])
    } else {
      custom.push(bot)
    }
  }
  const templateGroups = BOT_TEMPLATE_CATEGORIES.filter((category) => byCategory.has(category)).map(
    (category) => ({
      key: category,
      label: botTemplateCategoryLabel(category, t),
      icon: CATEGORY_ICONS[category],
      category,
      bots: byCategory.get(category) ?? []
    })
  )
  if (custom.length === 0) {
    return templateGroups
  }
  return [
    ...templateGroups,
    {
      key: 'custom',
      label: t('landing.bots.custom', 'Custom'),
      icon: null,
      category: null,
      bots: custom
    }
  ]
}

/** The homepage's bots: every listed virtual employee, by category, with a quick path to a new one. */
export function LandingBotsSection(): React.JSX.Element | null {
  const t = useTranslate()
  const enabled = useBotsEnabled()
  const bots = useBots(enabled)
  if (!enabled) {
    return null
  }
  const groups = landingBotGroups(bots, t)
  return (
    <section
      aria-label={t('landing.bots.title', 'Bots')}
      className="w-full rounded-lg border border-border/80 bg-muted/30 p-3 text-left"
    >
      <div className="mb-2 flex items-center justify-between gap-2">
        <span className="inline-flex min-w-0 items-center gap-1.5 text-sm font-medium text-foreground">
          <BotIcon aria-hidden className="size-4 shrink-0 text-muted-foreground" />
          <span className="truncate">{t('landing.bots.title', 'Bots')}</span>
          {bots.length > 0 ? (
            <span className="text-xs font-normal text-muted-foreground">{bots.length}</span>
          ) : null}
        </span>
        <Button variant="outline" size="xs" onClick={() => openBotTemplates()}>
          <Plus aria-hidden />
          {t('landing.bots.new', 'New bot')}
        </Button>
      </div>
      {bots.length === 0 ? (
        <p className="text-xs leading-5 text-muted-foreground">
          {t('landing.bots.empty', 'No bots yet. Create your first one from a template.')}
        </p>
      ) : (
        <div className="space-y-2.5">
          {groups.map((group) => (
            <div key={group.key}>
              <div className="mb-1 flex items-center gap-1.5">
                {group.icon ? (
                  <group.icon aria-hidden className="size-3.5 shrink-0 text-muted-foreground" />
                ) : null}
                <span className="text-xs font-medium text-muted-foreground">{group.label}</span>
                <Button
                  variant="ghost-muted"
                  size="icon-xs"
                  aria-label={t('landing.bots.newCategory', 'New {{category}} bot', {
                    category: group.label
                  })}
                  onClick={() =>
                    group.category
                      ? openBotTemplates({ category: group.category })
                      : openBotTemplates()
                  }
                >
                  <Plus aria-hidden />
                </Button>
              </div>
              <div className="flex flex-wrap gap-1.5">
                {group.bots.map((bot) => (
                  <button
                    key={botRefKey(bot)}
                    type="button"
                    onClick={() => openBotFromSidebar(bot, () => {})}
                    className="inline-flex max-w-full items-center gap-1.5 rounded-full border border-border/80 bg-background px-2 py-1 text-xs text-foreground shadow-xs transition-colors hover:bg-accent cursor-pointer"
                  >
                    <BotAvatar bot={bot} className="size-4.5 rounded-full" />
                    <span className="max-w-40 truncate">{bot.name}</span>
                  </button>
                ))}
              </div>
            </div>
          ))}
        </div>
      )}
    </section>
  )
}
