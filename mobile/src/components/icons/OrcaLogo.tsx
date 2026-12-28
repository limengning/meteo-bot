import Svg, { Path } from 'react-native-svg'
import { useMobileColors } from '../../theme/use-mobile-color-scheme'

type Props = {
  size?: number
  color?: string
}

const CLOUD_PATH =
  'M 39 134 a 46 46 0 1 1 92 0 a 46 46 0 1 1 -92 0 Z M 86 98 a 78 78 0 1 1 156 0 a 78 78 0 1 1 -156 0 Z M 193 134 a 44 44 0 1 1 88 0 a 44 44 0 1 1 -88 0 Z M 115 110 H 207 A 30 30 0 0 1 237 140 V 148 A 30 30 0 0 1 207 178 H 115 A 30 30 0 0 1 85 148 V 140 A 30 30 0 0 1 115 110 Z'

export function OrcaLogo({ size = 24, color: colorProp }: Props) {
  const colors = useMobileColors()
  const color = colorProp ?? colors.textPrimary
  const aspectRatio = 320 / 200
  const width = size * aspectRatio
  return (
    <Svg width={width} height={size} viewBox="0 0 320 200">
      <Path fill={color} d={CLOUD_PATH} />
    </Svg>
  )
}
