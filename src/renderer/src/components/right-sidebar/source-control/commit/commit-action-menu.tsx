import React from 'react'
import { ChevronDown, Loader2 } from 'lucide-react'
import { Button } from '@/components/ui/button'
import { DropdownMenu, DropdownMenuTrigger } from '@/components/ui/dropdown-menu'
import { ShortcutKeyCombo } from '@/components/ui/ShortcutKeyCombo'
import { Tooltip, TooltipContent, TooltipTrigger } from '@/components/ui/tooltip'
import { cn } from '@/lib/class-names'
import type { PrimaryAction } from '@/lib/source-control/actions/source-control-primary-action-types'
import { getScreenSubmitModifierLabel } from '@/lib/keyboard/screen-submit-shortcut'

// Show only useful tooltip context: blockers, counts, or the Commit shortcut.
function shouldShowPrimaryTooltip(
  primaryAction: Pick<PrimaryAction, 'kind' | 'disabled'>
): boolean {
  if (primaryAction.disabled) {
    return true
  }
  return (
    primaryAction.kind === 'commit' ||
    primaryAction.kind === 'push' ||
    primaryAction.kind === 'pull' ||
    primaryAction.kind === 'sync' ||
    primaryAction.kind === 'publish'
  )
}

function PrimaryActionTooltip({
  action,
  side,
  children
}: {
  action: PrimaryAction
  side: 'top' | 'bottom'
  children: React.JSX.Element
}): React.JSX.Element {
  if (!shouldShowPrimaryTooltip(action)) {
    return children
  }
  return (
    <Tooltip>
      <TooltipTrigger asChild>{children}</TooltipTrigger>
      <TooltipContent side={side} sideOffset={6} className="max-w-72">
        {action.kind === 'commit' ? (
          <span className="flex items-center gap-2">
            <span>{action.title}</span>
            <ShortcutKeyCombo keys={[getScreenSubmitModifierLabel(), 'Enter']} />
          </span>
        ) : (
          <span>{action.title}</span>
        )}
      </TooltipContent>
    </Tooltip>
  )
}

export function CommitActionMenu({
  showComposer,
  primaryAction,
  PrimaryIcon,
  showSpinner,
  showChevronSpinner,
  moreCommitAndRemoteActionsLabel,
  dropdownMenuContent,
  onPrimaryAction
}: {
  showComposer: boolean
  primaryAction: PrimaryAction
  PrimaryIcon?: React.ComponentType<{
    className?: string
    'aria-hidden'?: boolean | 'true' | 'false'
  }>
  showSpinner: boolean
  showChevronSpinner: boolean
  moreCommitAndRemoteActionsLabel: string
  dropdownMenuContent: React.ReactNode
  onPrimaryAction: () => void
}): React.JSX.Element {
  return (
    // Keep action and chevron together so edit/commit/push stays in one vertical band.
    <div className={cn('flex min-w-0 items-stretch gap-1', showComposer && 'mt-1')}>
      <div className="flex min-w-0 flex-1 items-stretch">
        <PrimaryActionTooltip action={primaryAction} side="top">
          <span className="flex min-w-0 flex-1" tabIndex={primaryAction.disabled ? 0 : undefined}>
            <Button
              type="button"
              variant="outline"
              size="xs"
              disabled={primaryAction.disabled}
              onClick={() => onPrimaryAction()}
              className="w-full rounded-r-none px-3 text-[11px]"
            >
              {showSpinner ? (
                <Loader2 className="size-3.5 animate-spin" />
              ) : PrimaryIcon ? (
                <PrimaryIcon className="size-3.5" aria-hidden="true" />
              ) : null}
              <span className="truncate">{primaryAction.label}</span>
            </Button>
          </span>
        </PrimaryActionTooltip>
        <DropdownMenu>
          <Tooltip>
            <TooltipTrigger asChild>
              <DropdownMenuTrigger asChild>
                <Button
                  type="button"
                  variant="outline"
                  size="xs"
                  className={cn(
                    'rounded-l-none border-l border-border px-1.5 shrink-0',
                    // Dim with the primary but keep the chevron clickable because remote actions may remain valid.
                    primaryAction.disabled && 'opacity-50'
                  )}
                  aria-label={moreCommitAndRemoteActionsLabel}
                >
                  {showChevronSpinner ? (
                    <Loader2 className="size-3.5 animate-spin" />
                  ) : (
                    <ChevronDown className="size-3.5" />
                  )}
                </Button>
              </DropdownMenuTrigger>
            </TooltipTrigger>
            <TooltipContent side="top" sideOffset={6}>
              {moreCommitAndRemoteActionsLabel}
            </TooltipContent>
          </Tooltip>
          {dropdownMenuContent}
        </DropdownMenu>
      </div>
    </div>
  )
}
