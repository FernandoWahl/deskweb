import { afterEach, describe, expect, it } from 'vitest'
import { createDeskweb } from './useDeskweb'
import { installMock, mockSnapshot } from './mock'
import type { DeskwebAPI } from './types'

describe('createDeskweb', () => {
  afterEach(() => {
    delete window.deskweb
  })

  it('fora do DeskWeb fica vazio', () => {
    const state = createDeskweb(window)
    expect(state.context.value).toBeNull()
    expect(state.system.value).toEqual({})
    expect(state.version.value).toBeNull()
    state.stop()
  })

  it('lê o estado inicial e reage aos eventos', () => {
    const stopMock = installMock(window, 60_000)
    const state = createDeskweb(window)
    expect(state.context.value?.screen.name).toBe('Navegador')
    expect(state.system.value.cpu?.count).toBe(10)

    const next = { ...mockSnapshot(), gpu: { usage: 99 } }
    window.dispatchEvent(new CustomEvent('deskweb:system', { detail: next }))
    expect(state.system.value.gpu?.usage).toBe(99)

    const changed: DeskwebAPI = { ...window.deskweb!, interactive: false, space: { index: 2, count: 3, fullscreen: false } }
    window.dispatchEvent(new CustomEvent('deskweb:change', { detail: changed }))
    expect(state.context.value?.interactive).toBe(false)
    expect(state.context.value?.space?.index).toBe(2)

    state.stop()
    window.dispatchEvent(new CustomEvent('deskweb:system', { detail: {} }))
    expect(state.system.value.gpu?.usage).toBe(99)
    stopMock()
  })
})
