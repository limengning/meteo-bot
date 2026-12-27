import { translate } from '@/i18n/i18n'
import type { Translate } from '@/i18n/use-translate'
import type {
  McpConfigInspection,
  McpServerSummary
} from '../../../../../../shared/mcp/configuration/mcp-config'

export function formatMcpConfigError(
  config: Pick<McpConfigInspection, 'error' | 'errorCode' | 'errorDetail'>,
  t: Translate = translate
): string | undefined {
  switch (config.errorCode) {
    case 'config-too-large':
      return t(
        'settings.mcp.errors.configTooLarge',
        'Connector config exceeds the inspection size limit.'
      )
    case 'invalid-json':
      return config.errorDetail || t('settings.mcp.invalidJson', 'Invalid JSON')
    case 'collection-too-large':
      return t(
        'settings.mcp.errors.collectionTooLarge',
        'Connector collection exceeds the inspection limits.'
      )
    case undefined:
      break
  }
  return config.error
}

export function formatMcpServerIssue(
  server: Pick<McpServerSummary, 'issue' | 'issueCode'>,
  t: Translate = translate
): string | undefined {
  switch (server.issueCode) {
    case 'entry-not-object':
      return t('settings.mcp.errors.entryNotObject', 'Server entry must be an object.')
    case 'command-too-long':
      return t(
        'settings.mcp.errors.commandTooLong',
        'Command exceeds the connector inspection field limit.'
      )
    case 'url-too-long':
      return t(
        'settings.mcp.errors.urlTooLong',
        'URL exceeds the connector inspection field limit.'
      )
    case 'env-too-large':
      return t(
        'settings.mcp.errors.envTooLarge',
        'Environment exceeds the connector inspection field limits.'
      )
    case 'missing-command-or-url':
      return t('settings.mcp.errors.missingCommandOrUrl', 'Missing command or URL.')
    case 'missing-url':
      return t('settings.mcp.errors.missingUrl', 'Missing URL.')
    case 'missing-command':
      return t('settings.mcp.errors.missingCommand', 'Missing command.')
    case undefined:
      break
  }
  return server.issue
}
