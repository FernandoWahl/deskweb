import { describe, expect, it } from 'vitest'
import { createApp, h, nextTick, ref } from 'vue'
import LandLife from './LandLife.vue'
import { silhouettes } from './landscapes'

const DAY_MOMENTS = { dawn: false, day: true, dusk: false, night: false }

function mountMountainsFront(initialCpu: number | null, opts: { snowy?: boolean; season?: 'spring' | 'summer' | 'autumn' | 'winter'; night?: number } = {}) {
  const cpu = ref<number | null>(initialCpu)
  const el = document.createElement('div')
  const app = createApp({
    render: () =>
      h('svg', { viewBox: '0 0 1440 340' }, [
        h(LandLife, {
          landscape: 'mountains',
          part: 'front',
          layers: silhouettes('mountains'),
          colors: ['#2b3b55', '#1d2b44', '#142038'] as const,
          night: opts.night ?? 0,
          moments: DAY_MOMENTS,
          season: opts.season ?? 'summer',
          wind: 0.2,
          snowy: opts.snowy ?? false,
          width: 1440,
          paused: false,
          cpu: cpu.value,
        }),
      ]),
  })
  app.mount(el)
  return { el, cpu, unmount: () => app.unmount() }
}

describe('Montanhas — reação da cabana à CPU', () => {
  it('apaga a fumaça da chaminé com CPU em 0% fora do inverno e intensifica/acelera com CPU alta', async () => {
    const { el, cpu, unmount } = mountMountainsFront(0)

    const smoke = el.querySelector('.cabin-smoke')
    expect(smoke).not.toBeNull()
    expect(Number(smoke?.getAttribute('opacity'))).toBe(0)

    cpu.value = 20
    await nextTick()
    const op20 = Number(smoke?.getAttribute('opacity'))
    const puff = smoke?.querySelector('.steam-puff') as SVGCircleElement | null
    const dur20 = Number.parseFloat(puff?.style.animationDuration || '0')
    expect(op20).toBeGreaterThan(0.2)

    cpu.value = 95
    await nextTick()
    const op95 = Number(smoke?.getAttribute('opacity'))
    const dur95 = Number.parseFloat(puff?.style.animationDuration || '0')
    expect(op95).toBeGreaterThan(op20)
    expect(op95).toBeGreaterThan(0.7)
    expect(dur95).toBeLessThan(dur20)

    unmount()
  })

  it('mantém um fio leve de fumaça no inverno mesmo com CPU em 0%', () => {
    const { el, unmount } = mountMountainsFront(0, { season: 'winter' })
    const smoke = el.querySelector('.cabin-smoke')
    expect(smoke).not.toBeNull()
    const op = Number(smoke?.getAttribute('opacity'))
    expect(op).toBeGreaterThan(0)
    expect(op).toBeLessThan(0.3)
    unmount()
  })
})
