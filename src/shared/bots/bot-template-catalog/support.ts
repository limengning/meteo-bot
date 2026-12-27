import type { BotTemplate } from '../create/bot-templates'

export const BOT_TEMPLATES_SUPPORT: readonly BotTemplate[] = [
  {
    id: 'feedback',
    category: 'support',
    name: 'Feedback digest',
    line: 'Turns feedback into a weekly list of themes.',
    firstChat:
      'Groups the last month of feedback in the channels you pick into themes, with counts and quotes.',
    mascot: 'F1',
    watches: 'The feedback channels you pick',
    does: 'Groups feedback into themes with quotes and counts.',
    reports: 'Here, Mondays at 9 AM',
    connectors: [],
    schedules: [
      {
        id: 'weekly-themes',
        when: 'Mondays at 9 AM',
        what: 'Themes of the week',
        rrule: '0 9 * * 1',
        prompt:
          'Group last week’s feedback in the channels my owner picked into themes with the feedback-themes skill, biggest first.'
      }
    ],
    events: [],
    skills: ['feedback-themes'],
    example: [
      'Top theme: pasting in the Windows terminal, 7 people, linked ORC-640.',
      'New this week: 3 people asked to export a bot.'
    ]
  }
]
