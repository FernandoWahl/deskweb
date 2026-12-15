import { describe, expect, it } from 'vitest'
import { createApp, h, nextTick } from 'vue'
import AuroraSky from './AuroraSky.vue'
import { auroraIntensity, auroraVisibility, nextAuroraDelay } from './aurora'

describe('aurora boreal', () => {
  it('só aparece com a noite fechada e o céu limpo; chamada no debug, aparece já no crepúsculo', () => {
    expect(auroraVisibility(0, 0, false)).toBe(0)
    expect(auroraVisibility(0.5, 0, false)).toBe(0)
    expect(auroraVisibility(1, 0, false)).toBe(1)
    expect(auroraVisibility(1, 0.9, false)).toBe(0)
    expect(auroraVisibility(0.3, 0, true)).toBe(0.75)
  })

  it('a Rede deixa as cortinas mais vivas', () => {
    expect(auroraIntensity(0)).toBeCloseTo(0.55)
    expect(auroraIntensity(1)).toBeCloseTo(1)
    expect(auroraIntensity(5)).toBeCloseTo(1)
  })

  it('é rara, vem mais no inverno e quase seguida com `often`', () => {
    const mid = () => 0.5
    expect(nextAuroraDelay(false, 'summer', false, mid)).toBe(600)
    expect(nextAuroraDelay(false, 'winter', false, mid)).toBe(360)
    expect(nextAuroraDelay(false, 'summer', true, mid)).toBe(6)
  })

  it('desenha as cortinas só enquanto tem aurora', async () => {
    const el = document.createElement('div')
    const app = createApp({ render: () => h(AuroraSky, { level: 0, seed: 1, paused: false }) })
    app.mount(el)
    expect(el.querySelector('.aurora')).toBeNull()
    app.unmount()

    const on = createApp({ render: () => h(AuroraSky, { level: 0.9, seed: 1, paused: false }) })
    on.mount(el)
    await nextTick()
    expect(el.querySelectorAll('.aurora .curtain')).toHaveLength(3)
    expect(el.querySelectorAll('.aurora rect').length).toBeGreaterThan(100)
    on.unmount()
  })
})
