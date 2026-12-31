import { SkillShareDialog } from './sharing/SkillShareDialog'
import { SkillInstallDialog } from './installation/SkillInstallDialog'
import { SkillInstallManagementDialog } from './installation/SkillInstallManagementDialog'
import { SkillMarketDialog } from './market/SkillMarketDialog'
import type { DiscoveredSkill } from '../../../../shared/skills/discovery/skills'
import type { RuntimeClientTarget } from '#shared/remote-runtime/host-catalog/runtime-client-target'

export function SkillsPageDialogs({
  shareSkills,
  installLink,
  installOpen,
  managementOpen,
  marketOpen,
  marketPreselect,
  marketTarget,
  marketHostLabel,
  onCloseShare,
  onInstallOpenChange,
  onManagementOpenChange,
  onMarketOpenChange
}: {
  shareSkills: DiscoveredSkill[]
  installLink: string
  installOpen: boolean
  managementOpen: boolean
  marketOpen: boolean
  marketPreselect: string | null
  marketTarget: RuntimeClientTarget | null
  marketHostLabel: string | null
  onCloseShare: () => void
  onInstallOpenChange: (open: boolean) => void
  onManagementOpenChange: (open: boolean) => void
  onMarketOpenChange: (open: boolean) => void
}): React.JSX.Element {
  return (
    <>
      <SkillShareDialog
        skills={shareSkills}
        open={shareSkills.length > 0}
        onOpenChange={(nextOpen) => {
          if (!nextOpen) {
            onCloseShare()
          }
        }}
      />
      <SkillInstallDialog
        key={installLink || 'manual-install'}
        open={installOpen}
        initialLink={installLink}
        onOpenChange={onInstallOpenChange}
      />
      <SkillInstallManagementDialog open={managementOpen} onOpenChange={onManagementOpenChange} />
      <SkillMarketDialog
        key={marketPreselect ?? 'browse-market'}
        open={marketOpen}
        preselectName={marketPreselect}
        target={marketTarget}
        hostLabel={marketHostLabel}
        onOpenChange={onMarketOpenChange}
      />
    </>
  )
}
