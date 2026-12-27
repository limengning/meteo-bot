import { useContext, useMemo, type ReactNode } from 'react'
import { NativeChatWebPeekBody } from './NativeChatWebLinkPeek'
import { NativeChatLinkPeekContext } from './native-chat-link-peek-context'
import { previewableWebUrl } from './native-chat-web-link-preview'

export function useUrlPeekBody(href: string | undefined): ReactNode {
  const peek = useContext(NativeChatLinkPeekContext)
  return useMemo(() => {
    const { webPreviews } = peek
    const webUrl = webPreviews ? previewableWebUrl(href) : null
    return webUrl ? (
      <NativeChatWebPeekBody
        key={webUrl}
        url={webUrl}
        runtimeEnvironmentId={webPreviews?.runtimeEnvironmentId ?? null}
      />
    ) : null
  }, [href, peek])
}
