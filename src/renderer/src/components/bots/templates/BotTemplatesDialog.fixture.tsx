import { defineFixture } from '../../../component-fixtures/component-fixture'
import { stubBots } from '../../../component-fixtures/fixture-bots'
import BotTemplatesDialog from './BotTemplatesDialog'

export const weatherFilter = defineFixture({
  width: 960,
  store: { activeModal: 'bot-templates', modalData: { category: 'weather' } },
  setup: () => stubBots([]),
  render: () => <BotTemplatesDialog />
})
