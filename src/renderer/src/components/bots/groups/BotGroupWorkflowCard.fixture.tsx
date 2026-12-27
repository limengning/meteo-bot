import { defineFixture } from '../../../component-fixtures/component-fixture'
import type { BotGroup } from '#shared/bots/groups/bot-group'
import { BotGroupWorkflowCard } from './BotGroupWorkflowCard'

const group: BotGroup = {
  id: 'crew',
  name: 'Night shift',
  hostId: 'local',
  revision: 1,
  folder: 'group-night-shift',
  folderWorkspaceId: 'fw-night-shift',
  createdAt: 1,
  members: [{ botId: 'builds', sessionId: 's-builds' }],
  replyMode: { kind: 'mentions' },
  workflow:
    '## 分工\n\n- **Scout** 先盯发布事件，整理变更清单\n- **Forge** 根据清单起草发布说明，@Scout 确认\n\n交接用 `orca orchestration send --to bot:<name> --type handoff`。'
}

const toggle = async () => {
  document.querySelector<HTMLButtonElement>('[data-bot-group-workflow] button')?.click()
  await new Promise((resolve) => setTimeout(resolve, 100))
}

/** 1 · Collapsed to one line above the room. */
export const collapsed = defineFixture({
  width: 640,
  render: () => <BotGroupWorkflowCard group={group} onEdit={() => {}} />
})

/** 2 · Expanded: the owner's markdown, rendered. */
export const expanded = defineFixture({
  width: 640,
  render: () => <BotGroupWorkflowCard group={group} onEdit={() => {}} />,
  interact: toggle
})
