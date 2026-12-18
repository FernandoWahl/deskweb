import { describe, expect, it } from 'vitest'
import { createApp, h, nextTick, ref } from 'vue'
import FieldLife from './FieldLife.vue'
import type { RareEventTrigger } from './debug'
import type { CityAgentState, Season } from './life'

const DAY = { dawn: false, day: true, dusk: false, night: false }
const NIGHT = { dawn: false, day: false, dusk: false, night: true }
const COLORS = ['#6ea161', '#4d8247', '#2f5932'] as const

function mountField(
  part: 'back' | 'mid' | 'front',
  opts: {
    night?: number
    moments?: typeof DAY
    season?: Season
    snowy?: boolean
    cpu?: number | null
    traffic?: number
    agentState?: CityAgentState
    hour?: number
    music?: boolean
  } = {},
) {
  const cpu = ref<number | null>(opts.cpu ?? null)
  const traffic = ref<number>(opts.traffic ?? 0.25)
  const agentState = ref<CityAgentState>(opts.agentState ?? 'idle')
  const rareEvent = ref<RareEventTrigger | null>(null)
  const houseSignal = ref(0)
  const el = document.createElement('div')
  const app = createApp({
    render: () =>
      h('svg', { viewBox: '0 0 1440 340' }, [
        h(FieldLife, {
          part,
          colors: COLORS,
          night: opts.night ?? 0,
          moments: opts.moments ?? DAY,
          season: opts.season ?? 'spring',
          wind: 0.25,
          snowy: opts.snowy ?? false,
          width: 1440,
          paused: false,
          cpu: cpu.value,
          traffic: traffic.value,
          agentState: agentState.value,
          rareEvent: rareEvent.value,
          hour: opts.hour ?? 20,
          houseSignal: houseSignal.value,
          music: opts.music ?? false,
        }),
      ]),
  })
  app.mount(el)
  return { el, cpu, traffic, agentState, rareEvent, houseSignal, unmount: () => app.unmount() }
}

describe('Campo (FieldLife)', () => {
  it('acelera o catavento com a CPU e dispara cavalo correndo por trigger manual', async () => {
    const { el, cpu, rareEvent, unmount } = mountField('back', { cpu: 0 })

    const wheel = el.querySelector('.windpump-wheel') as SVGGElement | null
    expect(wheel).not.toBeNull()
    const slowRate = Number.parseFloat(wheel?.getAttribute('data-rate') || '0')

    cpu.value = 100
    await nextTick()
    const fastRate = Number.parseFloat(wheel?.getAttribute('data-rate') || '0')
    expect(fastRate).toBeGreaterThan(slowRate)

    rareEvent.value = { seq: 1, kind: 'horse' }
    await nextTick()
    expect(el.querySelector('.field-horse')).not.toBeNull()
    // Galope em 4 quadros, cada um com as pernas dos dois lados
    expect(el.querySelectorAll('.field-horse .horse-legs')).toHaveLength(8)
    expect(el.querySelectorAll('.field-horse .horse-legs.f0')).toHaveLength(2)

    unmount()
  })

  it('renderiza árvore solitária com balanço, cerca, lampião reagindo a Agentes e andorinhas', async () => {
    const { el, agentState, rareEvent, unmount } = mountField('mid', { night: 0 })

    expect(el.querySelector('.field-tree')).not.toBeNull()
    expect(el.querySelector('.tree-swing')).not.toBeNull()
    expect(el.querySelector('.field-fence')).not.toBeNull()
    expect(el.querySelector('.tree-lamp')).toBeNull()

    agentState.value = 'working'
    await nextTick()
    expect(el.querySelector('.tree-lamp.working')).not.toBeNull()

    agentState.value = 'waiting'
    await nextTick()
    expect(el.querySelector('.tree-lamp.waiting')).not.toBeNull()

    rareEvent.value = { seq: 1, kind: 'swallows' }
    await nextTick()
    expect(el.querySelector('.field-swallows')).not.toBeNull()

    unmount()
  })

  it('escala vaga-lumes com a Rede à noite e dispara lebre e dentes-de-leão', async () => {
    const { el, traffic, rareEvent, unmount } = mountField('front', { night: 0.9, moments: NIGHT, season: 'summer', traffic: 0.1 })

    const lowCount = el.querySelectorAll('.ff-dot').length
    expect(lowCount).toBeGreaterThan(0)

    traffic.value = 1
    await nextTick()
    expect(el.querySelectorAll('.ff-dot').length).toBeGreaterThan(lowCount)

    rareEvent.value = { seq: 1, kind: 'hare' }
    await nextTick()
    expect(el.querySelector('.field-hare')).not.toBeNull()

    rareEvent.value = { seq: 2, kind: 'dandelion' }
    await nextTick()
    expect(el.querySelector('.field-dandelions')).not.toBeNull()

    unmount()
  })

  it('casa de campo: janelas pela hora, clique alterna as luzes e lampião sinaliza agente esperando', async () => {
    const lit = (el: HTMLElement) => [...el.querySelectorAll('.field-house rect, .field-house circle')].filter((n) => ['#ffe194', '#ffd98a'].includes(n.getAttribute('fill') ?? '')).length
    const { el, houseSignal, agentState, unmount } = mountField('mid', { night: 1, moments: NIGHT, hour: 20 })
    expect(el.querySelector('.field-house')).not.toBeNull()
    expect(lit(el)).toBe(3) // sala, quarto e sótão no começo da noite

    houseSignal.value++ // todas acesas
    await nextTick()
    expect(lit(el)).toBe(3)
    houseSignal.value++ // apagadas
    await nextTick()
    expect(lit(el)).toBe(0)
    expect(el.querySelector('.field-house .porch-lamp')).toBeNull()

    agentState.value = 'waiting'
    await nextTick()
    expect(el.querySelector('.field-house .porch-lamp.waiting')).not.toBeNull()

    houseSignal.value++ // volta ao automático
    await nextTick()
    expect(lit(el)).toBe(3)
    unmount()
  })

  it('casa de campo: tarde da noite só a janela da sala fica acesa', () => {
    const { el, unmount } = mountField('mid', { night: 1, moments: NIGHT, hour: 23 })
    const lit = [...el.querySelectorAll('.field-house rect, .field-house circle')].filter((n) => ['#ffe194', '#ffd98a'].includes(n.getAttribute('fill') ?? ''))
    expect(lit).toHaveLength(1)
    unmount()
  })

  it('notas musicais saem da casa só enquanto toca música', () => {
    const quiet = mountField('mid')
    expect(quiet.el.querySelector('.field-house .music-notes')).toBeNull()
    quiet.unmount()
    const playing = mountField('mid', { music: true })
    expect(playing.el.querySelectorAll('.field-house .music-notes .mn-note')).toHaveLength(4)
    playing.unmount()
  })
})
