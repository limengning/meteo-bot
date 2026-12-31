import type { MarketPublicationError } from '#shared/market/market-publication'
import type { Translate } from '@/i18n/use-translate'

export function marketPublicationError(t: Translate, code: MarketPublicationError): string {
  switch (code) {
    case 'invalid_form':
      return t('market.publish.errors.invalid_form', 'Check the publication fields and try again.')
    case 'invalid_zip':
      return t('market.publish.errors.invalid_zip', 'Choose a readable ZIP skill package.')
    case 'package_too_large':
      return t('market.publish.errors.package_too_large', 'This ZIP exceeds the upload limit.')
    case 'invalid_skill_manifest':
      return t(
        'market.publish.errors.invalid_skill_manifest',
        'The ZIP must include one valid SKILL.md. Set its name to 1–64 lowercase letters, numbers, or hyphens, starting with a letter or number.'
      )
    case 'invalid_name':
      return t(
        'market.publish.errors.invalid_name',
        'Start with a letter or number, then use letters, numbers, periods, hyphens, or underscores.'
      )
    case 'invalid_version':
      return t(
        'market.publish.errors.invalid_version',
        'Use a version like 1.0.0: up to 32 letters, numbers, periods, hyphens, underscores, or plus signs, starting with a letter or number.'
      )
    case 'invalid_endpoint':
      return t(
        'market.publish.errors.invalid_endpoint',
        'Enter a public HTTPS MCP URL without credentials, query parameters, or a fragment.'
      )
    case 'name_taken':
      return t(
        'market.publish.errors.name_taken',
        'This name is taken. Only the original publisher can update it.'
      )
    case 'publish_in_progress':
      return t(
        'market.publish.errors.publish_in_progress',
        'This item is already being published. Check the developer console for the result.'
      )
    case 'too_many_requests':
      return t(
        'market.publish.errors.too_many_requests',
        'Too many publication attempts. Try again later.'
      )
    case 'market_initializing':
      return t(
        'market.publish.errors.market_initializing',
        'The marketplace is starting up. Try again later.'
      )
    case 'publish_unconfirmed':
      return t(
        'market.publish.errors.publish_unconfirmed',
        'The publication result is unknown. Check the developer console before submitting again.'
      )
    case 'unavailable':
      return t(
        'market.publish.errors.unavailable',
        'Publishing is not available for this account service or marketplace.'
      )
    case 'sign_in_required':
      return t('market.publish.signInHint', 'Sign in with your imeteo website account to publish.')
    case 'account_changed':
      return t(
        'market.publish.errors.account_changed',
        'Your sign-in changed before submission. Confirm the publishing account and try again.'
      )
    case 'request_failed':
      return t(
        'market.publish.errors.request_failed',
        'Could not reach the account service. Try again.'
      )
  }
}
