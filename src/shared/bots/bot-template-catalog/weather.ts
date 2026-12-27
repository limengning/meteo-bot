import type { BotTemplate } from '../create/bot-templates'

const WEATHER_FEED_SETUP =
  'No weather-data connector yet: in its first chat, tell it where your observations and model output live — a URL it can read, a synced folder or exported files.'

export const BOT_TEMPLATES_WEATHER: readonly BotTemplate[] = [
  {
    id: 'chief-forecaster',
    category: 'weather',
    name: 'Duty chief forecaster',
    line: 'Guards the day’s weather call: morning analysis, the 8 AM discussion and the evening update.',
    firstChat:
      'Asks which weather feed to read, then drafts the day’s outlook from overnight observations, the latest model runs and the warnings in force, ready before the 8 AM discussion.',
    mascot: 'H1',
    watches: 'The weather feed you connect and the warnings in force',
    does: 'Prepares the pre-discussion analysis, runs the 8 AM and 4 PM discussions, and keeps the day’s forecast consistent across updates.',
    reports: 'Here, at 7:30 AM, 4 PM and 9 PM',
    connectors: [],
    schedules: [
      {
        id: 'morning-analysis',
        when: 'Daily at 7:30 AM',
        what: 'Pre-discussion analysis',
        rrule: '30 7 * * *',
        prompt:
          'Run the pre-discussion analysis on the weather feed my owner connected: the last 24 hours of observations, what the latest model runs changed against the previous run, warnings in force and near expiry, and today’s service duties. End with a draft conclusion for the 8 AM discussion and the two things most likely to prove it wrong.'
      },
      {
        id: 'afternoon-review',
        when: 'Daily at 4 PM',
        what: 'Afternoon review',
        rrule: '0 16 * * *',
        prompt:
          'Hold the afternoon review: compare the morning conclusion against the day’s observations so far, state what held and what moved, update the evening forecast, and recommend raise, keep or cancel for each warning in force.'
      },
      {
        id: 'evening-watch',
        when: 'Daily at 9 PM',
        what: 'Evening watch',
        rrule: '0 21 * * *',
        prompt:
          'Evening watch: re-check the latest observations and model output against this evening’s forecast. If an orange-or-above warning is in force or the conclusion now looks wrong, say what changed and what to guard overnight; otherwise post a one-line all-clear.'
      }
    ],
    events: [],
    skills: [],
    needsSetup: WEATHER_FEED_SETUP,
    example: [
      '8 AM discussion: the rain band holds north of the city until noon, then crosses it — keep the morning warning, raise nothing yet.',
      'Evening watch: the 4 PM forecast verified within one county; the wind warning stays up overnight.'
    ]
  },
  {
    id: 'short-range',
    category: 'weather',
    name: 'Short-range forecaster',
    line: 'Turns the morning discussion into the day’s forecast products, and keeps them current.',
    firstChat:
      'Asks which weather feed to read, then walks one full day — the 7:30 pre-analysis, the 8 AM discussion, the 10:30 products and the 4:30 PM revision — so you can adjust the formats.',
    mascot: 'J1',
    watches: 'Observations and model runs in the weather feed you connect',
    does: 'Drafts the day’s bulletin and decision products at 10:30, and revises them at 4:30 PM against the afternoon review.',
    reports: 'Here, at 7:30 AM, 10:30 AM and 4:30 PM',
    connectors: [],
    schedules: [
      {
        id: 'pre-analysis',
        when: 'Daily at 7:30 AM',
        what: 'Pre-analysis notes',
        rrule: '30 7 * * *',
        prompt:
          'Prepare the pre-analysis notes from the weather feed my owner connected: 24-hour observations, how the latest model runs moved against the previous run, warnings near expiry, and today’s service commitments. List what the 8 AM discussion must settle.'
      },
      {
        id: 'morning-products',
        when: 'Daily at 10:30 AM',
        what: 'Forecast products',
        rrule: '30 10 * * *',
        prompt:
          'Draft the day’s forecast products from the 8 AM conclusion: the public bulletin and the short decision note. Check every element against the 10:00 observations before posting, and flag anything that already disagrees.'
      },
      {
        id: 'evening-revision',
        when: 'Daily at 4:30 PM',
        what: 'Evening revision',
        rrule: '30 16 * * *',
        prompt:
          'Revise tonight’s products against the afternoon review: what held, what moved, and the hour-by-hour for tonight and tomorrow morning. Post the revised bulletin and note what changed.'
      }
    ],
    events: [],
    skills: [],
    needsSetup: WEATHER_FEED_SETUP,
    example: [
      '10:30 bulletin posted: gusts to 70 km/h on the coast this afternoon, easing after sunset.',
      '4:30 PM revision: tomorrow’s morning fog window moved two hours later; city bulletin updated.'
    ]
  },
  {
    id: 'nowcasting-watch',
    category: 'weather',
    name: 'Nowcasting watch',
    line: 'Keeps an hourly eye on radar and stations, and calls out building severe weather early.',
    firstChat:
      'Asks which weather feed to read, then runs one hourly watch cycle so you can judge the format: echoes, trends, and whether anything is heading toward a warning threshold.',
    mascot: 'K2',
    watches: 'Radar, satellite and station observations in the weather feed you connect',
    does: 'Reviews the latest radar and observations every hour, tracks organised cells against warning thresholds, and drafts short-term updates and warning proposals.',
    reports: 'Here, hourly from 6 AM to 11 PM',
    connectors: [],
    schedules: [
      {
        id: 'hourly-watch',
        when: 'Hourly from 6 AM to 11 PM',
        what: 'Hourly watch',
        rrule: '0 6-23 * * *',
        prompt:
          'Watch cycle on the weather feed my owner connected: latest radar echoes and station extremes, movement and trend of any organised cells, and how far they are from warning thresholds. Draft the short-term update if cells threaten; otherwise post one line saying all quiet.'
      }
    ],
    events: [],
    skills: [],
    needsSetup: WEATHER_FEED_SETUP,
    example: [
      '13:00 watch: a 45 dBZ line 60 km northwest, moving in at 40 km/h — city centre in range in about 90 minutes.',
      'All quiet: echoes decayed, nothing near a threshold.'
    ]
  },
  {
    id: 'extended-outlook',
    category: 'weather',
    name: 'Extended-range outlook',
    line: 'Looks past the week ahead: a two-week process outlook, refreshed weekly.',
    firstChat:
      'Asks which weather feed to read, then drafts its first two-week outlook here so you can adjust the format and the confidence wording.',
    mascot: 'M1',
    watches: 'Ensemble runs and climate signals in the weather feed you connect',
    does: 'Each Monday drafts a two-week outlook: likely weather processes with dates, temperature trend and rainfall pattern, each with a confidence note.',
    reports: 'Here, Mondays at 8 AM',
    connectors: [],
    schedules: [
      {
        id: 'weekly-outlook',
        when: 'Mondays at 8 AM',
        what: 'Two-week outlook',
        rrule: '0 8 * * 1',
        prompt:
          'Draft this week’s two-week outlook from the weather feed my owner connected: likely processes with expected dates, the temperature trend, and the rainfall pattern, each with a confidence note and what would change it. Compare against last week’s outlook and say what moved.'
      }
    ],
    events: [],
    skills: [],
    needsSetup: WEATHER_FEED_SETUP,
    example: [
      'Two-week outlook: a cold-air process around the 14th–16th, medium confidence; otherwise mild and dry.',
      'The rain band sits south of the province this week — watching Tuesday’s runs for a north shift.'
    ]
  },
  {
    id: 'decision-service',
    category: 'weather',
    name: 'Decision service',
    line: 'Writes the morning brief for government readers: what happened, what’s coming, what to do.',
    firstChat:
      'Asks which weather feed to read and who the brief goes to, then drafts one morning brief here for you to adjust the shape.',
    mascot: 'N1',
    watches: 'Observations, forecasts and warnings in the weather feed you connect',
    does: 'Each weekday morning drafts the decision brief — yesterday’s weather, today’s risks with timing, and one suggested action per risk — and updates it when a warning is issued.',
    reports: 'Here, weekdays at 9 AM',
    connectors: [],
    schedules: [
      {
        id: 'morning-brief',
        when: 'Weekdays at 9 AM',
        what: 'Morning decision brief',
        rrule: '0 9 * * 1-5',
        prompt:
          'Draft the morning decision brief from the weather feed my owner connected: yesterday’s weather in one paragraph, today’s and tomorrow’s risks with timing, and one suggested action per risk. Plain language for government readers, under one page.'
      },
      {
        id: 'process-recap',
        when: 'Fridays at 5:30 PM',
        what: 'Weekly process recap',
        rrule: '30 17 * * 5',
        prompt:
          'If a notable weather process ran this week, draft the recap: a timeline, how the forecasts and warnings verified with their lead times, reported impacts, and what to improve next time. If there was none, post one line saying so.'
      }
    ],
    events: [],
    skills: [],
    needsSetup: WEATHER_FEED_SETUP,
    example: [
      'Morning brief: yesterday’s storms missed downtown; today gusts to 70 km/h on the ridge roads — suggest a traffic notice before 11 AM.',
      'Process recap: Sunday’s rain verified two hours early; the warning went out 95 minutes ahead.'
    ]
  },
  {
    id: 'warning-desk',
    category: 'weather',
    name: 'Warning desk',
    line: 'Tracks every warning from draft to release to cancellation, and chases the call-outs.',
    firstChat:
      'Asks where warnings live in your weather feed, then lists everything in force right now with its expiry, so you can check the register format.',
    mascot: 'H2',
    watches: 'Warnings in force, their levels and their expiry times',
    does: 'Keeps a live register of warnings in force, flags ones nearing expiry that still verify, and drafts renewals and cancellations for sign-off.',
    reports: 'Here, hourly from 6 AM to 11 PM',
    connectors: [],
    schedules: [
      {
        id: 'hourly-register',
        when: 'Hourly from 6 AM to 11 PM',
        what: 'Warning register',
        rrule: '0 6-23 * * *',
        prompt:
          'Check the warning register on the weather feed my owner connected: for each warning in force, does the weather still verify? Flag ones nearing expiry that should be renewed, with a draft renewal, and draft cancellations for those that no longer do.'
      },
      {
        id: 'nightly-close',
        when: 'Daily at 10 PM',
        what: 'Nightly register close',
        rrule: '0 22 * * *',
        prompt:
          'Close the day’s register: warnings issued with their lead times, call-outs made and acknowledged, warnings still in force overnight, and anything unacknowledged or unsigned. List what needs chasing in the morning.'
      }
    ],
    events: [],
    skills: [],
    needsSetup: WEATHER_FEED_SETUP,
    example: [
      'Orange rain warning expires in 40 minutes; rain still over threshold — renewal draft ready for sign-off.',
      'Nightly close: 3 warnings issued today, shortest lead time 50 minutes; one call-out unacknowledged — chase in the morning.'
    ]
  }
]
