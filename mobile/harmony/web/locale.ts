export const chinese = navigator.language.startsWith('zh')

export const textForLocale = (zh: string, en: string) => (chinese ? zh : en)
