import { defineFixture } from '../../../component-fixtures/component-fixture'
import {
  EVENT_ONLY_SCHEDULE,
  type AutomationEventTrigger
} from '../../../../../shared/automation-event-triggers'
import { AutomationBotEventsField } from './AutomationBotEventsField'

const triggers: AutomationEventTrigger[] = [
  {
    id: 'hook-1',
    source: 'webhook',
    event: 'call',
    rev: 0,
    subject: 'deploy'
  },
  {
    id: 'gmail-1',
    source: 'gmail',
    event: 'new_email',
    from: ['ci@example.com']
  },
  {
    id: 'calendar-1',
    source: 'calendar',
    event: 'starting_soon',
    minutesBefore: 5
  }
]

function Panel({ rules }: { rules: AutomationEventTrigger[] }): React.JSX.Element {
  return (
    <div className="flex flex-col gap-4 p-4">
      <AutomationBotEventsField triggers={rules} onEditInChat={() => {}} />
    </div>
  )
}

export const withNames = defineFixture({ width: 560, render: () => <Panel rules={triggers} /> })

export const savedRow = defineFixture({
  width: 560,
  render: () => (
    <div className="p-4">
      <AutomationBotEventsField triggers={triggers.slice(0, 2)} onEditInChat={() => {}} />
    </div>
  )
})

export const eventOnly = defineFixture({
  width: 560,
  render: () => (
    <div className="p-4">
      <AutomationBotEventsField triggers={triggers} />
    </div>
  )
})

void EVENT_ONLY_SCHEDULE
