import { describe, expect, it } from 'vitest'
import { DEFAULT_WORKSPACE_CARD_TEMPLATE } from './default-workspace-card'
import { WORKSPACE_CARD_ELEMENTS } from './card-element-registry'
import { compileCardTemplate } from './card-template-compiler'

describe('default workspace card template', () => {
  it('compiles against the live element registry', () => {
    // The template is JSON data, so tsc can't see prop drift from the registry; drift crashes the sidebar.
    expect(() =>
      compileCardTemplate(DEFAULT_WORKSPACE_CARD_TEMPLATE, WORKSPACE_CARD_ELEMENTS)
    ).not.toThrow()
  })
})
