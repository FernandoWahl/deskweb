import { describe, expect, it, vi } from 'vitest'
import { createApp, defineComponent, h, nextTick, ref } from 'vue'

// Guarda a `simulation` que o SkyScene recebe a cada render.
const seen: unknown[] = []
vi.mock('../sky/SkyScene.vue', () => ({
  default: defineComponent({
    props: ['simulation', 'cpuOverride'],
    setup(props) {
      return () => {
        seen.push(props.simulation)
        return h('div')
      }
    },
  }),
}))

const { LabSkyScene, skySearch } = await import('./skyOverride')

describe('LabSkyScene', () => {
  it('mantém o mesmo objeto `simulation` quando o papel de parede renderiza de novo (o relógio não reinicia)', async () => {
    skySearch.value = '?at=2026-12-14T18:35&speed=1200'
    const tick = ref(0)
    const root = document.createElement('div')
    const app = createApp({ render: () => h(LabSkyScene, { simulation: { start: null, speed: 1 }, cpuOverride: tick.value }) })
    app.mount(root)
    tick.value++
    await nextTick()
    tick.value++
    await nextTick()
    expect(seen.length).toBeGreaterThanOrEqual(3)
    expect(new Set(seen).size).toBe(1)
    expect(seen[0]).toMatchObject({ speed: 1200 })

    skySearch.value = '?speed=60'
    await nextTick()
    expect(seen.at(-1)).toMatchObject({ start: null, speed: 60 })
    app.unmount()
  })
})
