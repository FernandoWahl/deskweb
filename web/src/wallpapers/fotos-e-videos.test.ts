import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { createApp, h, nextTick, reactive } from 'vue'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { compileWallpaper } from '../compiler/wallpaper-compile'
import { instantiateWallpaper } from './runtime'

const file = 'fotos-e-videos.wallpaper.vue'
const compiled = compileWallpaper(readFileSync(resolve(__dirname, '../../../wallpapers', file), 'utf8'), file)
if (!compiled.ok) throw new Error(compiled.message)
const component = instantiateWallpaper(compiled.code)

const FILES = ['a.jpg', 'b.jpg', 'c.jpg', 'd.mp4'].map((name) => `deskweb-media://local/${name}`)
const open: (() => void)[] = []

function show(options: Record<string, unknown>, screen = 1, reducedMotion = false) {
  const state = reactive({ options: { arquivos: FILES, intervalo: '30', ordem: 'lista', telas: true, ...options }, context: { screen: { index: screen } }, reducedMotion })
  const root = document.createElement('div')
  const app = createApp({ render: () => h(component, state) })
  app.mount(root)
  open.push(() => app.unmount())
  const media = () => [...root.querySelectorAll<HTMLElement>('.media:not(.fade-leave-active)')].at(-1)
  return { root, state, media, src: () => media()?.getAttribute('src') ?? null }
}

beforeEach(() => {
  vi.useFakeTimers({ now: new Date(2026, 11, 26, 10, 0, 0) })
  vi.spyOn(HTMLMediaElement.prototype, 'play').mockResolvedValue()
  vi.spyOn(HTMLMediaElement.prototype, 'pause').mockReturnValue()
})
afterEach(() => {
  open.splice(0).forEach((close) => close())
  vi.restoreAllMocks()
  vi.useRealTimers()
})

describe('Fotos e vídeos', () => {
  it('troca no intervalo e passa por todos os arquivos', async () => {
    const page = show({})
    const seen = [page.src()]
    for (let i = 0; i < 3; i++) {
      await vi.advanceTimersByTimeAsync(30 * 60_000 + 20_000)
      seen.push(page.src())
    }
    expect(new Set(seen)).toEqual(new Set(FILES))
  })

  it('sorteada também passa por todos antes de repetir', () => {
    const start = Math.floor((Date.now() - new Date().getTimezoneOffset() * 60_000) / (30 * 60_000))
    const lap = start - (start % FILES.length)
    const seen = FILES.map((_, i) => {
      vi.setSystemTime((lap + i) * 30 * 60_000 + new Date().getTimezoneOffset() * 60_000)
      return show({ ordem: 'sorteada' }).src()
    })
    expect(new Set(seen)).toEqual(new Set(FILES))
  })

  it('mostra uma diferente em cada tela, ou a mesma em todas', () => {
    expect(show({}, 1).src()).not.toBe(show({}, 2).src())
    expect(show({ telas: false }, 1).src()).toBe(show({ telas: false }, 2).src())
  })

  it('"Nunca" fica na primeira', async () => {
    const page = show({ intervalo: 'nunca' })
    await vi.advanceTimersByTimeAsync(26 * 3600_000)
    expect(page.src()).toBe(FILES[0])
  })

  it('o vídeo toca sem som e fica parado com movimento reduzido', async () => {
    const page = show({ arquivos: [FILES[3]] })
    const video = page.media() as HTMLVideoElement
    expect(video.tagName).toBe('VIDEO')
    expect(video.muted).toBe(true)
    await nextTick()
    expect(video.play).toHaveBeenCalled()
    page.state.reducedMotion = true
    await nextTick()
    expect(video.pause).toHaveBeenCalled()
  })

  it('pula o arquivo que não abre e avisa quando não sobra nenhum', async () => {
    const page = show({ arquivos: FILES.slice(0, 2), intervalo: 'nunca' })
    page.media()!.dispatchEvent(new Event('error'))
    await nextTick()
    expect(page.src()).toBe(FILES[1])
    page.media()!.dispatchEvent(new Event('error'))
    await nextTick()
    expect(page.root.textContent).toContain('Nenhum destes arquivos abriu')
  })
})
