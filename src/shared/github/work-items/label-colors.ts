const HEX_COLOR_RE = /^[0-9a-fA-F]{6}$/

export type GitHubLabelEntry = {
  name: string
  color?: string
}

export type GitHubLabelListItem = string | GitHubLabelEntry

/** Normalize a GitHub hex color to a bare 6-digit hex string; return undefined for empty or invalid values. */
export function normalizeGitHubLabelColor(color: unknown): string | undefined {
  if (typeof color !== 'string') {
    return undefined
  }
  const trimmed = color.trim()
  const hex = trimmed.startsWith('#') ? trimmed.slice(1) : trimmed
  return HEX_COLOR_RE.test(hex) ? hex : undefined
}

/** Assign a label color as an own data property so names like `__proto__` never mutate prototypes. */
export function setGitHubLabelColor(
  target: Record<string, string>,
  name: string,
  color: string
): void {
  Object.defineProperty(target, name, {
    value: color,
    enumerable: true,
    writable: true,
    configurable: true
  })
}

export function toGitHubLabelEntries(items: readonly GitHubLabelListItem[]): GitHubLabelEntry[] {
  const entries: GitHubLabelEntry[] = []
  for (const item of items) {
    if (typeof item === 'string') {
      if (item) {
        entries.push({ name: item })
      }
      continue
    }
    if (item && typeof item.name === 'string' && item.name) {
      const color = normalizeGitHubLabelColor(item.color)
      entries.push(color ? { name: item.name, color } : { name: item.name })
    }
  }
  return entries
}

export function splitGitHubLabelEntries(entries: readonly GitHubLabelEntry[]): {
  labels: string[]
  labelColors: Record<string, string>
} {
  const labels: string[] = []
  const labelColors: Record<string, string> = {}
  for (const entry of entries) {
    if (!entry.name) {
      continue
    }
    labels.push(entry.name)
    const color = normalizeGitHubLabelColor(entry.color)
    if (color) {
      setGitHubLabelColor(labelColors, entry.name, color)
    }
  }
  return { labels, labelColors }
}

export function normalizeGitHubLabelList(items: readonly GitHubLabelListItem[]): {
  labels: string[]
  labelColors: Record<string, string>
} {
  return splitGitHubLabelEntries(toGitHubLabelEntries(items))
}
