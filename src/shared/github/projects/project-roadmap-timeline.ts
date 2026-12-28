/** Map the viewer's local calendar date onto the UTC-midnight day coordinates GitHub dates use. */
export function localTodayAsUtcMidnightMs(): number {
  const now = new Date()
  return Date.UTC(now.getFullYear(), now.getMonth(), now.getDate())
}
