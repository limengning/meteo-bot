import { defineFixture } from '../../../component-fixtures/component-fixture'
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuTrigger
} from '@/components/ui/dropdown-menu'
import type { Bot } from '../../../../../shared/bot-types'
import { ConfirmationDialogProvider } from '../../dismiss/confirmation/confirmation-dialog'
import { BotNewChatMenuItems } from './BotNewChatMenuItems'

const bot: Bot = {
  id: 'release-helper',
  name: 'Release helper',
  hostId: 'local',
  folder: 'release-helper',
  folderWorkspaceId: 'fw-release-helper',
  agent: 'claude',
  avatar: null,
  paused: false,
  notifications: { needsPermission: true, taskComplete: true, couldNotFinish: true },
  members: [],
  slack: null,
  linear: null,
  github: null,
  chatSessionId: 'release-helper-chat',
  createdAt: 0,
  updatedAt: 0
}

function menuCase(width: number, targetBot = bot) {
  return defineFixture({
    width: width + 40,
    render: () => (
      <ConfirmationDialogProvider>
        <div className="h-[460px] bg-background p-3">
          <DropdownMenu defaultOpen modal={false}>
            <DropdownMenuTrigger>New</DropdownMenuTrigger>
            <DropdownMenuContent align="start" style={{ width }}>
              <BotNewChatMenuItems bot={targetBot} />
            </DropdownMenuContent>
          </DropdownMenu>
        </div>
      </ConfirmationDialogProvider>
    )
  })
}

const longNameBot: Bot = {
  ...bot,
  name: 'Enterprise Release & Deployment Coordinator'
}

export const narrow = menuCase(260)
export const wide = menuCase(420)
export const longNameNarrow = menuCase(236, longNameBot)
