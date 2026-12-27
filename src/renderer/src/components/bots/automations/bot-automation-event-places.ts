// Where an event rule listens and whose events it takes, in words: the names saved with the rule,
// or the ids themselves. Never a raw id without a name when one was saved.
import { getIntlLocale, translate } from '@/i18n/i18n'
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

/** Names first; the rest counted ("#orca and 1 more"), or wholly counted when none is named. */
function listed(names: string[], unnamed: number, unnamedWords: string): string {
  return names.length === 0 ? unnamedWords : namedAndMore(names, unnamed)
}

/** People any one of whom starts it: "you or Dana", "you, Nora, or Dana"; the rest counted ("Nora
 *  or 2 others"), or wholly counted when none is named. */
function eitherOf(names: string[], unnamed: number, unnamedWords: string): string {
  if (names.length === 0) {
    return unnamedWords
  }
  const joined = new Intl.ListFormat(getIntlLocale(), { type: 'disjunction' }).format(names)
  return unnamed === 0
    ? joined
    : translate('automations.botEvents.orMore', '{{names}} or {{count}} others', {
        names: joined,
        count: unnamed,
        defaultValue_one: '{{names}} or {{count}} other'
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

/** "in project Web App" for a rule's projects. */
export function projectPhrase(rule: Rule): string | null {
  if (!rule.project?.length) {
    return null
  }
  const projects = rule.project.map((project) => nameOf(rule, project) ?? project)
  return translate('automations.botEvents.project', 'in project {{projects}}', {
    projects: namedAndMore(projects, 0)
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

/** "from Nora or Sam", "from you" for your own events, or "from 2 people" when none is named. */
export function peoplePhrase(rule: Rule): string | null {
  const own = rule.fromOwner === true
  const from = rule.from ?? []
  if (from.length === 0 && !own) {
    return null
  }
  const names = [
    ...(own ? [translate('automations.botEvents.you', 'you')] : []),
    ...from.flatMap((person) => rule.names?.[person] ?? [])
  ]
  const unnamed = from.length + (own ? 1 : 0) - names.length
  return translate('automations.botEvents.from', 'from {{people}}', {
    people: eitherOf(
      names,
      unnamed,
      translate('automations.botEvents.unnamed.people', '{{count}} people', {
        count: unnamed,
        defaultValue_one: '{{count}} person'
      })
    )
  })
}

/** "except Sam", or "except 2 people" when none is named. */
export function exceptPhrase(rule: Rule): string | null {
  const except = rule.exceptFrom ?? []
  if (except.length === 0) {
    return null
  }
  const names = except.flatMap((person) => rule.names?.[person] ?? [])
  const unnamed = except.length - names.length
  return translate('automations.botEvents.except', 'except {{people}}', {
    people: listed(
      names,
      unnamed,
      translate('automations.botEvents.unnamed.people', '{{count}} people', {
        count: unnamed,
        defaultValue_one: '{{count}} person'
      })
    )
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
