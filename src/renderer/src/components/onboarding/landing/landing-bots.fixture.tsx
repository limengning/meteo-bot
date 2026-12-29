import { defineFixture } from '../../../component-fixtures/component-fixture'
import { stubBots } from '../../../component-fixtures/fixture-bots'
import { mascotAvatar, type BotMascotId } from '#shared/bot-avatar'
import type { Bot } from '#shared/bot-types'
import { LandingBotsSection } from './landing-bots'

function bot(id: string, name: string, mascot: BotMascotId, templateId?: string): Bot {
  return {
    id,
    name,
    hostId: 'local',
    folder: id,
    folderWorkspaceId: `fw-${id}`,
    agent: 'claude',
    avatar: mascotAvatar(mascot),
    paused: false,
    notifications: { needsPermission: true, taskComplete: true, couldNotFinish: true },
    members: [],
    slack: null,
    linear: null,
    github: null,
    chatSessionId: `chat-${id}`,
    createdAt: 1,
    updatedAt: 1,
    ...(templateId ? { templateId } : {})
  }
}

const BOTS = [
  bot('chief', 'Duty chief forecaster', 'H1', 'chief-forecaster'),
  bot('broadcast', 'Alert broadcaster', 'E1', 'alert-broadcast'),
  bot('custom', 'Scratch bot', 'F1')
]

export const grouped = defineFixture({
  width: 480,
  setup: () => stubBots(BOTS),
  render: () => <LandingBotsSection />
})

export const empty = defineFixture({
  width: 480,
  setup: () => stubBots([]),
  render: () => <LandingBotsSection />
})
