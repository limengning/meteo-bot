import React from 'react'
import { CaseSensitive, GitBranch, GitBranchPlus } from 'lucide-react'
import { useTranslate } from '@/i18n/use-translate'
import { branchRefLabel } from '../../../../../shared/git/refs/branch-ref-label'
import type { RowEntry } from '@/lib/workspace/creation/smart-workspace-name-field-model'

export function RowIcon({ row }: { row: RowEntry }): React.JSX.Element {
  if (row.kind === 'use-name') {
    return <CaseSensitive className="size-3.5 shrink-0 text-muted-foreground" />
  }
  if (row.kind === 'create-branch') {
    return <GitBranchPlus className="size-3.5 shrink-0 text-muted-foreground" />
  }
  return <GitBranch className="size-3.5 shrink-0 text-muted-foreground" />
}

export function RowLabel({ row }: { row: RowEntry }): React.JSX.Element {
  const t = useTranslate()
  if (row.kind === 'use-name') {
    return (
      <span className="min-w-0 truncate">
        {t(
          'auto.components.new.workspace.SmartWorkspaceNameField.useAsWorkspaceName',
          'Use "{{name}}" as workspace name',
          { name: row.name }
        )}
      </span>
    )
  }
  if (row.kind === 'create-branch') {
    return (
      <span className="min-w-0 truncate font-mono text-2xs">
        {t(
          'auto.components.new.workspace.SmartWorkspaceNameField.createNewBranchNamed',
          'Create new branch {{name}}',
          { name: row.name }
        )}
      </span>
    )
  }
  if (row.kind === 'branch') {
    return (
      <span className="min-w-0 truncate font-mono text-2xs">
        {row.label ?? branchRefLabel(row.refName)}
      </span>
    )
  }
  return <span className="min-w-0 truncate" />
}
