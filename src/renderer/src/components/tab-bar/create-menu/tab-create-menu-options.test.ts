import { describe, expect, it } from 'vitest'
import {
  findMatchingTabCreateMenuOptions,
  type TabCreateMenuOption
} from './tab-create-menu-options'

function matchingIds(query: string, options: readonly TabCreateMenuOption[]): string[] {
  return findMatchingTabCreateMenuOptions(query, options).map((option) => option.id)
}

describe('findMatchingTabCreateMenuOptions', () => {
  it('matches a Turkish query typed with an uppercase dotted I', () => {
    const options: TabCreateMenuOption[] = [
      {
        id: 'new-browser',
        kind: 'new-browser',
        label: 'Yeni Tarayıcı',
        keywords: ['mobil', 'web']
      }
    ]
    expect(matchingIds('MOBİL', options)).toEqual(['new-browser'])
    expect(matchingIds('WEB', options)).toEqual(['new-browser'])
  })

  it('recomposes the marks left on a dotted i once its dot is dropped', () => {
    const options: TabCreateMenuOption[] = [
      { id: 'new-terminal', kind: 'new-terminal', label: 'Ki\u0307\u0301lo', keywords: [] }
    ]
    expect(matchingIds('k\u00edlo', options)).toEqual(['new-terminal'])
  })
})
