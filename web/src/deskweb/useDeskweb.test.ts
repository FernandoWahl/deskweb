import { afterEach, describe, expect, it } from 'vitest'
import { createDeskweb } from './useDeskweb'
import { installMock, mockSnapshot } from './mock'
import type { DeskwebAPI } from './types'
import full from '../../../contract/fixtures/context-full.json'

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

  it('repassa à página todos os campos do contrato', () => {
    // `accounts` fica só em window.deskweb: quem usa são os cliques dos widgets, não a página.
    const { accounts: _, ...expected } = full
    window.deskweb = { ...full, version: '1', system: {} } as unknown as DeskwebAPI
    const state = createDeskweb(window)
    expect(state.context.value).toEqual(expected)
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

  it('repassa agenda e lembretes aos widgets', () => {
    const stopMock = installMock(window, 60_000)
    const calendar = { access: 'granted' as const, events: [{ id: 'e1', title: 'Daily', start: 1, end: 2, allDay: false, busy: true, calendar: 'Trabalho' }] }
    const reminders = { access: 'denied' as const }
    window.deskweb = { ...window.deskweb!, calendar, reminders }
    const state = createDeskweb(window)
    expect(state.context.value?.calendar).toEqual(calendar)
    expect(state.context.value?.reminders).toEqual(reminders)

    window.dispatchEvent(new CustomEvent('deskweb:change', { detail: { ...window.deskweb!, calendar: null, reminders: null } }))
    expect(state.context.value?.calendar).toBeNull()
    expect(state.context.value?.reminders).toBeNull()
    state.stop()
    stopMock()
  })

  it('repassa o que está tocando aos widgets', () => {
    const stopMock = installMock(window, 60_000)
    const nowPlaying = { title: 'Canção', artist: 'Banda', kind: 'music' as const, playing: true, rate: 1, duration: 200, elapsed: 10, elapsedAt: 1 }
    window.deskweb = { ...window.deskweb!, nowPlaying }
    const state = createDeskweb(window)
    expect(state.context.value?.nowPlaying).toEqual(nowPlaying)

    window.dispatchEvent(new CustomEvent('deskweb:change', { detail: { ...window.deskweb!, nowPlaying: null } }))
    expect(state.context.value?.nowPlaying).toBeNull()
    state.stop()
    stopMock()
  })
})
