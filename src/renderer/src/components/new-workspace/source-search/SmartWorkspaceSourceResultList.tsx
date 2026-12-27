import React from 'react'
import { Button } from '@/components/ui/button'
import { CommandGroup, CommandItem, CommandList } from '@/components/ui/command'
import { useTranslate } from '@/i18n/use-translate'
import { RowIcon, RowLabel } from './smart-workspace-source-row-content'
import { translateSmartWorkspaceEmptyHint } from './smart-workspace-empty-hint'
import type { RowEntry } from '@/lib/workspace/creation/smart-workspace-name-field-model'
import type { WorkItemSourceSearch } from './use-work-item-source-search'

export function SmartWorkspaceSourceResultList({
  model,
  listRef,
  onSelect,
  isLinked,
  beforeResults,
  emptyHint,
  isRowDisabled,
  focusBehavior,
  retryButtonRef,
  returnFocusRef
}: {
  model: Pick<
    WorkItemSourceSearch,
    'mode' | 'typedTextActionRow' | 'loading' | 'searchResultRows' | 'failedSources'
  >
  listRef?: React.Ref<HTMLDivElement>
  onSelect: (row: RowEntry) => void
  isLinked?: (row: RowEntry) => boolean
  beforeResults?: React.ReactNode
  emptyHint?: string
  isRowDisabled?: (row: RowEntry) => boolean
  focusBehavior?: 'page'
  retryButtonRef?: React.Ref<HTMLButtonElement>
  returnFocusRef?: React.RefObject<HTMLInputElement | null>
}): React.JSX.Element {
  const t = useTranslate()
  const { mode, typedTextActionRow, loading, searchResultRows, failedSources } = model
  const failedSourceLabels = failedSources.map(({ mode: id }) => id).join(', ')
  const focusInput = () => returnFocusRef?.current?.focus({ preventScroll: true })
  return (
    <CommandList
      ref={listRef}
      className="!max-h-none min-h-0 flex-1"
      data-focus-behavior={focusBehavior}
    >
      {beforeResults}
      {typedTextActionRow ? (
        <div
          className="sticky top-0 z-10 border-b border-border/40 bg-popover p-1"
          onMouseDown={(event) => event.preventDefault()}
        >
          <CommandItem
            selection="palette"
            key={typedTextActionRow.value}
            value={typedTextActionRow.value}
            onSelect={() => onSelect(typedTextActionRow)}
            density="workspace"
            emphasis={
              typedTextActionRow.kind === 'use-name' || typedTextActionRow.kind === 'create-branch'
                ? 'pinned'
                : 'default'
            }
          >
            <RowIcon row={typedTextActionRow} />
            <RowLabel row={typedTextActionRow} />
          </CommandItem>
        </div>
      ) : null}
      {failedSourceLabels ? (
        <div
          className="flex items-center justify-between gap-2 px-3 py-2 text-xs text-muted-foreground"
          role="status"
        >
          <span>
            {t('workspace.sourceSearch.failed', 'Could not search {{value0}}.', {
              value0: failedSourceLabels
            })}
          </span>
          <Button
            ref={retryButtonRef}
            type="button"
            variant="outline"
            size="xs"
            onMouseDown={(event) => event.preventDefault()}
            onKeyDown={(event) => {
              // cmdk must leave Enter to the button, and the popover must return focus to the input.
              if (event.key === 'Enter') {
                event.stopPropagation()
              }
              if (event.key === 'Tab' && retryButtonRef) {
                event.stopPropagation()
                if (event.shiftKey) {
                  event.preventDefault()
                }
                focusInput()
              }
            }}
            onClick={() => {
              focusInput()
              for (const source of failedSources) {
                source.retry()
              }
            }}
          >
            {t('common.retry', 'Retry')}
          </Button>
        </div>
      ) : null}
      {loading && searchResultRows.length === 0 && !failedSourceLabels ? (
        <div className="space-y-1 p-1">
          {[0, 1, 2].map((index) => (
            <div key={index} className="h-8 animate-pulse rounded bg-muted/40" />
          ))}
        </div>
      ) : searchResultRows.length === 0 && !typedTextActionRow && !failedSourceLabels ? (
        <div className="px-3 py-6 text-center text-xs text-muted-foreground">
          {emptyHint ?? translateSmartWorkspaceEmptyHint(mode)}
        </div>
      ) : searchResultRows.length > 0 ? (
        <CommandGroup>
          {searchResultRows.map((row) => (
            <CommandItem
              selection="palette"
              key={row.value}
              value={row.value}
              disabled={isLinked?.(row) || isRowDisabled?.(row)}
              onSelect={() => onSelect(row)}
              density="workspace"
            >
              <RowIcon row={row} />
              <RowLabel row={row} />
              {isLinked?.(row) ? (
                <span className="ml-auto shrink-0 text-xs text-muted-foreground">
                  {t('workspace.links.linkedResult', 'Linked')}
                </span>
              ) : null}
            </CommandItem>
          ))}
        </CommandGroup>
      ) : null}
    </CommandList>
  )
}
