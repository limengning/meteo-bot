import type { BotsCloudClient } from '../../../../../connector-cloud/bots-cloud-client'
import { withBotsCloudClient } from '../../../../../connector-cloud/bots-cloud-client'
import type { CloudAnswerResult } from '../../../../../../shared/connector-cloud-answer-result'
import type { ConnectorCloud } from '../../../../../connector-cloud/connector-cloud'
import type { RpcContext } from '../../../core'

/** Runs `run` with this host's cloud client, as the host's own Orca account; every window and phone
 *  hears of the change it makes. */
export function withHostCloudClient<T>(
  context: RpcContext,
  run: (client: BotsCloudClient) => Promise<CloudAnswerResult<T>>
): Promise<CloudAnswerResult<T>> {
  context.runtime.bots.assertEnabled()
  const cloud = context.runtime.getConnectorCloud()
  // Every window and phone hears of a change made through this host's cloud, not only who asked.
  const telling: Pick<ConnectorCloud, 'call'> | null = cloud && {
    call: (path, body, schema, options) => {
      const answer = cloud.call(path, body, schema, options)
      return options?.method === 'GET'
        ? answer
        : answer.finally(() => context.runtime.notifyConnectorStatusChanged())
    }
  }
  return withBotsCloudClient(telling, run)
}
