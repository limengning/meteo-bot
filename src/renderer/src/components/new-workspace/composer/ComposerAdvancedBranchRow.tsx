import React from 'react'
import { useTranslate } from '@/i18n/use-translate'
import {
  PROPERTY_INPUT_CLASS,
  PROPERTY_KEY_CLASS,
  PROPERTY_ROW_CLASS
} from './composer-property-row-classes'

export function ComposerAdvancedBranchRow({
  inputId,
  sourceKind,
  value,
  onValueChange
}: {
  inputId: string
  sourceKind?: string
  value: string | undefined
  onValueChange: (value: string | undefined) => void
}): React.JSX.Element | null {
  const t = useTranslate()
  if (sourceKind && sourceKind !== 'branch') {
    return null
  }
  return (
    <div className={PROPERTY_ROW_CLASS}>
      <label htmlFor={inputId} className={PROPERTY_KEY_CLASS}>
        {t('auto.components.NewWorkspaceComposerCard.branch', 'Branch')}
      </label>
      <div className="flex min-w-0 items-center">
        <input
          id={inputId}
          type="text"
          value={value ?? ''}
          onChange={(event) => onValueChange(event.target.value)}
          placeholder={t('auto.components.NewWorkspaceComposerCard.branchAuto', 'Auto')}
          className={PROPERTY_INPUT_CLASS}
        />
      </div>
    </div>
  )
}
