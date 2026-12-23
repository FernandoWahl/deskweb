import { afterEach, describe, expect, it, vi } from 'vitest'
import { createPacer, haltPace, isInsideSvg, resumePace, setLoopDuration } from './pace'

const NS = 'http://www.w3.org/2000/svg'
type Fake = Animation & { currentTime: number; playbackRate: number; playState: string }

function scene() {
  const root = document.createElement('div')
  const svg = document.createElementNS(NS, 'svg')
  const bird = document.createElementNS(NS, 'g')
  const drop = document.createElement('i')
  svg.append(bird)
  root.append(svg, drop)
  document.body.append(root)
  const list: Fake[] = []
  root.getAnimations = () => list
  const animate = (target: Element, over: Partial<Fake> = {}, end = Infinity) => {
    const a = {
      playState: 'running', playbackRate: 1, currentTime: 0,
      effect: { target, getComputedTiming: () => ({ endTime: end }) },
      pause: vi.fn(() => (a.playState = 'paused')),
      play: vi.fn(() => (a.playState = 'running')),
      finish: vi.fn(() => (a.playState = 'finished')),
      ...over,
    } as unknown as Fake
    list.push(a)
    return a
  }
  return { root, svg, bird, drop, animate }
}

afterEach(() => document.body.replaceChildren())

describe('ritmo da cena', () => {
  it('só pega o que está dentro do SVG', () => {
    const { svg, bird, drop } = scene()
    expect([bird, svg, drop, null].map(isInsideSvg)).toEqual([true, false, false, false])
  })

  it('avança as do SVG pela velocidade de cada uma e não toca nas de HTML', () => {
    const s = scene()
    const bird = s.animate(s.bird, { playbackRate: 2 })
    const drop = s.animate(s.drop)
    const pacer = createPacer(s.root)
    pacer.scan()
    pacer.tick(80)
    expect(bird.currentTime).toBe(160)
    expect(drop.playState).toBe('running')
    expect(drop.currentTime).toBe(0)
  })

  it('termina as finitas no fim, para os avisos de término saírem', () => {
    const s = scene()
    const horse = s.animate(s.bird, {}, 100)
    const pacer = createPacer(s.root)
    pacer.scan()
    pacer.tick(60)
    expect(horse.finish).not.toHaveBeenCalled()
    pacer.tick(60)
    expect(horse.finish).toHaveBeenCalledOnce()
  })

  it('não ressuscita uma animação cancelada', () => {
    const s = scene()
    const a = s.animate(s.bird)
    const pacer = createPacer(s.root)
    pacer.scan()
    a.playState = 'idle'
    pacer.tick(80)
    expect(a.currentTime).toBe(0)
  })

  it('respeita a pausa do CSS e a parada pedida', () => {
    const s = scene()
    const css = s.animate(s.bird, { animationName: 'sway' } as never)
    const mill = s.animate(s.bird)
    const pacer = createPacer(s.root)
    haltPace(mill)
    pacer.scan()
    s.bird.style.animationPlayState = 'paused'
    pacer.scan()
    pacer.tick(80)
    expect([css.currentTime, mill.currentTime]).toEqual([0, 0])
    s.bird.style.animationPlayState = 'running'
    resumePace(mill)
    pacer.scan()
    pacer.tick(80)
    expect([css.currentTime, mill.currentTime]).toEqual([80, 80])
  })

  it('depois de o Mac dormir, continua de onde estava', () => {
    const s = scene()
    const a = s.animate(s.bird)
    const pacer = createPacer(s.root)
    pacer.scan()
    pacer.tick(3_600_000)
    expect(a.currentTime).toBe(250)
  })

  it('devolve as animações ao sair', () => {
    const s = scene()
    const a = s.animate(s.bird)
    const pacer = createPacer(s.root)
    pacer.scan()
    pacer.release()
    expect(a.playState).toBe('running')
  })
})

describe('duração do ciclo', () => {
  it('troca a velocidade mantendo o ponto do caminho, sem tempo negativo', () => {
    const timing = { duration: 480_000, delay: -120_000 }
    const a = { currentTime: 0, effect: { getTiming: () => ({ ...timing }), updateTiming: (t: object) => Object.assign(timing, t) } }
    setLoopDuration(a as unknown as Animation, 240_000)
    expect(timing.duration).toBe(240_000)
    // Antes: 120 s de 480 s (25%). Agora: 60 s de 240 s (25%).
    expect(timing.delay).toBe(0)
    expect(a.currentTime / timing.duration).toBeCloseTo(0.25)
    setLoopDuration(a as unknown as Animation, 480_000)
    expect(a.currentTime / timing.duration).toBeCloseTo(0.25)
  })
})
