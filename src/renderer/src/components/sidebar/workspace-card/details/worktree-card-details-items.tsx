import React from 'react'
import { useComposedRefs } from 'radix-ui/internal'
import { WorktreeCardDetailsHover } from './WorktreeCardMeta'
import { WorktreeCardMetaBadges } from '../metadata/WorktreeCardMetaBadges'
import { WorktreeCardPortsTrigger } from './WorktreeCardPorts'
import type { WorktreeCardController } from '../controller/use-worktree-card-controller'

/** Ports and metadata badges; hover triggers merge their props onto this exact div. */
export function renderWorktreeCardIndicators(
  card: WorktreeCardController,
  _hasHoverDetails = false
): React.ReactElement | null {
  const { hasDetails, hasPorts } = card
  if (!hasDetails && !hasPorts) {
    return null
  }
  return (
    <div className="flex shrink-0 items-center gap-1">
      {hasPorts && <WorktreeCardPortsTrigger ports={card.workspacePorts} />}
      {hasDetails && (
        <WorktreeCardMetaBadges
          comment={card.metaComment}
          automationProvenance={card.metaAutomationProvenance}
          cliProvenance={card.metaCliProvenance}
          bot={card.metaBot}
          className="ml-0 pr-0"
        />
      )}
    </div>
  )
}

/** The classic card's hover over its meta-row badges. */
export function WorktreeCardMetaDetailsHover({
  card,
  children
}: {
  card: WorktreeCardController
  children: React.ReactElement
}): React.JSX.Element {
  const { worktree, repo, affiliateListMode, workspacePorts } = card
  return (
    <WorktreeCardDetailsHover
      workspace={worktree}
      repo={repo}
      comment={card.metaComment}
      automationProvenance={card.metaAutomationProvenance}
      cliProvenance={card.metaCliProvenance}
      bot={card.metaBot}
      autoNameFailure={card.autoNameFailure}
      ports={card.hasPorts ? workspacePorts : undefined}
      portTarget={card.workspacePortTarget}
      hoverControl={card.detailsHoverControl}
      onEditComment={affiliateListMode ? undefined : card.handleEditComment}
      onOpenAutomation={affiliateListMode ? undefined : card.handleOpenAutomation}
      onOpenAutomationRun={affiliateListMode ? undefined : card.handleOpenAutomationRun}
    >
      {children}
    </WorktreeCardDetailsHover>
  )
}

/** The hover card over a card's identity (title and meta row). */
export function WorktreeCardIdentityHover({
  card,
  branchName,
  workspaceTitle,
  closed = false,
  children
}: {
  card: WorktreeCardController
  branchName: string | undefined
  workspaceTitle: string | undefined
  /** Drops open requests, e.g. while the title is being renamed, without unmounting the title. */
  closed?: boolean
  children: React.ReactElement<React.RefAttributes<HTMLElement>>
}): React.JSX.Element {
  const { worktree, repo, affiliateListMode, workspacePorts } = card
  const identityRef = React.useRef<HTMLElement>(null)
  const ref = useComposedRefs(children.props.ref, identityRef)
  const hoverControl = card.detailsHoverControl
  return (
    <WorktreeCardDetailsHover
      workspace={worktree}
      repo={repo}
      comment={card.hoverComment}
      automationProvenance={card.metaAutomationProvenance}
      cliProvenance={card.metaCliProvenance}
      bot={card.metaBot}
      autoNameFailure={card.autoNameFailure}
      branchName={branchName}
      workspaceTitle={workspaceTitle}
      renameFrom={card.lineTask ? worktree.displayName : undefined}
      workspaceTitleRenameDisabled={card.isDeleting || affiliateListMode}
      ports={workspacePorts}
      portTarget={card.workspacePortTarget}
      openDelay={100}
      hoverControl={{
        ...hoverControl,
        handleHoverOpenChange: (open) => {
          if (open && closed) {
            return
          }
          if (
            !open ||
            !identityRef.current?.querySelector(
              '[data-worktree-card-identity-indicator]:hover, [data-worktree-card-identity-indicator]:focus-visible, [data-worktree-card-identity-indicator] :focus-visible'
            )
          ) {
            hoverControl.handleHoverOpenChange(open)
          }
        }
      }}
      onRenameWorkspaceTitle={affiliateListMode ? undefined : card.handleRenameTitle}
      onEditComment={affiliateListMode ? undefined : card.handleEditComment}
      onOpenAutomation={affiliateListMode ? undefined : card.handleOpenAutomation}
      onOpenAutomationRun={affiliateListMode ? undefined : card.handleOpenAutomationRun}
    >
      {React.cloneElement(children, { ref })}
    </WorktreeCardDetailsHover>
  )
}
