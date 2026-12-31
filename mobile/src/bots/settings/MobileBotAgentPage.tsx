import { useState, type ReactNode } from 'react'
import { RotateCcw } from 'lucide-react-native'
import {
  botLaunchFromChoices,
  botLaunchWithPicks,
  type BotLaunch
} from '../../../../src/shared/bots/chats/bot-launch'
import { modelPickerSections } from '../../../../src/shared/agent-session/options/model-catalog/legacy-agent-models'
import { SheetHeader } from '../../components/nav-bar/SheetHeader'
import { ListGroup, ListRow } from '../../components/list/ListGroup'
import {
  CheckRow,
  ChoiceRows,
  DrillRow
} from '../../host-screen/workspace-options/workspace-option-rows'
import { useBackClaim } from '../../navigation/use-back-claim'
import { useMobileTranslation } from '../../i18n/use-mobile-translation'
import { SettingsSection } from '../../settings/settings-screen-frame'
import { useMobileColors } from '../../theme/use-mobile-color-scheme'
import type { RpcClient } from '../../transport/rpc/rpc-client-contract'
import type { SheetBot } from '../core/bot-sheet-operations'
import { useBotModelChoices } from './use-bot-model-choices'
import { PushLevels } from '../../components/bottom-drawer/BottomDrawer'

export function MobileBotAgentPage(props: {
  bot: SheetBot
  client: RpcClient | null
  disabled: boolean
  online: boolean
  banner: ReactNode
  onBack: { label: string; onPress: () => void }
  /** Saves its model and options; null goes back to the chat defaults. */
  onLaunch: (launch: BotLaunch | null) => void
}) {
  const colors = useMobileColors()
  const t = useMobileTranslation()
  const { bot } = props
  const [picking, setPicking] = useState<'model' | 'effort' | null>(null)
  const [legacyToggled, setLegacyToggled] = useState<boolean | null>(null)
  const modelChoices = useBotModelChoices(props.client, props.online, bot)
  const closePicking = () => {
    setPicking(null)
    setLegacyToggled(null)
  }
  useBackClaim(
    picking
      ? () => {
          closePicking()
          return true
        }
      : null
  )
  const { model, modelId, effort } = modelChoices ?? {}
  const selectedModelId = model?.id ?? modelId ?? ''
  const currentModelIsLegacy = Boolean(
    modelChoices?.models.some((choice) => choice.id === selectedModelId && choice.isLegacy)
  )
  const legacyExpanded = legacyToggled ?? currentModelIsLegacy
  const pick = (optionId: 'model' | 'effort', value: string) => {
    closePicking()
    const pickedModel = optionId === 'model' ? value : modelId
    // With no model known, an effort is kept on its own rather than adopting a model.
    const launch = pickedModel
      ? botLaunchWithPicks(bot.agent, bot.launch, [{ modelId: pickedModel, optionId, value }])
      : botLaunchFromChoices({ options: { ...bot.launch?.options, [optionId]: value } })
    if (launch && JSON.stringify(launch) !== JSON.stringify(bot.launch)) {
      props.onLaunch(launch)
    }
  }
  // A model or effort list slides in over the agent's page.
  const levelNode = (): ReactNode => {
    if (picking && modelChoices) {
      return (
        <>
          <SheetHeader
            title={
              picking === 'model'
                ? t('bots.settings.model', 'Model')
                : t('bots.settings.effort', 'Effort')
            }
            onBack={{
              label: t('bots.settings.backToModel', 'Back to Model'),
              onPress: closePicking
            }}
          />
          {props.banner}
          {picking === 'model' ? (
            (() => {
              const sections = modelPickerSections({
                models: modelChoices.models,
                current: selectedModelId || undefined,
                expanded: legacyExpanded
              })
              const renderModel = (choice: (typeof sections.rows)[number]) => (
                <CheckRow
                  key={choice.id}
                  label={choice.label}
                  detail={choice.description}
                  radio
                  checked={choice.id === selectedModelId}
                  disabled={props.disabled}
                  onPress={() => pick('model', choice.id)}
                />
              )
              return (
                <ListGroup>
                  {sections.rows.map(renderModel)}
                  {(sections.legacy?.rows ?? []).map(renderModel)}
                  {sections.legacy ? (
                    <ListRow
                      key="more-models"
                      title={
                        legacyExpanded
                          ? t('chat.sessionOptionRows.fewerModels', 'Fewer models')
                          : t('chat.sessionOptionRows.moreModels', 'More models')
                      }
                      onPress={() => setLegacyToggled(!legacyExpanded)}
                    />
                  ) : null}
                </ListGroup>
              )
            })()
          ) : effort ? (
            <ChoiceRows
              choices={effort.option.kind.choices.map((choice) => ({
                id: choice.value,
                label: choice.label
              }))}
              selected={effort.value}
              disabled={props.disabled}
              onSelect={(value) => pick('effort', value)}
            />
          ) : null}
        </>
      )
    }
    return (
      <>
        <SheetHeader title={t('bots.settings.model', 'Model')} onBack={props.onBack} />
        {props.banner}
        {modelChoices && modelChoices.models.length > 0 ? (
          <SettingsSection
            first
            footer={
              bot.launch
                ? undefined
                : t('bots.settings.usingChatDefault', 'Using your chat default.')
            }
          >
            <DrillRow
              label={t('bots.settings.model', 'Model')}
              value={model?.label ?? modelId ?? t('bots.settings.modelDefault', 'Default')}
              disabled={props.disabled}
              onPress={() => setPicking('model')}
            />
            {effort ? (
              <DrillRow
                label={t('bots.settings.effort', 'Effort')}
                value={
                  effort.option.kind.choices.find((choice) => choice.value === effort.value)
                    ?.label ?? effort.value
                }
                disabled={props.disabled}
                onPress={() => setPicking('effort')}
              />
            ) : null}
          </SettingsSection>
        ) : null}
        {bot.launch ? (
          <SettingsSection>
            <ListRow
              leading={<RotateCcw size={18} color={colors.textPrimary} />}
              title={t('bots.settings.useChatDefaults', 'Use chat defaults')}
              disabled={props.disabled}
              onPress={() => props.onLaunch(null)}
            />
          </SettingsSection>
        ) : null}
      </>
    )
  }
  return (
    <PushLevels
      level={picking && modelChoices ? picking : 'default'}
      depth={picking && modelChoices ? 1 : 0}
    >
      {levelNode()}
    </PushLevels>
  )
}
