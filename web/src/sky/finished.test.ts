import { readdirSync, readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { afterEach, describe, expect, it, vi } from 'vitest'
import { createApp, h, nextTick, shallowRef, withDirectives } from 'vue'
import { vFinished } from './finished'

afterEach(() => vi.restoreAllMocks())

describe('v-finished', () => {
  it('avisa com o nome da animação e usa a função mais recente', async () => {
    const animation = Object.assign(new EventTarget(), { animationName: 'fly' })
    Object.defineProperty(Element.prototype, 'getAnimations', { configurable: true, value: () => [animation] })
    const first = vi.fn()
    const second = vi.fn()
    const done = shallowRef(first)
    const app = createApp({ render: () => withDirectives(h('i'), [[vFinished, done.value]]) })
    app.mount(document.createElement('div'))
    done.value = second
    await nextTick()
    animation.dispatchEvent(new Event('finish'))
    expect(first).not.toHaveBeenCalled()
    expect(second).toHaveBeenCalledExactlyOnceWith('fly')
    app.unmount()
    animation.dispatchEvent(new Event('finish'))
    expect(second).toHaveBeenCalledOnce()
    delete (Element.prototype as { getAnimations?: unknown }).getAnimations
  })

  it('ninguém no projeto ouve eventos de animação do documento (custa CPU na página inteira)', () => {
    const repo = resolve(__dirname, '../../..')
    const files = ['web/src', 'gallery', 'wallpapers'].flatMap((dir) =>
      readdirSync(resolve(repo, dir), { recursive: true, encoding: 'utf8' })
        .filter((f) => /\.(vue|ts)$/.test(f) && !f.endsWith('.test.ts'))
        .map((f) => resolve(repo, dir, f)),
    )
    const listening = /@animation(start|end|iteration)|(addEventListener\(\s*|\.on)['"]?animation(start|end|iteration)/
    expect(files.length).toBeGreaterThan(50)
    expect(files.filter((f) => listening.test(readFileSync(f, 'utf8')))).toEqual([])
  })
})
