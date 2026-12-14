import { describe, expect, it } from 'vitest'
import { createApp, h } from 'vue'
import SkyLandscape from './SkyLandscape.vue'
import {
  CITY_STATION_X,
  mountainShadePath,
  LANDSCAPES,
  LAKE_SHORE,
  SEA_HORIZON,
  makeCity,
  makeFireflies,
  parseLandscape,
  silhouettes,
  smoothLine,
  waveBand,
} from './landscapes'

/** Menor y (ponto mais alto) que aparece num caminho SVG. */
function numbers(d: string) {
  return [...d.matchAll(/-?\d+(?:\.\d+)?/g)].map((m) => Number(m[0]))
}

describe('paisagens', () => {
  it('lê o nome vindo da URL ou dos ajustes', () => {
    expect(parseLandscape('sea')).toBe('sea')
    expect(parseLandscape('vulcão')).toBeNull()
    expect(parseLandscape(undefined)).toBeNull()
  })

  it('toda silhueta tem três camadas fechadas e números válidos', () => {
    for (const id of LANDSCAPES) {
      const layers = silhouettes(id)
      if (!layers) continue
      expect(layers).toHaveLength(3)
      for (const d of layers) {
        expect(d.endsWith('Z')).toBe(true)
        expect(numbers(d).every(Number.isFinite)).toBe(true)
      }
    }
    expect(silhouettes('sea')).toBeNull()
    expect(silhouettes('lake')).toBeNull()
  })

  it('a camada da frente cobre a faixa de informações (≥ 140 px de baixo)', () => {
    for (const id of LANDSCAPES) {
      const front = silhouettes(id)?.[2]
      if (!front) continue
      // Toda base visível da frente fica a no máximo y = 200 (340 − 140); os picos podem subir mais.
      const ys = numbers(front).filter((_, i) => i % 2 === 1)
      expect(Math.max(...ys.filter((y) => y < 340))).toBeLessThanOrEqual(207)
    }
    expect(SEA_HORIZON).toBeLessThan(200)
    expect(LAKE_SHORE).toBeLessThanOrEqual(200)
  })

  it('curva suave começa e termina nos pontos dados', () => {
    const d = smoothLine([[0, 10], [50, 0], [100, 10]])
    expect(d.startsWith('M0 10')).toBe(true)
    expect(d.endsWith('100 10')).toBe(true)
  })

  it('onda se repete a cada 1440 (desliza sem emenda)', () => {
    const d = waveBand(200, 5, 240)
    expect(d).toContain(' 1440 200')
    expect(d).toContain(' 2880 200')
  })

  it('cidade: janelas nas três camadas e em três tons, algumas acesas e algumas piscando', () => {
    const city = makeCity()
    const { windows } = city
    expect(windows.length).toBeGreaterThan(150)
    expect(windows.length).toBeLessThan(1500)
    expect(windows.some((w) => w.lit)).toBe(true)
    expect(windows.some((w) => !w.lit)).toBe(true)
    expect(windows.some((w) => w.period > 0)).toBe(true)

    // Três camadas de profundidade e três tons de luz
    for (const layer of [0, 1, 2] as const) {
      expect(windows.some((w) => w.layer === layer)).toBe(true)
    }
    for (const tone of ['warm', 'soft', 'cool'] as const) {
      expect(windows.some((w) => w.tone === tone)).toBe(true)
    }

    // Janelas da frente ficam só nos andares altos, sem invadir a faixa de informações embaixo
    for (const w of windows.filter((w) => w.layer === 2)) {
      expect(w.y).toBeLessThanOrEqual(232)
    }

    // Nenhuma janela fica fora do corpo sólido do seu prédio (nem em vãos ou chanfros)
    for (const w of windows) {
      const inside = city.blocks[w.layer].some(
        (b) => w.x >= b.x + 2 && w.x + w.width <= b.x + b.w - 2 && w.y >= b.bodyTop + 2,
      )
      expect(inside).toBe(true)
    }

    expect(makeCity()).toEqual(city) // mesma cidade a cada carregamento
  })

  it('cidade: skyline tem topos variados (diagonais), vãos entre prédios e luzes de antena', () => {
    const { layers, beacons, blocks } = makeCity()

    // Vãos (ruas/frestas) reais entre alguns prédios em cada camada
    for (const layerBlocks of blocks) {
      const hasGap = layerBlocks.some((b, i) => i > 0 && b.x > layerBlocks[i - 1]!.x + layerBlocks[i - 1]!.w)
      expect(hasGap).toBe(true)
    }

    // Prédios da frente na faixa da estação elevada são baixos (top >= 186), deixando a estação desimpedida
    const frontNearStation = blocks[2].filter(
      (b) => b.x + b.w > CITY_STATION_X - 70 && b.x < CITY_STATION_X + 70,
    )
    expect(frontNearStation.length).toBeGreaterThan(0)
    for (const b of frontNearStation) {
      expect(b.top).toBeGreaterThanOrEqual(186)
    }

    // Pelo menos back e mid têm segmentos diagonais (telhados inclinados/chanfrados)
    for (const d of [layers[0], layers[1]]) {
      const nums = numbers(d)
      const pts: [number, number][] = []
      for (let i = 0; i + 1 < nums.length; i += 2) pts.push([nums[i]!, nums[i + 1]!])
      const hasDiagonal = pts.some((p, i) => i > 0 && p[0] !== pts[i - 1]![0] && p[1] !== pts[i - 1]![1])
      expect(hasDiagonal).toBe(true)
    }

    // Beacons vermelhos no topo de antenas/torres em back e mid
    expect(beacons.length).toBeGreaterThanOrEqual(5)
    expect(beacons.length).toBeLessThanOrEqual(16)
    expect(beacons.some((b) => b.layer === 0)).toBe(true)
    expect(beacons.some((b) => b.layer === 1)).toBe(true)
    for (const b of beacons) {
      expect(b.x).toBeGreaterThan(10)
      expect(b.x).toBeLessThan(1430)
      expect(b.y).toBeGreaterThan(20)
      expect(b.y).toBeLessThan(145)
      expect(b.period).toBeGreaterThan(1.5)
    }
  })

  it('vagalumes ficam perto do chão', () => {
    for (const f of makeFireflies()) {
      expect(f.bottom).toBeLessThan(175) // o campo sobe ~150 px; voam rente a ele
      expect(f.left).toBeGreaterThanOrEqual(0)
      expect(f.left).toBeLessThanOrEqual(100)
    }
  })

  it('SkyLandscape: desenha janelas nas 3 camadas em ordem de profundidade, 3 tons e beacons à noite', () => {
    const el = document.createElement('div')
    const app = createApp({
      render: () =>
        h(SkyLandscape, {
          landscape: 'city',
          colors: ['#1c2438', '#141a29', '#0d111c'],
          night: 1,
          reflection: null,
          paused: false,
          width: 1440,
          height: 900,
        }),
    })
    app.mount(el)

    // Três grupos de janelas por profundidade
    expect(el.querySelectorAll('.city-windows.back .window').length).toBeGreaterThan(10)
    expect(el.querySelectorAll('.city-windows.mid .window').length).toBeGreaterThan(20)
    expect(el.querySelectorAll('.city-windows.front .window').length).toBeGreaterThan(5)

    // Três tons visuais de janela
    expect(el.querySelectorAll('.window.warm').length).toBeGreaterThan(0)
    expect(el.querySelectorAll('.window.soft').length).toBeGreaterThan(0)
    expect(el.querySelectorAll('.window.cool').length).toBeGreaterThan(0)

    // Luzes vermelhas de aviso nas antenas e skyglow noturno atrás dos prédios
    expect(el.querySelectorAll('.city-beacon').length).toBeGreaterThanOrEqual(5)
    expect(el.querySelector('.city-skyglow')).not.toBeNull()

    // Ordem do pintor no SVG: skyglow -> back-path -> back-windows -> mid-path -> mid-windows -> front-path -> front-windows
    const svgChildren = [...el.querySelector('svg')!.children].map(
      (n) => n.getAttribute('class') || n.tagName.toLowerCase(),
    )
    const skyglowIdx = svgChildren.findIndex((c) => c.includes('city-skyglow'))
    const firstPathIdx = svgChildren.findIndex((c) => c === 'path')
    const backWinIdx = svgChildren.findIndex((c) => c.includes('city-windows back'))
    const midWinIdx = svgChildren.findIndex((c) => c.includes('city-windows mid'))
    const frontWinIdx = svgChildren.findIndex((c) => c.includes('city-windows front'))
    expect(skyglowIdx).toBeGreaterThan(0)
    expect(firstPathIdx).toBeGreaterThan(skyglowIdx)
    expect(backWinIdx).toBeGreaterThan(firstPathIdx)
    expect(midWinIdx).toBeGreaterThan(backWinIdx + 1)
    expect(frontWinIdx).toBeGreaterThan(midWinIdx + 1)

    app.unmount()
  })
})

describe('montanhas: faces na sombra', () => {
  it('uma faceta por pico com vale fundo à direita, começando no pico', () => {
    const d = mountainShadePath([[0, 100], [50, 40], [80, 60], [100, 55], [140, 110], [200, 90]])
    // Pico (50,40) desce até o vale (80,60): 20 de queda → faceta; (100,55) desce até (140,110) → outra
    expect(d.match(/M/g)).toHaveLength(2)
    expect(d.startsWith('M50 40 L80 60')).toBe(true)
    expect(mountainShadePath([[0, 50], [10, 45], [20, 52]])).toBe('')
  })
})
