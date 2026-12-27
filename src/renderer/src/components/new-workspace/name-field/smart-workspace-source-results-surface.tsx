import React from 'react'
import { SmartWorkspaceSourceResultList } from '../source-search/SmartWorkspaceSourceResultList'
import type { Translate } from '@/i18n/use-translate'
import type { SmartWorkspaceNameFieldController } from './use-smart-workspace-name-field-controller'

export function SmartWorkspaceSourceResults(props: {
  controller: SmartWorkspaceNameFieldController
  t: Translate
}): React.JSX.Element {
  const { controller } = props
  const { localInputRef } = controller
  return (
    <SmartWorkspaceSourceResultList
      listRef={controller.resultsListRef}
      retryButtonRef={controller.resultsRetryRef}
      returnFocusRef={localInputRef}
      model={controller}
      onSelect={controller.handleSelect}
    />
  )
}
