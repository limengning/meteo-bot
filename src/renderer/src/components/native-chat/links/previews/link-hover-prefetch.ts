import { afterHoverRest } from '@/lib/hover-prefetch-rest'
import {
  loadNativeChatImageLinkFile,
  type NativeChatImageLinkFile
} from './NativeChatImageFilePeek'
import type { NativeChatLinkPeek } from './native-chat-link-peek-context'
import { loadWebLinkPreview, previewableWebUrl } from './native-chat-web-link-preview'

/** Starts loading what a link's card will show, before it opens. Returns a cancel. */
export function prefetchLinkPeek(
  peek: NativeChatLinkPeek,
  href: string | undefined,
  { imageFile }: { imageFile?: NativeChatImageLinkFile | null } = {}
): () => void {
  if (imageFile) {
    return afterHoverRest(() => void loadNativeChatImageLinkFile(imageFile).catch(() => null))
  }
  const { webPreviews } = peek
  const url = webPreviews ? previewableWebUrl(href) : null
  return webPreviews && url
    ? // Resting first: a passing pointer must not fetch arbitrary pages.
      afterHoverRest(
        () => void loadWebLinkPreview(url, webPreviews.runtimeEnvironmentId).catch(() => null)
      )
    : () => {}
}
