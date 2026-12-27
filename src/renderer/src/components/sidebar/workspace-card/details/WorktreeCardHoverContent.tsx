import React from 'react'
import { HoverCardContent } from '@/components/ui/hover-card'
import { SelectedTextCopyMenu } from '@/components/clipboard/SelectedTextCopyMenu'
import { WORKTREE_NATIVE_CONTEXT_MENU_ATTR } from '../../workspace-actions/context-menu/worktree-context-menu-policy'
import { HoverCardBody, type HoverCardBodyProps } from '../hover/HoverCardBody'

export function WorktreeCardHoverContent(props: HoverCardBodyProps): React.JSX.Element {
  return (
    <HoverCardContent
      side="right"
      align="start"
      sideOffset={8}
      variant="workspace-details"
      className="w-80"
      {...{ [WORKTREE_NATIVE_CONTEXT_MENU_ATTR]: '' }}
      onClick={(event) => event.stopPropagation()}
      onDoubleClick={(event) => event.stopPropagation()}
      onWheel={(event) => event.stopPropagation()}
    >
      <SelectedTextCopyMenu>
        <HoverCardBody {...props} />
      </SelectedTextCopyMenu>
    </HoverCardContent>
  )
}
