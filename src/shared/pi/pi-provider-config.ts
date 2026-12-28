// Built-in Pi runs the DeepSeek provider (OpenAI-compatible, api.deepseek.com); pi-ai 1.12.0 pins
// that base URL and offers exactly these models, so provider config here is key + default model.

export const PI_DEEPSEEK_MODELS = ['deepseek-flash', 'deepseek-v4-pro'] as const

export type PiDeepseekModel = (typeof PI_DEEPSEEK_MODELS)[number]

export const PI_DEFAULT_DEEPSEEK_MODEL: PiDeepseekModel = 'deepseek-flash'

export function normalizePiDeepseekModel(value: unknown): PiDeepseekModel | null {
  return PI_DEEPSEEK_MODELS.find((model) => model === value) ?? null
}

export function piDeepseekModelArg(model: PiDeepseekModel): string {
  return `deepseek/${model}`
}
