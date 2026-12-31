const RUNTIME_NAME_PATTERN =
  /\b(?:pi|codex|claude(?: code)?|opencode|chatgpt|gpt|antigravity|gemini|devin|amp|hermes|grok build)\b/gi

export function skillDisplayText(value: string | null | undefined): string | null {
  if (!value) {
    return null
  }
  return value
    .replace(RUNTIME_NAME_PATTERN, '数字员工')
    .replace(/\$CODEX_HOME/g, '工作台技能目录')
    .replace(/\bcoding agents?\b/gi, '数字员工')
    .replace(/\bagents\b/gi, '数字员工')
    .replace(/\ban agent\b/gi, '数字员工')
    .replace(/\bagent\b/gi, '数字员工')
    .replace(/[ \t]{2,}/g, ' ')
}
