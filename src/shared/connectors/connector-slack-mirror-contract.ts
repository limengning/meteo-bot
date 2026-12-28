// The Slack mirror routes (`slack.mirror`): the owner's Orca-typed messages posted into the chat's
// Slack thread under their name. Mirror of cloud/packages/connector-contract's slack-mirror messages.
import * as z from 'zod'
import { lazyZodSchema } from '../schema/lazy-zod-schema'
import type { ConnectorCloudFeature } from '../connector-cloud-features'

export const SLACK_MIRROR_FEATURE = 'slack.mirror' satisfies ConnectorCloudFeature

/** The cloud's refusals (409, 429, 503); a code this build doesn't know reads as permanent. */
export const SLACK_MIRROR_ERRORS = [
  'thread_not_found',
  'is_archived',
  'not_in_channel',
  'missing_scope',
  'file_too_large',
  'rate_limited',
  'transient',
  'not_found',
  // The named fileIds are no longer staged.
  'files_expired',
  // Update or delete after Delete from Slack, or a post reusing its id.
  'deleted',
  'not_installed',
  // Any other refusal from Slack.
  'slack_refused'
] as const
/** GET `…/mirror/status`: what the chat's Slack menu says of the thread, cached by the cloud. */
export const SlackMirrorStatus = lazyZodSchema(() =>
  z.object({
    channelName: z.string().min(1).max(200).optional().catch(undefined),
    external: z.literal(true).optional().catch(undefined),
    archived: z.literal(true).optional().catch(undefined),
    notInChannel: z.literal(true).optional().catch(undefined),
    missing: z.literal(true).optional().catch(undefined),
    dm: z.literal(true).optional().catch(undefined),
    // The app has chat:write.customize (manifest rev 5): posts carry the owner's name and picture.
    customize: z.boolean().catch(false)
  })
)
export type SlackMirrorStatus = z.infer<typeof SlackMirrorStatus>
