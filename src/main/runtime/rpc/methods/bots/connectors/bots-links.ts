// `bots.links.*`: the host account's linked people, as its own Orca account.
import { BotLinkedAccount } from '../../../../../../shared/rpc-contract/bots-connector-setup-params'
import { defineMethod } from '../../../core'
import { requireTeamSharing } from '../access/caller-gates'
import { withHostCloudClient } from './host-cloud-client'

export const BOT_LINKS_LIST = defineMethod({
  name: 'bots.links.list',
  permission: 'accounts-admin',
  share: 'not-shared',
  callers: { phone: 'refused', teammate: 'refused' },
  params: null,
  handler: async (_params, context) => {
    requireTeamSharing()
    return withHostCloudClient(context, (client) => client.links.list())
  }
})

export const BOT_LINKS_UNLINK = defineMethod({
  name: 'bots.links.unlink',
  permission: 'accounts-admin',
  share: 'not-shared',
  callers: { phone: 'refused', teammate: 'refused' },
  params: BotLinkedAccount,
  handler: async (link, context) => {
    requireTeamSharing()
    return withHostCloudClient(context, (client) => client.links.unlink(link))
  }
})

export const BOT_LINKS_METHODS = [BOT_LINKS_LIST, BOT_LINKS_UNLINK]
