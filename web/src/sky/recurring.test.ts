// @vitest-environment happy-dom
import { afterEach, describe, expect, it, vi } from 'vitest'
import { createApp, h, nextTick, ref } from 'vue'
import { REDUCE_MOTION_CLASS, reduceMotion, useSmoothAnimation } from './recurring'

describe('reduceMotion', () => {
  afterEach(() => document.documentElement.classList.remove(REDUCE_MOTION_CLASS))

  it('segue o pedido do app (Ajustes › Energia)', () => {
    expect(reduceMotion()).toBe(false)
    document.documentElement.classList.add(REDUCE_MOTION_CLASS)
    expect(reduceMotion()).toBe(true)
  })
})

describe('useSmoothAnimation', () => {
  it('ajusta playbackRate sem recriar a animação nem resetar o giro', async () => {
    const rate = ref(1)
    const updatePlaybackRate = vi.fn()
    const pause = vi.fn()
    const play = vi.fn()
    const cancel = vi.fn()
    const animMock = { playState: 'running', playbackRate: 1, updatePlaybackRate, pause, play, cancel }
    const animate = vi.fn(() => animMock as unknown as Animation)

    const host = document.createElement('div')
    const app = createApp({
      setup() {
        const el = ref<Element | null>(null)
        useSmoothAnimation(el, [{ transform: 'rotate(0deg)' }, { transform: 'rotate(360deg)' }], 12_000, () => rate.value)
        return () =>
          h('div', {
            ref: (node: unknown) => {
              if (node instanceof Element) {
                ;(node as Element & { animate: typeof animate }).animate = animate
                el.value = node
              }
            },
          })
      },
    })
    app.mount(host)
    await nextTick()

    expect(animate).toHaveBeenCalledTimes(1)
    expect(updatePlaybackRate).toHaveBeenLastCalledWith(1)

    rate.value = 2.4
    await nextTick()
    expect(animate).toHaveBeenCalledTimes(1)
    expect(updatePlaybackRate).toHaveBeenLastCalledWith(2.4)

    rate.value = 0
    await nextTick()
    expect(pause).toHaveBeenCalledTimes(1)

    app.unmount()
    expect(cancel).toHaveBeenCalledTimes(1)
  })
})
