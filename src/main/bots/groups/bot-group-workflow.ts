// The room workflow's once-per-member delivery: what a first turn sends, and the marking that
// keeps later turns from sending it again.
import type { BotGroup } from '#shared/bots/groups/bot-group'
import type { BotGroupRuntime } from './bot-group-runtime'

/** The workflow text a member's first turn carries, or nothing once it was delivered to that
 *  session (local) or member (a remote key). */
export function botGroupWorkflowFor(
  group: Pick<BotGroup, 'workflow' | 'workflowDelivered'>,
  key: string
): string | undefined {
  return group.workflow && !group.workflowDelivered?.includes(key) ? group.workflow : undefined
}

/** Records that a session (or remote member key) received the workflow. Idempotent: two first
 *  turns racing only risk one lost mark, which re-sends the text once more. */
export function markBotGroupWorkflowDelivered(
  groups: Pick<BotGroupRuntime, 'store'>,
  groupId: string,
  key: string
): void {
  const group = groups.store.get(groupId)
  if (!group.workflow || group.workflowDelivered?.includes(key)) {
    return
  }
  groups.store.put({ ...group, workflowDelivered: [...(group.workflowDelivered ?? []), key] })
}
