import { describe, expect, it } from 'vitest'
import { createApp, h, nextTick, ref } from 'vue'
import LakeLife from './LakeLife.vue'
import type { RareEventTrigger } from './debug'
import type { CityAgentState, Season } from './life'

const DAY = { dawn: false, day: true, dusk: false, night: false }
const NIGHT = { dawn: false, day: false, dusk: false, night: true }
const COLORS = ['#4a645a', '#2d4b3f', '#1a2d3a'] as const

function mountLake(
  part: 'back' | 'mid' | 'front',
  opts: {
    night?: number
    moments?: typeof DAY
    season?: Season
    snowy?: boolean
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
        h(LakeLife, {
          part,
          colors: COLORS,
          night: opts.night ?? 0,
          moments: opts.moments ?? DAY,
          season: opts.season ?? 'spring',
          wind: 0.2,
          snowy: opts.snowy ?? false,
          fog: 0,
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

describe('Lago (LakeLife)', () => {
  it('renderiza margem, cabana reagindo à CPU (0% apaga fora do inverno, 90% intensifica)', async () => {
    const { el, cpu, unmount } = mountLake('back', { cpu: 0, season: 'summer' })

    expect(el.querySelector('.lake-shore-bank')).not.toBeNull()
    expect(el.querySelector('.lake-cabin')).not.toBeNull()
    expect(Number(el.querySelector('.lake-cabin-smoke')?.getAttribute('opacity'))).toBe(0)

    cpu.value = 90
    await nextTick()
    expect(Number(el.querySelector('.lake-cabin-smoke')?.getAttribute('opacity'))).toBeGreaterThan(0.7)

    unmount()
  })

  it('muda entre estações (nenúfares na primavera, folhas no outono, gelo no inverno) e acende lampião do deck com Agentes', async () => {
    // Primavera: nenúfares, sem gelo, sem folhas de outono
    const spring = mountLake('mid', { season: 'spring', night: 0 })
    expect(spring.el.querySelector('.lake-lilies')).not.toBeNull()
    expect(spring.el.querySelector('.lake-ice')).toBeNull()
    expect(spring.el.querySelector('.dock-lamp')).toBeNull()

    // Agentes trabalhando acendem o lampião do deck em amarelo quente
    spring.agentState.value = 'working'
    await nextTick()
    expect(spring.el.querySelector('.dock-lamp.working')).not.toBeNull()

    // Eventos raros aquáticos
    spring.rareEvent.value = { seq: 1, kind: 'swan' }
    await nextTick()
    expect(spring.el.querySelector('.lake-swan')).not.toBeNull()

    spring.rareEvent.value = { seq: 2, kind: 'rowboat' }
    await nextTick()
    expect(spring.el.querySelector('.lake-rowboat')).not.toBeNull()

    spring.rareEvent.value = { seq: 3, kind: 'heron' }
    await nextTick()
    expect(spring.el.querySelector('.lake-heron')).not.toBeNull()
    spring.unmount()

    // Outono: folhas flutuando, sem nenúfares
    const autumn = mountLake('mid', { season: 'autumn' })
    expect(autumn.el.querySelector('.lake-autumn-leaves')).not.toBeNull()
    expect(autumn.el.querySelector('.lake-lilies')).toBeNull()
    autumn.unmount()

    // Inverno: bordas de gelo
    const winter = mountLake('mid', { season: 'winter' })
    expect(winter.el.querySelector('.lake-ice')).not.toBeNull()
    expect(winter.el.querySelector('.lake-lilies')).toBeNull()
    winter.unmount()
  })

  it('renderiza moldura de juncos, dispara peixe e escala vaga-lumes com a Rede à noite', async () => {
    const { el, traffic, rareEvent, unmount } = mountLake('front', { night: 0.9, moments: NIGHT, season: 'summer', traffic: 0.1 })

    expect(el.querySelector('.lake-reeds-frame')).not.toBeNull()
    const lowCount = el.querySelectorAll('.ff-dot').length
    expect(lowCount).toBeGreaterThan(0)

    traffic.value = 1
    await nextTick()
    expect(el.querySelectorAll('.ff-dot').length).toBeGreaterThan(lowCount)

    rareEvent.value = { seq: 1, kind: 'fish' }
    await nextTick()
    expect(el.querySelector('.lake-fish')).not.toBeNull()

    unmount()
  })
})
