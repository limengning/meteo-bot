// Where an event rule listens and whose events it takes, in words: the names saved with the rule,
// or the ids themselves. Never a raw id without a name when one was saved.
import { translate } from '@/i18n/i18n'
import type { AutomationGoogleTrigger } from '../../../../../shared/automation-google-triggers'

type Rule = {
  source: string
  in?: readonly string[]
  project?: readonly string[]
  subject?: string
  from?: readonly string[]
  exceptFrom?: readonly string[]
  fromOwner?: boolean
  names?: Readonly<Record<string, string>>
}

function nameOf(rule: Rule, value: string): string | null {
  return rule.names?.[value] ?? value
}

/** Names first, the rest counted: "#orca and 1 more". */
function namedAndMore(names: string[], unnamed: number): string {
  const joined = names.join(', ')
  return unnamed === 0
    ? joined
    : translate('automations.botEvents.andMore', '{{names}} and {{count}} more', {
        names: joined,
        count: unnamed
      })
}

/** "in #orca", "in stablyai/orca" for a rule's places. */
export function placesPhrase(rule: Rule): string | null {
  if (!rule.in?.length) {
    return null
  }
  const names = rule.in.map((place) => nameOf(rule, place) ?? place)
  return translate('automations.botEvents.in', 'in {{places}}', {
    places: namedAndMore(names, 0)
  })
}

/** "on ENG-42" or "on stablyai/orca#12" for a rule's subject. */
export function subjectPhrase(rule: Rule): string | null {
  if (!rule.subject) {
    return null
  }
  return translate('automations.botEvents.subject', 'on {{subject}}', {
    subject: nameOf(rule, rule.subject)
  })
}

/** A Gmail or Calendar rule's filters: "from sam@x.com", "subject containing “invoice”", "10 min before". */
export function googleTriggerPhrases(rule: AutomationGoogleTrigger): string[] {
  if (rule.source === 'calendar') {
    return [
      translate('bots.automations.google.minutesBefore', '{{count}} min before', {
        count: rule.minutesBefore
      }),
      ...(rule.calendar
        ? [
            translate('bots.automations.google.calendar', 'on {{calendar}}', {
              calendar: rule.calendar
            })
          ]
        : [])
    ]
  }
  return [
    ...(rule.from?.length
      ? [translate('bots.automations.google.from', 'from {{who}}', { who: rule.from.join(', ') })]
      : []),
    ...(rule.to?.length
      ? [translate('bots.automations.google.to', 'to {{who}}', { who: rule.to.join(', ') })]
      : []),
    ...(rule.subjectContains
      ? [
          translate('bots.automations.google.subject', 'subject containing “{{text}}”', {
            text: rule.subjectContains
          })
        ]
      : []),
    ...(rule.label
      ? [translate('bots.automations.google.label', 'labelled {{label}}', { label: rule.label })]
      : [])
  ]
}
