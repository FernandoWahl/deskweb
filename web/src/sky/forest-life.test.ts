import { describe, expect, it } from 'vitest'
import { createApp, h, nextTick, ref } from 'vue'
import ForestLife from './ForestLife.vue'
import type { RareEventTrigger } from './debug'
import type { CityAgentState, Season } from './life'

const DAY = { dawn: false, day: true, dusk: false, night: false }
const NIGHT = { dawn: false, day: false, dusk: false, night: true }
const COLORS = ['#3d6e55', '#2a533e', '#1a3829'] as const

function mountForest(
  part: 'back' | 'mid' | 'front',
  opts: {
    night?: number
    moments?: typeof DAY
    season?: Season
    snowy?: boolean
    cloudCover?: number
    cpu?: number | null
    traffic?: number
    agentState?: CityAgentState
  } = {},
) {
  const cpu = ref<number | null>(opts.cpu ?? null)
  const traffic = ref<number>(opts.traffic ?? 0.25)
  const agentState = ref<CityAgentState>(opts.agentState ?? 'idle')
  const rareEvent = ref<RareEventTrigger | null>(null)
  const el = document.createElement('div')
  const app = createApp({
    render: () =>
      h('svg', { viewBox: '0 0 1440 340' }, [
        h(ForestLife, {
          part,
          colors: COLORS,
          night: opts.night ?? 0,
          moments: opts.moments ?? DAY,
          season: opts.season ?? 'summer',
          wind: 0.2,
          snowy: opts.snowy ?? false,
          fog: 0,
          cloudCover: opts.cloudCover ?? 0,
          puddles: false,
          sunX: 520,
          width: 1440,
          paused: false,
          cpu: cpu.value,
          traffic: traffic.value,
          agentState: agentState.value,
          rareEvent: rareEvent.value,
        }),
      ]),
  })
  app.mount(el)
  return { el, cpu, traffic, agentState, rareEvent, unmount: () => app.unmount() }
}

describe('Floresta (ForestLife)', () => {
  it('renderiza raios de sol, torre de observação e reage a Agentes e Rede no plano de fundo', async () => {
    const { el, agentState, traffic, rareEvent, unmount } = mountForest('back', { night: 0, cloudCover: 0.1 })

    expect(el.querySelector('.god-rays')).not.toBeNull()
    expect(el.querySelector('.forest-tower')).not.toBeNull()
    expect(el.querySelector('.tower-beam')).toBeNull()

    // Agentes trabalhando acendem o holofote da torre mesmo de dia
    agentState.value = 'working'
    traffic.value = 0.9
    await nextTick()
    expect(el.querySelector('.tower-beam')).not.toBeNull()
    expect(el.querySelector('.tower-beacon.working')).not.toBeNull()
    expect(el.querySelector('.tower-radio')).not.toBeNull()

    // Trigger manual do lobo
    rareEvent.value = { seq: 1, kind: 'wolf' }
    await nextTick()
    expect(el.querySelector('.forest-wolf')).not.toBeNull()

    unmount()
  })

  it('reage à CPU na fogueira e fumaça da cabana e dispara eventos raros (cervo, urso, coruja)', async () => {
    const { el, cpu, agentState, rareEvent, unmount } = mountForest('mid', { cpu: 0 })

    expect(el.querySelector('.forest-cabin')).not.toBeNull()
    expect(el.querySelector('.forest-campfire')).not.toBeNull()
    // CPU 0% fora do inverno apaga fogueira e chaminé
    expect(el.querySelector('.campfire-active')).toBeNull()
    expect(Number(el.querySelector('.forest-cabin-smoke')?.getAttribute('opacity'))).toBe(0)

    // CPU alta acende fogueira e intensifica fumaça
    cpu.value = 90
    agentState.value = 'waiting'
    await nextTick()
    expect(el.querySelector('.campfire-active')).not.toBeNull()
    expect(Number(el.querySelector('.forest-cabin-smoke')?.getAttribute('opacity'))).toBeGreaterThan(0.7)
    expect(el.querySelector('.porch-lamp.waiting')).not.toBeNull()

    // Eventos raros do plano médio
    rareEvent.value = { seq: 1, kind: 'deer' }
    await nextTick()
    expect(el.querySelector('.forest-deer')).not.toBeNull()

    rareEvent.value = { seq: 2, kind: 'bear' }
    await nextTick()
    expect(el.querySelector('.forest-bear')).not.toBeNull()

    rareEvent.value = { seq: 3, kind: 'owl' }
    await nextTick()
    expect(el.querySelector('.forest-owl-flight')).not.toBeNull()

    unmount()
  })

  it('renderiza riacho, solo, raposa por trigger e vaga-lumes escalando com a Rede à noite', async () => {
    const { el, traffic, rareEvent, unmount } = mountForest('front', { night: 0.9, moments: NIGHT, traffic: 0.1 })

    expect(el.querySelector('.forest-stream')).not.toBeNull()
    expect(el.querySelector('.forest-floor')).not.toBeNull()
    const lowCount = el.querySelectorAll('.ff-dot').length
    expect(lowCount).toBeGreaterThan(0)

    traffic.value = 1
    await nextTick()
    const highCount = el.querySelectorAll('.ff-dot').length
    expect(highCount).toBeGreaterThan(lowCount)

    rareEvent.value = { seq: 1, kind: 'fox' }
    await nextTick()
    expect(el.querySelector('.forest-fox')).not.toBeNull()

    unmount()
  })
})
