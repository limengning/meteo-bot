import { useState } from 'react'
import { ChevronDown } from 'lucide-react'
import { Button } from '@/components/ui/button'
import { PendingWorkspaceEmojiShortcodes } from '@/lib/workspace/display/pending-workspace-emoji-shortcodes'
import { defineFixture } from '../../component-fixtures/component-fixture'
import type { Repo } from '../../../../shared/repository/repo-types'
import SmartWorkspaceNameField from './SmartWorkspaceNameField'

const repo: Repo = {
  id: 'repo-orca',
  path: '/Users/dev/orca',
  displayName: 'orca',
  badgeColor: '#64748b',
  addedAt: 0
}

function ComposerSurfacePreview({ initialQuery = '' }: { initialQuery?: string }) {
  const [value, setValue] = useState(initialQuery)
  const [pendingEmojiShortcodes] = useState(() => new PendingWorkspaceEmojiShortcodes())
  return (
    <div className="space-y-4 rounded-xl border border-border bg-background p-4">
      <div className="space-y-1">
        <span className="text-xs font-medium text-muted-foreground">
          Create From <span className="text-muted-foreground/70">[Optional]</span>
        </span>
        <SmartWorkspaceNameField
          repos={[repo]}
          selectedRepo={repo}
          repoId={repo.id}
          onRepoChange={() => {}}
          value={value}
          onValueChange={setValue}
          pendingEmojiShortcodes={pendingEmojiShortcodes}
          onBranchSelect={() => {}}
          branchesEnabled
        />
      </div>
      <div className="space-y-1">
        <span className="text-xs font-medium text-muted-foreground">Agent [Optional]</span>
        <div className="flex h-9 items-center rounded-md border border-input bg-background px-3 text-sm text-muted-foreground">
          Claude Code
        </div>
      </div>
      <div>
        <Button type="button" variant="ghost" size="xs" className="-ml-2">
          Advanced
          <ChevronDown />
        </Button>
      </div>
      <div className="flex justify-end">
        <Button type="button" size="sm">
          Create
        </Button>
      </div>
    </div>
  )
}

const wait = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms))

async function selectMode(frame: HTMLElement, mode: string): Promise<void> {
  await wait(60)
  const tab = frame.querySelector<HTMLElement>(`[data-smart-name-mode="${mode}"]`)
  if (!tab) {
    throw new Error(`Missing source tab: ${mode}`)
  }
  tab.dispatchEvent(
    new PointerEvent('pointerdown', {
      bubbles: true,
      cancelable: true,
      button: 0,
      pointerType: 'mouse'
    })
  )
  tab.click()
  await wait(260)
}

export const smart = defineFixture({
  width: 480,
  render: () => <ComposerSurfacePreview />,
  interact: (frame) => selectMode(frame, 'smart')
})

export const branches = defineFixture({
  width: 480,
  render: () => <ComposerSurfacePreview />,
  interact: (frame) => selectMode(frame, 'branches')
})
