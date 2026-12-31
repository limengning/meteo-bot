import { useCallback, useRef, useState } from 'react'
import { Check, Copy, Share2 } from 'lucide-react'
import { toast } from 'sonner'
import { Button } from '../ui/button'
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogTrigger } from '../ui/dialog'
import { Tooltip, TooltipContent, TooltipProvider, TooltipTrigger } from '../ui/tooltip'
import { ShareUsageCard, type ShareUsageCardProps } from './ShareUsageCard'
import { useTranslate } from '@/i18n/use-translate'

type ShareUsageButtonProps = ShareUsageCardProps

async function captureCardImageToClipboard(
  getCardNode: () => HTMLDivElement | null
): Promise<'copied' | 'unmounted' | 'failed'> {
  try {
    const { toPng } = await import('html-to-image')
    const cardNode = getCardNode()
    if (!cardNode) {
      return 'unmounted'
    }
    const dataUrl = await toPng(cardNode, {
      pixelRatio: 2,
      backgroundColor: undefined
    })
    await window.api.ui.writeClipboardImage(dataUrl)
    return 'copied'
  } catch {
    return 'failed'
  }
}

export function ShareUsageButton(props: ShareUsageButtonProps): React.JSX.Element {
  const t = useTranslate()
  const cardRef = useRef<HTMLDivElement>(null)
  const [copied, setCopied] = useState(false)
  const [capturing, setCapturing] = useState(false)
  const copiedResetTimerRef = useRef<number | null>(null)
  // Capture/clipboard IPC may finish after unmount; guard later state writes and reset timers.
  const isMountedRef = useRef(false)

  const clearCopiedResetTimer = useCallback((): void => {
    if (copiedResetTimerRef.current !== null) {
      window.clearTimeout(copiedResetTimerRef.current)
      copiedResetTimerRef.current = null
    }
  }, [])

  const setShareButtonRef = useCallback(
    (node: HTMLButtonElement | null) => {
      isMountedRef.current = node !== null
      if (node === null) {
        clearCopiedResetTimer()
      }
    },
    [clearCopiedResetTimer]
  )

  const captureToClipboard = useCallback(async (): Promise<boolean> => {
    if (!cardRef.current || capturing) {
      return false
    }
    setCapturing(true)
    const outcome = await captureCardImageToClipboard(() => cardRef.current)
    if (isMountedRef.current) {
      setCapturing(false)
      if (outcome === 'failed') {
        toast.error(t('components.native-chat.composerWorkspace.copyFailed', 'Failed to copy'))
      }
    }
    return outcome === 'copied'
  }, [capturing, t])

  const handleCopy = useCallback(async () => {
    const ok = await captureToClipboard()
    if (ok && isMountedRef.current) {
      clearCopiedResetTimer()
      setCopied(true)
      copiedResetTimerRef.current = window.setTimeout(() => {
        copiedResetTimerRef.current = null
        setCopied(false)
      }, 2000)
    }
  }, [captureToClipboard, clearCopiedResetTimer])

  return (
    <Dialog>
      <TooltipProvider>
        <Tooltip>
          <TooltipTrigger asChild>
            <DialogTrigger asChild>
              <Button
                ref={setShareButtonRef}
                variant="ghost"
                size="icon-xs"
                aria-label={t('auto.components.stats.ShareUsageButton.bce08eccb9', 'Share usage')}
              >
                <Share2 className="size-3.5" />
              </Button>
            </DialogTrigger>
          </TooltipTrigger>
          <TooltipContent side="bottom" sideOffset={6}>
            {t('auto.components.stats.ShareUsageButton.cecefa7c32', 'Share')}
          </TooltipContent>
        </Tooltip>
      </TooltipProvider>
      <DialogContent className="max-w-fit" showCloseButton>
        <DialogHeader>
          <DialogTitle>
            {t('auto.components.stats.ShareUsageButton.bce08eccb9', 'Share usage')}
          </DialogTitle>
        </DialogHeader>
        <div className="flex flex-col items-center gap-3 py-2">
          <ShareUsageCard ref={cardRef} {...props} />
          <div className="flex w-full max-w-[480px] gap-2">
            <Button onClick={() => void handleCopy()} disabled={capturing} className="flex-1">
              {copied ? (
                <>
                  <Check className="mr-2 size-4" />
                  {t('auto.components.stats.ShareUsageButton.bd82c76a70', 'Copied')}
                </>
              ) : (
                <>
                  <Copy className="mr-2 size-4" />
                  {t('auto.components.stats.ShareUsageButton.b295c1c75d', 'Copy image')}
                </>
              )}
            </Button>
          </div>
        </div>
      </DialogContent>
    </Dialog>
  )
}
