import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { createApp, h, nextTick, ref } from 'vue'
import SeaLife from './SeaLife.vue'
import SkyLandscape from './SkyLandscape.vue'
import SkyLife from './SkyLife.vue'
import { RARE_EVENTS_BY_LANDSCAPE, type RareEventTrigger } from './debug'

const COLORS = ['#3c6882', '#264d68', '#153147'] as const

describe('Mar — Fases 1, 2 e 3', () => {
  beforeEach(() => {
    vi.useFakeTimers()
    if (!Element.prototype.animate) {
      Element.prototype.animate = (() => ({ onfinish: null, cancel: () => {} })) as unknown as typeof Element.prototype.animate
    }
  })

  afterEach(() => {
    vi.useRealTimers()
  })

  it('SkyLandscape: ondas do mar aceleram com vento forte e ganham cristas de espuma', () => {
    const mountSea = (wind: number) => {
      const el = document.createElement('div')
      const app = createApp({
        render: () =>
          h(SkyLandscape, {
            landscape: 'sea',
            colors: COLORS,
            night: 0,
            reflection: null,
            paused: false,
            width: 1440,
            height: 900,
            wind,
          }),
      })
      app.mount(el)
      return { el, app }
    }

    const calm = mountSea(0.05)
    const windy = mountSea(0.9)

    const calmDur = Number.parseFloat((calm.el.querySelector('.waves:not(.slow)') as HTMLElement).style.animationDuration)
    const windyDur = Number.parseFloat((windy.el.querySelector('.waves:not(.slow)') as HTMLElement).style.animationDuration)
    expect(windyDur).toBeLessThan(calmDur)
    expect(windy.el.querySelectorAll('.wave-foam').length).toBeGreaterThanOrEqual(2)

    // A terra do cabo tem cor própria (diferente da água colors[0]), falésia rochosa e espuma na linha d'água
    const capeFill = calm.el.querySelector('.sea-cape')?.getAttribute('fill')
    expect(capeFill).toBeTruthy()
    expect(capeFill).not.toBe(COLORS[0])
    expect(calm.el.querySelector('.cape-cliff')).not.toBeNull()
    expect(calm.el.querySelector('.cape-shore-foam')).not.toBeNull()

    calm.app.unmount()
    windy.app.unmount()
  })

  it('SeaLife back: desenha farol, casa do faroleiro, píer, ilhota e acende o farol de dia na neblina/tempestade', () => {
    const mountBack = (fog: number, storm: boolean, snowy = false) => {
      const el = document.createElement('div')
      const app = createApp({
        render: () =>
          h('svg', [
            h(SeaLife, {
              part: 'back',
              colors: COLORS,
              night: 0,
              moments: { day: true, dawn: false, dusk: false },
              season: snowy ? 'winter' : 'summer',
              wind: storm ? 0.85 : 0.2,
              snowy,
              fog,
              storm,
              width: 1440,
              paused: false,
            }),
          ]),
      })
      app.mount(el)
      return { el, app }
    }

    const clearDay = mountBack(0, false)
    expect(clearDay.el.querySelector('.sea-lighthouse')).not.toBeNull()
    expect(clearDay.el.querySelector('.keeper-house')).not.toBeNull()
    expect(clearDay.el.querySelector('.sea-pier')).not.toBeNull()
    expect(clearDay.el.querySelector('.sea-island')).not.toBeNull()
    expect(clearDay.el.querySelector('.beam')).toBeNull()
    clearDay.app.unmount()

    const foggyDay = mountBack(0.7, false)
    expect(foggyDay.el.querySelector('.beam')).not.toBeNull()
    foggyDay.app.unmount()

    const stormyDay = mountBack(0, true)
    expect(stormyDay.el.querySelector('.beam')).not.toBeNull()
    stormyDay.app.unmount()

    const winterSnow = mountBack(0, false, true)
    expect(winterSnow.el.querySelector('.sea-iceberg')).not.toBeNull()
    winterSnow.app.unmount()
  })

  it('SeaLife: reage a CPU (velocidade do farol) e Agentes (lampião do píer)', () => {
    const mountAgent = (cpu: number, agentState: 'idle' | 'waiting' | 'working') => {
      const el = document.createElement('div')
      const app = createApp({
        render: () =>
          h('svg', [
            h(SeaLife, {
              part: 'back',
              colors: COLORS,
              night: 0.9,
              moments: { day: false, dawn: false, dusk: false },
              season: 'summer',
              wind: 0.2,
              snowy: false,
              fog: 0,
              storm: false,
              width: 1440,
              paused: false,
              cpu,
              traffic: 0.8,
              agentState,
            }),
          ]),
      })
      app.mount(el)
      return { el, app }
    }

    const calm = mountAgent(10, 'idle')
    const busy = mountAgent(95, 'working')
    const waiting = mountAgent(20, 'waiting')

    const calmBeam = Number.parseFloat((calm.el.querySelector('.beam') as Element).getAttribute('data-rate') || '0')
    const busyBeam = Number.parseFloat((busy.el.querySelector('.beam') as Element).getAttribute('data-rate') || '0')
    expect(busyBeam).toBeGreaterThan(calmBeam)
    expect(busy.el.querySelector('.pier-lamp.working')).not.toBeNull()
    expect(waiting.el.querySelector('.pier-lamp.waiting')).not.toBeNull()

    calm.app.unmount()
    busy.app.unmount()
    waiting.app.unmount()
  })

  it('SeaLife mid e front: desenha bóia luminosa à noite e dispara eventos raros (golfinhos, navio, pesqueiro, submarino, navio fantasma e bioluminescência)', async () => {
    const rare = ref<RareEventTrigger | null>(null)
    const el = document.createElement('div')
    const app = createApp({
      render: () =>
        h('svg', [
          h(SeaLife, {
            part: 'back',
            colors: COLORS,
            night: 0.95,
            moments: { day: false, dawn: false, dusk: false },
            season: 'summer',
            wind: 0.2,
            snowy: false,
            fog: 0,
            storm: false,
            width: 1440,
            paused: false,
            rareEvent: rare.value,
          }),
          h(SeaLife, {
            part: 'mid',
            colors: COLORS,
            night: 0.95,
            moments: { day: false, dawn: false, dusk: false },
            season: 'summer',
            wind: 0.2,
            snowy: false,
            fog: 0,
            storm: false,
            width: 1440,
            paused: false,
            rareEvent: rare.value,
          }),
          h(SeaLife, {
            part: 'front',
            colors: COLORS,
            night: 0.95,
            moments: { day: false, dawn: false, dusk: false },
            season: 'summer',
            wind: 0.2,
            snowy: false,
            fog: 0,
            storm: false,
            width: 1440,
            paused: false,
            rareEvent: rare.value,
          }),
        ]),
    })
    app.mount(el)

    // Bóia luminosa sempre presente no mar e bioluminescência disponível no verão à noite
    expect(el.querySelector('.sea-buoy')).not.toBeNull()
    expect(el.querySelector('.buoy-light')).not.toBeNull()

    rare.value = { seq: 1, kind: 'ship' }
    await nextTick()
    expect(el.querySelector('.sea-ship')).not.toBeNull()

    rare.value = { seq: 2, kind: 'fisher' }
    await nextTick()
    expect(el.querySelector('.sea-fisher')).not.toBeNull()

    rare.value = { seq: 3, kind: 'dolphins' }
    await nextTick()
    expect(el.querySelector('.sea-dolphins')).not.toBeNull()

    rare.value = { seq: 4, kind: 'submarine' }
    await nextTick()
    expect(el.querySelector('.sea-submarine')).not.toBeNull()

    rare.value = { seq: 5, kind: 'ghostship' }
    await nextTick()
    expect(el.querySelector('.sea-ghostship')).not.toBeNull()

    rare.value = { seq: 6, kind: 'biolum' }
    await nextTick()
    expect(el.querySelectorAll('.sea-biolum .bio-spark').length).toBeGreaterThanOrEqual(8)

    app.unmount()
  })

  it('SkyLife e Debug: gaivotas voam no céu do mar e novos eventos constam no menu de debug', async () => {
    const rare = ref<RareEventTrigger | null>(null)
    const el = document.createElement('div')
    const app = createApp({
      render: () =>
        h(SkyLife, {
          landscape: 'sea',
          moments: { day: true, dawn: false, dusk: false },
          night: 0,
          season: 'summer',
          newYear: false,
          wet: false,
          hour: 14,
          width: 1440,
          height: 900,
          paused: false,
          rareEvent: rare.value,
        }),
    })
    app.mount(el)

    rare.value = { seq: 1, kind: 'seagulls' }
    await nextTick()
    expect(el.querySelector('.sea-gulls')).not.toBeNull()
    app.unmount()

    const seaIds = RARE_EVENTS_BY_LANDSCAPE.sea.map((e) => e.id)
    for (const id of ['whale', 'dolphins', 'boat', 'ship', 'fisher', 'seagulls', 'submarine', 'ghostship', 'biolum', 'iceberg'] as const) {
      expect(seaIds).toContain(id)
    }
  })
})
