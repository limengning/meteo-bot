import type { BotTemplate } from '../create/bot-templates'

const FEED_SETUP =
  'No weather-data connector yet: in its first chat, tell it where your observations and model output live — a URL it can read, a synced folder or exported files.'

export const BOT_TEMPLATES_SERVICE_CENTER: readonly BotTemplate[] = [
  {
    id: 'alert-broadcast',
    category: 'service-center',
    name: 'Alert broadcaster',
    line: 'Turns each new warning into ready-to-send channel copy, and closes the day with a send-out tally.',
    firstChat:
      'Asks where warnings appear in your feed and which channels to cover, then lists everything in force and drafts the send-out for the newest one.',
    mascot: 'E1',
    watches: 'Warnings issued in the feed you connect',
    does: 'Watches for new warnings, drafts copy for each channel with the routing list, and closes the day with a send-out tally.',
    reports: 'Here, when a warning is issued, and at 9 PM',
    connectors: [],
    schedules: [
      {
        id: 'new-warning-check',
        when: 'Hourly from 6 AM to 11 PM',
        what: 'New-warning check',
        rrule: '0 6-23 * * *',
        prompt:
          'Check the feed my owner connected for warnings issued since the last check. For each new one, note whether it is ordinary (blue or yellow) or major (orange or red): a major one still needs the approval sheet and routing slips before public release. Draft ready-to-send copy for each channel my owner covers — decision SMS, media email, operator SMS, phone line and social — with the channel routing list and the 30-minute social deadline. One line when there is nothing new.'
      },
      {
        id: 'nightly-tally',
        when: 'Daily at 9 PM',
        what: 'Send-out tally',
        rrule: '0 21 * * *',
        prompt:
          'Close the day’s send-out tally for the warnings my owner’s feed saw: what was issued, what went to which channels and when, what is unconfirmed or undelivered, whether each high-level call-out reached its responsible person, and what to chase before midnight.'
      }
    ],
    events: [],
    skills: [],
    needsSetup:
      'It drafts, never sends: posting to SMS, social accounts or your site stays a human step until you connect a channel. Its copy arrives ready to send.',
    example: [
      'New orange gale warning 14:20: major — approval sheet drafted, then SMS, media email, site banner and social copy with routing lists.',
      'Tally: 3 warnings sent today, 2 channels confirmed; one county SMS unconfirmed and one call-out unanswered — chase.'
    ]
  },
  {
    id: 'media-desk',
    category: 'service-center',
    name: 'Media desk',
    line: 'Drafts the daily TV script and social posts from the day’s forecast products.',
    firstChat:
      'Asks which weather feed to read, then drafts one evening script and one morning post so you can set the tone, length and graphics cues.',
    mascot: 'O1',
    watches: 'Forecast products and warnings in the weather feed you connect',
    does: 'Writes the morning social post at 7 AM and the evening TV script at 4:30 PM, in plain language with the day’s warnings.',
    reports: 'Here, at 7 AM and 4:30 PM',
    connectors: [],
    schedules: [
      {
        id: 'morning-post',
        when: 'Daily at 7 AM',
        what: 'Morning social post',
        rrule: '0 7 * * *',
        prompt:
          'Draft the morning social post from the latest products in the feed my owner connected: today in three short lines, the warnings in force, and one practical tip. Match the tone of past posts if I have examples.'
      },
      {
        id: 'evening-script',
        when: 'Daily at 4:30 PM',
        what: 'Evening TV script',
        rrule: '30 16 * * *',
        prompt:
          'Draft tonight’s TV script from the latest products in the feed my owner connected: 45 seconds of plain language, what changed since this morning, the warnings in force, tomorrow in one line, and a graphics cue for each segment.'
      }
    ],
    events: [],
    skills: [],
    needsSetup: FEED_SETUP,
    example: [
      'Evening script drafted: fog after midnight along the coast, 40 seconds, graphics cue on the visibility map.',
      'Morning post: three lines plus the orange ice warning and a slip-prevention tip.'
    ]
  },
  {
    id: 'industry-desk',
    category: 'service-center',
    name: 'Industry desk',
    line: 'Turns the week’s weather into sector briefs: power, transport, agriculture and the rest.',
    firstChat:
      'Asks which weather feed to read and which sectors to cover, then drafts one weekly brief here so you can adjust the shape.',
    mascot: 'P3',
    watches: 'Forecasts and warnings in the weather feed you connect',
    does: 'Each Monday drafts sector briefs for the industries my owner picked: process dates, the operational risk, and one suggestion each.',
    reports: 'Here, Mondays at 10 AM',
    connectors: [],
    schedules: [
      {
        id: 'weekly-brief',
        when: 'Mondays at 10 AM',
        what: 'Weekly sector briefs',
        rrule: '0 10 * * 1',
        prompt:
          'Draft this week’s sector briefs from the forecast in the feed my owner connected: one short section per sector my owner picked — power, transport, agriculture or others — with process dates, the operational risk and one suggestion each. Mark confidence honestly and carry over last week’s open items.'
      }
    ],
    events: [],
    skills: [],
    needsSetup: FEED_SETUP,
    example: [
      'Power: two wind ramps Tuesday and Friday — schedule turbine maintenance outside both.',
      'Transport: morning fog Wednesday and Thursday on the eastern expressway; suggest advisory notices by Tuesday noon.'
    ]
  },
  {
    id: 'outreach-writer',
    category: 'service-center',
    name: 'Outreach writer',
    line: 'Drafts one science-outreach post a week, tied to the season and the weather calendar.',
    firstChat:
      'Asks which topics and channels to write for, then drafts its first post here so you can set the voice.',
    mascot: 'L2',
    watches: 'The season’s weather topics and upcoming observance days',
    does: 'Each Wednesday drafts one outreach post: a current weather topic explained in plain language, with a picture cue and a safety takeaway.',
    reports: 'Here, Wednesdays at 9 AM',
    connectors: [],
    schedules: [
      {
        id: 'weekly-post',
        when: 'Wednesdays at 9 AM',
        what: 'Weekly outreach draft',
        rrule: '0 9 * * 3',
        prompt:
          'Draft this week’s outreach post: pick the weather topic people are asking about right now — the season, a recent process, or an upcoming observance day such as World Meteorological Day or Disaster Prevention Day — explain it in plain language, add a picture cue, and end with one safety takeaway. Offer a backup topic.'
      }
    ],
    events: [],
    skills: [],
    example: [
      'Draft: why the first autumn cold surge feels colder than the thermometer says; picture cue — a clothing-layer chart.',
      'Backup topic ready: what a warning’s three colours actually ask you to do.'
    ]
  }
]
