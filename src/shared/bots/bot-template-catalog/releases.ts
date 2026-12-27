import type { BotTemplate } from '../create/bot-templates'

export const BOT_TEMPLATES_RELEASES: readonly BotTemplate[] = [
  {
    id: 'release',
    category: 'releases',
    name: 'Release readiness',
    line: 'Tracks what’s blocking the next release.',
    firstChat:
      'Keeps a short readiness list: failing checks, pull requests waiting for review, open blockers.',
    mascot: 'D1',
    watches: 'Pull requests, checks and workspaces',
    does: 'Keeps a short readiness list: failing checks, pull requests waiting for review, open blockers.',
    reports: 'Here, weekday mornings',
    connectors: [],
    schedules: [
      {
        id: 'readiness-list',
        when: 'Weekdays at 9 AM',
        what: 'Readiness list',
        rrule: '0 9 * * 1-5',
        prompt:
          'Update the release readiness list with the release-readiness skill: failing checks, pull requests waiting for review, open blockers. Lead with blocked or ready.'
      }
    ],
    events: [],
    skills: ['release-readiness'],
    example: [
      '1.5 is blocked by one failing check: typecheck on #4121.',
      'Two pull requests still need a review: #4108, #4130.'
    ]
  },
  {
    id: 'release-notes',
    category: 'releases',
    name: 'Release notes',
    line: 'Drafts the next release’s notes from merged pull requests.',
    firstChat:
      'Finds the last release tag and drafts notes in three groups: new, fixed, changed. You edit them here.',
    mascot: 'E1',
    watches: 'Pull requests merged since the last release',
    does: 'Drafts release notes for users in three groups: new, fixed, changed.',
    reports: 'Here, when you ask',
    connectors: [],
    schedules: [],
    events: [],
    skills: ['release-notes-style'],
    example: ['Draft for 1.5: 4 new, 9 fixed, 2 changed.', 'Biggest change: bots can share skills.']
  }
]
