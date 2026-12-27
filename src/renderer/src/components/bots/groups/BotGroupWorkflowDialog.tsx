// Edits the room's workflow text: sent with each member's first turn here, empty clears it.
import { useState } from 'react'
import { Button } from '@/components/ui/button'
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle
} from '@/components/ui/dialog'
import { Label } from '@/components/ui/label'
import { Textarea } from '@/components/ui/textarea'
import { useTranslate } from '@/i18n/use-translate'
import { toast } from 'sonner'
import { botErrorText } from '../core/bot-presentation'
import { callBotGroupRpc } from '@/lib/bot-group-rpc'
import { refreshBotGroups } from '@/lib/bot-group-list'
import { BOT_GROUP_WORKFLOW_MAX_LENGTH } from '#shared/bots/groups/bot-group-record-schema'
import type { BotGroup } from '#shared/bots/groups/bot-group'

export function BotGroupWorkflowDialog({
  group,
  onSaved,
  onClose
}: {
  group: BotGroup
  /** The saved group, so a room already on screen takes the new text and revision now. */
  onSaved?: (group: BotGroup) => void
  onClose: () => void
}): React.JSX.Element {
  const t = useTranslate()
  const [text, setText] = useState(group.workflow ?? '')
  const [saving, setSaving] = useState(false)
  const save = async () => {
    if (saving) {
      return
    }
    setSaving(true)
    try {
      const { group: saved } = await callBotGroupRpc<{ group: BotGroup }>(
        group,
        'bots.groups.update',
        { groupId: group.id, revision: group.revision, workflow: text }
      )
      await refreshBotGroups()
      onSaved?.(saved)
      onClose()
    } catch (error) {
      toast.error(botErrorText(error))
      setSaving(false)
    }
  }
  return (
    <Dialog
      open
      onOpenChange={(open) => {
        if (!open && !saving) {
          onClose()
        }
      }}
    >
      <DialogContent className="sm:max-w-2xl">
        <DialogHeader>
          <DialogTitle>{t('bots.groups.workflow.dialogTitle', 'Room workflow')}</DialogTitle>
          <DialogDescription>
            {t(
              'bots.groups.workflow.dialogDescription',
              'Sent to every member with its first turn in this room; later edits reach only members that join afterwards. Leave empty for none.'
            )}
          </DialogDescription>
        </DialogHeader>
        <Label htmlFor="bot-group-workflow" className="sr-only">
          {t('bots.groups.workflow.title', 'Workflow')}
        </Label>
        <Textarea
          id="bot-group-workflow"
          variant="code"
          value={text}
          rows={10}
          maxLength={BOT_GROUP_WORKFLOW_MAX_LENGTH}
          spellCheck={false}
          autoFocus
          placeholder={t(
            'bots.groups.workflow.placeholder',
            'How the members divide the work, hand off and reply…'
          )}
          onChange={(event) => setText(event.target.value)}
          className="min-h-40"
        />
        <DialogFooter>
          {group.workflow ? (
            <Button
              variant="ghost-destructive"
              size="sm"
              className="mr-auto"
              disabled={saving || text.trim() === ''}
              onClick={() => {
                setText('')
                void save()
              }}
            >
              {t('bots.groups.workflow.clear', 'Clear')}
            </Button>
          ) : null}
          <Button variant="ghost" size="sm" onClick={onClose} disabled={saving}>
            {t('bots.groups.cancel', 'Cancel')}
          </Button>
          <Button size="sm" onClick={() => void save()} disabled={saving}>
            {saving ? t('bots.groups.saving', 'Saving…') : t('bots.groups.save', 'Save')}
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  )
}
