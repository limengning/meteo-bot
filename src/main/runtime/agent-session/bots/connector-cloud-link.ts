import type { ConnectorCloud } from '../../../connector-cloud/connector-cloud'
import type { RuntimeCommands } from '../../construction/runtime-commands-contract'

/** This host's link to the Orca Cloud connector, which automations ask what they may use. */
export class ConnectorCloudLink {
  private cloud: ConnectorCloud | null = null

  constructor(private readonly automation: () => RuntimeCommands['automation']) {}

  current(): ConnectorCloud | null {
    return this.cloud
  }

  connect(cloud: ConnectorCloud | null): void {
    this.cloud = cloud
    this.automation().takesThreadReplies = () => cloud?.takesThreadReplies() ?? false
  }
}
