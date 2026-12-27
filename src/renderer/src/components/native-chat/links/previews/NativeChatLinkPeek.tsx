import { useContext, useRef, useState, type ReactNode } from 'react'
import { cn } from '@/lib/class-names'
import { HoverCard, HoverCardContent, HoverCardTrigger } from '@/components/ui/hover-card'
import { PreviewLink, PreviewLinkBinding, type PreviewAnchor } from './PreviewLink'
import { useUrlPeekBody } from './use-url-peek-body'
import { prefetchLinkPeek } from './link-hover-prefetch'
import { NativeChatLinkPeekContext } from './native-chat-link-peek-context'
import { CARD_OFFSET, WINDOW_MARGIN } from './link-peek-side'
import { useLinkPeekOpenDelay } from './use-link-peek-open-delay'
import { useLinkPeekSide } from './use-link-peek-side'
import {
  NativeChatImagePeekFigure,
  NativeChatImagePeekLoader,
  useNativeChatImageLinkFile,
  type NativeChatImageLinkFile,
  type NativeChatImagePeekPicture
} from './NativeChatImageFilePeek'

/** Hover or focus a link to preview it: what a web page says about itself, or an image file. */
export function NativeChatLinkPeek({
  href,
  side = 'top',
  imageShown = false,
  children
}: {
  href: string | undefined
  /** The linked image is already drawn in the message, so the card does not repeat it. */
  imageShown?: boolean
  /** Where the card opens; it flips when there is no room. 'left' means beside the link: left, else
   *  right, else below, whichever has room. */
  side?: 'top' | 'bottom' | 'left'
  children: ReactNode
}): ReactNode {
  const imageFile = useNativeChatImageLinkFile(imageShown ? undefined : href)
  const peek = useContext(NativeChatLinkPeekContext)
  const body = useUrlPeekBody(href)
  if (!body && !imageFile) {
    return children
  }
  return (
    <LinkPeekCard
      body={body}
      prefetch={() => prefetchLinkPeek(peek, href, { imageFile })}
      imageFile={imageFile}
      side={side}
    >
      {children}
    </LinkPeekCard>
  )
}

function LinkPeekCard({
  body,
  prefetch,
  imageFile,
  side,
  children
}: {
  body: ReactNode
  /** Starts loading the card before it opens; returns a cancel. */
  prefetch: () => () => void
  imageFile: NativeChatImageLinkFile | null
  side: 'top' | 'bottom' | 'left'
  children: ReactNode
}): ReactNode {
  // Keep Radix mounted after first use so it can finish closing and handle re-entry.
  const [mounted, setMounted] = useState(false)
  const [open, setOpen] = useState(false)
  const [picture, setPicture] = useState<NativeChatImagePeekPicture>()
  const trigger = useRef<PreviewAnchor>(null)
  const card = useRef<HTMLDivElement>(null)
  const { placed, place } = useLinkPeekSide(side, open, trigger)
  const { schedule: scheduleOpen, cancel: cancelPendingOpen } = useLinkPeekOpenDelay(
    prefetch,
    () => {
      place()
      setPicture(undefined)
      setMounted(true)
      setOpen(true)
    }
  )
  const close = () => {
    cancelPendingOpen()
    setOpen(false)
  }
  const dismiss = close
  // An image link has no card until its picture is ready.
  const content =
    imageFile && picture ? (
      <>
        <NativeChatImagePeekFigure picture={picture} />
        {body}
      </>
    ) : (
      body
    )
  // Leaving before there is a card to leave: Radix only closes what it has opened.
  const abandon = () => {
    cancelPendingOpen()
    if (!content) {
      setOpen(false)
    }
  }
  const handlers = {
    onPointerEnter: (event: React.PointerEvent) => {
      if (!open) {
        event.preventDefault()
        if (event.pointerType !== 'touch' && event.buttons === 0) {
          scheduleOpen()
        }
      }
    },
    onPointerLeave: abandon,
    onPointerDown: dismiss,
    onContextMenu: dismiss,
    onFocus: (event: React.FocusEvent) => {
      const keyboardFocus =
        event.target instanceof Element && event.target.matches(':focus-visible')
      if (!open || !keyboardFocus) {
        event.preventDefault()
      }
      if (!open && keyboardFocus) {
        scheduleOpen()
      }
    },
    onBlur: abandon
  }
  return (
    <>
      {/* A click opens the link (or its action popover); the peek must not sit on top of it. */}
      <PreviewLink
        target={trigger}
        initial={handlers}
        onClickCapture={dismiss}
        onAuxClickCapture={(event) => {
          if (event.button === 1) {
            dismiss()
          }
        }}
        onKeyDown={(event) => {
          if (event.key === 'Escape') {
            abandon()
          }
        }}
      >
        {children}
      </PreviewLink>
      {mounted ? (
        <HoverCard
          open={open && Boolean(content)}
          onOpenChange={(next) => {
            if (!next && open) {
              dismiss()
            }
          }}
          openDelay={0}
          closeDelay={120}
        >
          <HoverCardTrigger asChild {...handlers}>
            <PreviewLinkBinding target={trigger} />
          </HoverCardTrigger>
          {open && imageFile ? (
            <NativeChatImagePeekLoader
              file={imageFile}
              onLoad={setPicture}
              onUnavailable={() => {
                setPicture(undefined)
                // Left open with nothing to show, the card would come back unasked with the file.
                if (!body) {
                  setOpen(false)
                }
              }}
            />
          ) : null}
          {/* Leave a margin at the largest zoom and scroll anything that doesn't fit. */}
          <HoverCardContent
            ref={card}
            side={placed}
            align="start"
            sideOffset={CARD_OFFSET}
            collisionPadding={WINDOW_MARGIN}
            className={cn(
              'flex max-h-(--radix-hover-card-content-available-height) w-96 max-w-[calc(100vw-1rem)] flex-col',
              imageFile && 'w-fit max-w-[min(24rem,calc(100vw-1rem))]'
            )}
          >
            <div className={cn('scrollbar-sleek min-h-0 overflow-y-auto')}>{content}</div>
          </HoverCardContent>
        </HoverCard>
      ) : null}
    </>
  )
}
