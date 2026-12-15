import { describe, expect, it } from 'vitest'
import { createApp, h, nextTick, ref } from 'vue'
import GlacierLife from './GlacierLife.vue'
import type { RareEventTrigger } from './debug'
import { RARE_EVENTS_BY_LANDSCAPE } from './debug'
import { GLACIER_TONGUE, silhouettes } from './landscapes'
import type { CityAgentState } from './life'

const DAY = { dawn: false, day: true, dusk: false, night: false }
const NIGHT = { dawn: false, day: false, dusk: false, night: true }
const COLORS = ['#e3edf6', '#a3c6e0', '#2d475e'] as const

function mountGlacier(
  part: 'back' | 'mid' | 'front',
  opts: { night?: number; moments?: typeof DAY; cpu?: number | null; traffic?: number; agentState?: CityAgentState; aurora?: number } = {},
) {
  const cpu = ref<number | null>(opts.cpu ?? null)
  const traffic = ref(opts.traffic ?? 0.25)
  const agentState = ref<CityAgentState>(opts.agentState ?? 'idle')
  const aurora = ref(opts.aurora ?? 0)
  const rareEvent = ref<RareEventTrigger | null>(null)
  const el = document.createElement('div')
  const app = createApp({
    render: () =>
      h('svg', { viewBox: '0 0 1440 340' }, [
        h(GlacierLife, {
          part,
          colors: COLORS,
          night: opts.night ?? 0,
          moments: opts.moments ?? DAY,
          season: 'winter',
          wind: 0.4,
          snowy: false,
          width: 1440,
          paused: false,
          cpu: cpu.value,
          traffic: traffic.value,
          agentState: agentState.value,
          aurora: aurora.value,
          rareEvent: rareEvent.value,
        }),
      ]),
  })
  app.mount(el)
  return { el, cpu, traffic, agentState, aurora, rareEvent, unmount: () => app.unmount() }
}

describe('Glaciar (GlacierLife)', () => {
  it('tem três camadas fechadas e a língua desce do vale até o gelo da frente', () => {
    const layers = silhouettes('glacier')
    expect(layers).toHaveLength(3)
    expect(GLACIER_TONGUE.left[0]).toEqual(GLACIER_TONGUE.right[0])
    expect(GLACIER_TONGUE.left.at(-1)![1]).toBe(200)
    expect(GLACIER_TONGUE.right.at(-1)![1]).toBe(200)
  })

  it('oferece aurora, urso-polar, raposa, coruja e gelo caindo no menu de debug', () => {
    const ids = RARE_EVENTS_BY_LANDSCAPE.glacier.map((e) => e.id)
    expect(ids).toEqual(expect.arrayContaining(['aurora', 'polarbear', 'arcticfox', 'snowowl', 'calving', 'meteor', 'ufo']))
  })

  it('fundo: facetas nos picos, neve soprada e brilho da aurora na neve só com aurora', async () => {
    const { el, aurora, rareEvent, unmount } = mountGlacier('back', { night: 1, moments: NIGHT })
    expect(el.querySelector('.glacier-shade')).not.toBeNull()
    expect(el.querySelector('.glacier-sheen')).not.toBeNull()
    expect(el.querySelectorAll('.plume')).toHaveLength(3)
    expect(el.querySelector('.aurora-snow')).toBeNull()
    aurora.value = 0.8
    await nextTick()
    expect(el.querySelector('.aurora-snow')).not.toBeNull()

    rareEvent.value = { seq: 1, kind: 'snowowl' }
    await nextTick()
    expect(el.querySelector('.glacier-owl')).not.toBeNull()
    unmount()
  })

  it('meio: língua do glaciar com ogivas e fendas', () => {
    const { el, unmount } = mountGlacier('mid')
    expect(el.querySelector('.glacier-tongue')).not.toBeNull()
    expect(el.querySelector('.crevasses')).not.toBeNull()
    unmount()
  })

  it('frente: janelas da base pela CPU, farol pelos Agentes, rádio pela Rede e os eventos raros', async () => {
    const { el, cpu, traffic, agentState, rareEvent, unmount } = mountGlacier('front', { night: 1, moments: NIGHT, cpu: 0 })
    const lit = () => el.querySelectorAll('.base-window[data-lit="1"]').length
    expect(lit()).toBe(1)
    cpu.value = 100
    await nextTick()
    expect(lit()).toBe(3)

    expect(el.querySelector('.base-beacon.idle')).not.toBeNull()
    agentState.value = 'waiting'
    await nextTick()
    expect(el.querySelector('.base-beacon.waiting')).not.toBeNull()

    expect(el.querySelector('.radio')).toBeNull()
    traffic.value = 0.9
    await nextTick()
    expect(el.querySelector('.radio')).not.toBeNull()

    expect(el.querySelector('.glacier-cliff')).not.toBeNull()
    rareEvent.value = { seq: 1, kind: 'polarbear' }
    await nextTick()
    expect(el.querySelector('.polar-bear')).not.toBeNull()
    rareEvent.value = { seq: 2, kind: 'arcticfox' }
    await nextTick()
    expect(el.querySelector('.arctic-fox')).not.toBeNull()
    rareEvent.value = { seq: 3, kind: 'calving' }
    await nextTick()
    expect(el.querySelector('.calving')).not.toBeNull()
    unmount()
  })

  it('de dia a base fica com as janelas apagadas', () => {
    const { el, unmount } = mountGlacier('front', { cpu: 100 })
    expect(el.querySelectorAll('.base-window[data-lit="1"]')).toHaveLength(0)
    unmount()
  })
})
