import React from 'react'
import CacheTimer from '../activity/CacheTimer'
import { TruncatedSidebarLabel } from '../../../ui/truncated-sidebar-label'
import type { WorktreeCardController } from '../controller/use-worktree-card-controller'
import {
  WorktreeCardDeleteQuickAction,
  WorktreeCardDetachedHeadBadge,
  WorktreeCardPrimaryBadge,
  WorktreeCardPrimaryStar,
  WorktreeCardProjectNameBadge,
  WorktreeCardRepoChip,
  WorktreeCardRuntimeHostMark,
  WorktreeCardSparseBadge
} from '../identity/worktree-card-header-items'
import { WorktreeCardNotificationsMutedBadge } from '../identity/WorktreeCardNotificationsMutedBadge'
import { WorktreeCardWslBridgeOfflineBadge } from '../identity/WorktreeCardWslBridgeOfflineBadge'
import { Badge } from '@/components/ui/badge'
import { WindowMarkerBadge } from '@/components/window-ownership/WindowMarkerBadge'
import { lazyWithRetry } from '@/app-shell/startup/lazy-with-retry'

const LazyAutoNameFailedIndicator = lazyWithRetry(
  () =>
    import('../identity/AutoNameFailedIndicator').then((module) => ({
      default: module.AutoNameFailedIndicator
    })),
  { reloadKey: 'auto-name-failed-indicator' }
)

const LazyWorktreeCardSshHostControl = lazyWithRetry(
  () =>
    import('../host/WorktreeCardSshHostControl').then((module) => ({
      default: module.WorktreeCardSshHostControl
    })),
  { reloadKey: 'worktree-card-ssh-host-control' }
)
import {
  WorktreeCardConflictBadge,
  WorktreeCardFolderPath
} from '../metadata/worktree-card-meta-items'
import { CardHostBadge } from '../host/CardHostBadge'
import { WorktreeTitleInlineRename } from '../identity/WorktreeTitleInlineRename'
import {
  useWorktreeCardRolledUpUnread,
  useWorktreeCardTitleStatus
} from '../surface/worktree-card-title-status'
import { WorktreeCardLineAgent } from '../surface/WorktreeCardLineAgent'
import {
  WorktreeCardLineProject,
  WorktreeCardLineProjectName
} from '../surface/WorktreeCardLineProject'
import { WorktreeCardLineEnd, worktreeLineMark } from '../surface/WorktreeCardLineEnd'
import { WorktreeCardTitleStatus } from '../surface/worktree-card-title-status-row'
import { cn } from '@/lib/class-names'
import { cardElement } from './card-template-compiler'

type Card = WorktreeCardController
const part = cardElement<Card>

// Why: a parent hover card already shows the full title, so the title skips its own tooltip.
const withoutTitleTooltip = (title: React.ReactElement): React.ReactElement => title

function CardTitle({
  props,
  card
}: {
  props: Readonly<Record<string, unknown>>
  card: Card
}): React.JSX.Element {
  const { affiliateListMode } = card
  const isWindowMarker = Boolean(card.windowMarkerOwnerKey || card.windowMarkerLabel)
  // Bold and the unread dot are one signal: any unread the card speaks for, its own or a hidden one.
  const rolledUpUnread = useWorktreeCardRolledUpUnread()
  const unread = card.showUnreadEmphasis || rolledUpUnread
  const quietLine = worktreeLineMark(useWorktreeCardTitleStatus()) === null && card.compactLine
  return (
    <WorktreeTitleInlineRename
      displayName={card.visibleCardTitle}
      renameFrom={card.lineTask ? card.worktree.displayName : undefined}
      disabled={card.isDeleting || affiliateListMode}
      showUnreadEmphasis={unread}
      dimReadTitle={!isWindowMarker && props.dimWhenRead === true && !card.isActiveSurface}
      className={cn(
        card.compactLine ? 'text-xs leading-5' : 'text-[13px] leading-5',
        quietLine && !unread && !card.isActiveSurface && 'text-muted-foreground'
      )}
      editingClassName="flex-1"
      titleWrapper={props.tooltip === false ? withoutTitleTooltip : undefined}
      onEditingChange={affiliateListMode ? undefined : card.setTitleRenaming}
      onRename={card.handleRenameTitle}
      beginEditing={!affiliateListMode && card.shouldBeginRename}
      onBeginEditingConsumed={
        affiliateListMode ? undefined : () => card.setRenamingWorktreeId(null)
      }
    />
  )
}

function CardLineAgent({ card }: { card: Card }): React.JSX.Element | null {
  const status = useWorktreeCardTitleStatus()
  return status ? <WorktreeCardLineAgent card={card} status={status} /> : null
}

function CardLineEnd({ card }: { card: Card }): React.JSX.Element | null {
  const status = useWorktreeCardTitleStatus()
  return status ? <WorktreeCardLineEnd card={card} status={status} /> : null
}

function sshControl(props: Readonly<Record<string, unknown>>, card: Card): React.ReactNode {
  const { repo } = card
  if (!repo?.connectionId) {
    return null
  }
  return (
    <React.Suspense fallback={null}>
      <LazyWorktreeCardSshHostControl
        targetId={repo.connectionId}
        targetLabel={card.sshTargetLabel || repo.displayName}
        status={card.sshStatus}
        targetRemoved={card.sshTargetRemoved}
        sshOwnerEnvironmentId={card.sshOwnerEnvironmentId}
        iconOnly={props.iconOnly === true}
        onPointerDown={card.stopQuickActionPointerPropagation}
      />
    </React.Suspense>
  )
}

function sidebarLabel(text: string, tooltip: unknown): React.ReactNode {
  return (
    <TruncatedSidebarLabel
      text={text}
      variant="meta"
      // Why: a whole-card hover already shows the full identity; a nested tooltip would compete.
      tooltipEnabled={tooltip !== false}
    />
  )
}

function CardTitlePrSlot(): React.JSX.Element | null {
  return null
}

export const CARD_IDENTITY_PARTS = {
  Title: part(['dimWhenRead', 'tooltip'], (props, _children, card) => (
    <>
      <CardTitle props={props} card={card} />
      {card.pinnedFolderGroupName &&
        !card.titleRenaming &&
        card.settings?.worktreeCardProjectName !== false && (
          <Badge variant="projectName" className="max-w-[40%]">
            <span dir="auto" className="min-w-0 truncate">
              {card.pinnedFolderGroupName}
            </span>
          </Badge>
        )}
    </>
  )),
  LineAgent: part([], (_props, _children, card) => <CardLineAgent card={card} />),
  LineProject: part([], (_props, _children, card) => (
    <WorktreeCardLineProject worktree={card.worktree} />
  )),
  LineProjectName: part([], (_props, _children, card) => (
    <WorktreeCardLineProjectName worktree={card.worktree} />
  )),
  TitleStatus: part([], (_props, _children, card) =>
    card.compactLine ? (
      <CardLineEnd card={card} />
    ) : (
      <WorktreeCardTitleStatus moved={Boolean(card.windowMarkerOwnerKey)} />
    )
  ),
  TitlePrSlot: part([], (_props, _children, _card) => <CardTitlePrSlot />),
  WindowMarkerIcon: part([], (_props, _children, card) =>
    card.windowMarkerOwnerKey ? (
      <WindowMarkerBadge windowKey={card.windowMarkerOwnerKey} variant="icon" />
    ) : null
  ),
  RepoChip: part(['hasHoverDetails'], (props, _children, card) =>
    card.repo ? (
      <WorktreeCardRepoChip
        repo={card.repo}
        card={card}
        hasHoverDetails={props.hasHoverDetails === true}
      />
    ) : null
  ),
  ProjectNameBadge: part(['hasHoverDetails'], (props, _children, card) =>
    card.repo ? (
      <WorktreeCardProjectNameBadge
        repo={card.repo}
        card={card}
        hasHoverDetails={props.hasHoverDetails === true}
      />
    ) : null
  ),
  SshControl: part(['iconOnly'], (props, _children, card) => sshControl(props, card)),
  RuntimeHostMark: part(['narrowOnly'], (props, _children, card) => (
    <WorktreeCardRuntimeHostMark
      hostId={card.runtimeHostId}
      disconnected={card.isRuntimeDisconnected}
      hostLabel={card.runtimeHostLabel}
      // A bot's row already shows its own computer, so its lines there mark only trouble.
      hideWhenConnected={card.runtimeHostId === card.lineOwnerHostId}
      className={
        props.narrowOnly === true ? 'hidden @max-[260px]/card-body:inline-flex' : undefined
      }
    />
  )),
  RenameError: part([], (_props, _children, card) =>
    card.autoNameFailure ? (
      <React.Suspense fallback={null}>
        <LazyAutoNameFailedIndicator
          card={card}
          failure={card.autoNameFailure}
          onPointerDown={card.stopQuickActionPointerPropagation}
        />
      </React.Suspense>
    ) : null
  ),
  PrimaryBadge: part(['hasHoverDetails'], (props, _children, card) => (
    <WorktreeCardPrimaryBadge card={card} hasHoverDetails={props.hasHoverDetails === true} />
  )),
  PrimaryStar: part([], () => <WorktreeCardPrimaryStar />),
  SparseBadge: part(['hasHoverDetails'], (props, _children, card) => (
    <WorktreeCardSparseBadge
      card={card}
      hasHoverDetails={props.hasHoverDetails === true}
      directories={card.worktree.sparseDirectories}
    />
  )),
  NotificationsMuted: part([], (_props, _children, card) => (
    <WorktreeCardNotificationsMutedBadge worktreeId={card.worktree.id} />
  )),
  WslBridgeOffline: part([], (_props, _children, card) => (
    <WorktreeCardWslBridgeOfflineBadge
      repo={card.repo}
      worktree={card.worktree}
      markInHeader={card.offlineMarkInHeader === true}
    />
  )),
  DeleteQuickAction: part([], (_props, _children, card) => (
    <WorktreeCardDeleteQuickAction
      onPointerDown={card.stopQuickActionPointerPropagation}
      onClick={card.handleWorkspaceQuickAction}
    />
  )),
  MetaRepoBadge: part(['hasHoverDetails'], (props, _children, card) =>
    card.repo ? (
      <WorktreeCardRepoChip
        repo={card.repo}
        card={card}
        hasHoverDetails={props.hasHoverDetails === true}
      />
    ) : null
  ),
  HostBadge: part(['label', 'dropAtNarrow'], (props, _children, card) => (
    <CardHostBadge
      card={card}
      label={typeof props.label === 'string' ? props.label : ''}
      dropAtNarrow={props.dropAtNarrow === true}
    />
  )),
  Branch: part(['tooltip'], (props, _children, card) => sidebarLabel(card.branch, props.tooltip)),
  IdentityLabel: part(['tooltip'], (props, _children, card) =>
    card.identityDisplay ? (
      <span
        data-worktree-card-branch-slot=""
        className="group/branch @container/branch min-w-0 flex-1 not-first:-ml-1.5"
      >
        <span className="block min-w-0 group-not-first/branch:pl-1.5 group-first/branch:@max-[32px]/branch:hidden group-not-first/branch:@max-[38px]/branch:hidden">
          {sidebarLabel(card.identityDisplay, props.tooltip)}
        </span>
      </span>
    ) : null
  ),
  FolderPath: part([], (_props, _children, { worktree }) => (
    <WorktreeCardFolderPath path={worktree.path} />
  )),
  DetachedHead: part(['hasHoverDetails'], (props, _children, card) =>
    card.detachedHeadDisplay ? (
      <WorktreeCardDetachedHeadBadge
        card={card}
        hasHoverDetails={props.hasHoverDetails === true}
        display={card.detachedHeadDisplay}
      />
    ) : null
  ),
  ConflictBadge: part([], (_props, _children, { conflictOperation }) =>
    conflictOperation ? <WorktreeCardConflictBadge operation={conflictOperation} /> : null
  ),
  CacheTimer: part([], (_props, _children, { cacheStartedAt, cacheTtlMs }) =>
    cacheStartedAt != null ? <CacheTimer startedAt={cacheStartedAt} ttlMs={cacheTtlMs} /> : null
  )
}
