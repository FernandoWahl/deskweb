import { describe, expect, it } from 'vitest'
import { createApp, h, nextTick, ref } from 'vue'
import StationLife from './StationLife.vue'
import type { RareEventTrigger } from './debug'
import type { CityAgentState, Season } from './life'

const DAY = { dawn: false, day: true, dusk: false, night: false }
const COLORS = ['#3a4864', '#26324a', '#161f32'] as const

function mountStation(
  part: 'back' | 'mid' | 'front',
  opts: {
    night?: number
    season?: Season
    cpu?: number | null
    agentState?: CityAgentState
  } = {},
) {
  const cpu = ref<number | null>(opts.cpu ?? null)
  const agentState = ref<CityAgentState>(opts.agentState ?? 'idle')
  const rareEvent = ref<RareEventTrigger | null>(null)
  const bulletSignal = ref(0)
  const metroSignal = ref(0)
  const freightSignal = ref(0)
  const el = document.createElement('div')
  const app = createApp({
    render: () =>
      h('svg', { viewBox: '0 0 1440 340' }, [
        h(StationLife, {
          part,
          colors: COLORS,
          night: opts.night ?? 0.8,
          moments: DAY,
          season: opts.season ?? 'spring',
          wind: 0.2,
          snowy: false,
          width: 1440,
          paused: false,
          cpu: cpu.value,
          traffic: 0.4,
          agentState: agentState.value,
          rareEvent: rareEvent.value,
          bulletSignal: bulletSignal.value,
          metroSignal: metroSignal.value,
          freightSignal: freightSignal.value,
        }),
      ]),
  })
  app.mount(el)
  return { el, cpu, agentState, rareEvent, bulletSignal, metroSignal, freightSignal, unmount: () => app.unmount() }
}

describe('Estação Central (StationLife)', () => {
  it('renderiza viaduto alto, acende janelas com CPU e dispara Trem-Bala ao clicar', async () => {
    const { el, cpu, bulletSignal, unmount } = mountStation('back', { cpu: 10 })

    expect(el.querySelector('.bullet-viaduct')).not.toBeNull()
    const lowWins = el.querySelectorAll('.station-back-windows rect').length

    cpu.value = 95
    await nextTick()
    expect(el.querySelectorAll('.station-back-windows rect').length).toBeGreaterThan(lowWins)

    expect(el.querySelector('.bullet-train')).toBeNull()
    bulletSignal.value++
    await nextTick()
    expect(el.querySelector('.bullet-train')).not.toBeNull()

    unmount()
  })

  it('renderiza Estação Central com relógio, dispara Metrô, Trem de Natal e Manutenção e reage a Agentes', async () => {
    const { el, agentState, metroSignal, rareEvent, unmount } = mountStation('mid')

    expect(el.querySelector('.central-station-back')).not.toBeNull()
    expect(el.querySelector('.central-station-front')).not.toBeNull()

    metroSignal.value++
    await nextTick()
    expect(el.querySelector('.metro-train.kind-metro')).not.toBeNull()

    rareEvent.value = { seq: 1, kind: 'christmastrain' }
    await nextTick()
    expect(el.querySelector('.metro-train.kind-christmas')).not.toBeNull()

    rareEvent.value = { seq: 2, kind: 'mainttrain' }
    await nextTick()
    expect(el.querySelector('.metro-train.kind-maint')).not.toBeNull()

    agentState.value = 'waiting'
    await nextTick()
    expect(el.querySelector('.rail-signal.waiting')).not.toBeNull()
    expect(el.querySelector('.station-board.waiting')).not.toBeNull()

    unmount()
  })

  it('abaixa cancelas da passagem de nível e exibe carro parado quando Trem de Carga ou Maria-Fumaça passa', async () => {
    const { el, freightSignal, rareEvent, unmount } = mountStation('front')

    expect(el.querySelector('.control-tower')).not.toBeNull()
    expect(el.querySelector('.level-crossing')).not.toBeNull()
    expect(el.querySelector('.crossing-gate.lowered')).toBeNull()
    expect(el.querySelector('.waiting-car')).toBeNull()

    freightSignal.value++
    await nextTick()
    expect(el.querySelector('.freight-train.kind-freight')).not.toBeNull()
    expect(el.querySelector('.crossing-gate.lowered')).not.toBeNull()
    expect(el.querySelector('.waiting-car')).not.toBeNull()

    rareEvent.value = { seq: 1, kind: 'steamloco' }
    await nextTick()
    expect(el.querySelector('.freight-train.kind-steam')).not.toBeNull()

    unmount()
  })
})
