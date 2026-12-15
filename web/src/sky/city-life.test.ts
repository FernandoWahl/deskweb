import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { createApp, h, nextTick, ref } from 'vue'
import LandLife from './LandLife.vue'
import DunesLife from './DunesLife.vue'
import { desertWeather } from './desert'
import SkyLandscape from './SkyLandscape.vue'
import SkyLife from './SkyLife.vue'
import { CITY_STATION_X, makeCity, silhouettes } from './landscapes'
import type { RareEventTrigger } from './debug'
import { lastUfoVisit } from './ufoTrace'

const COLORS = ['#3b4d6b', '#26344d', '#162033'] as const
const LAYERS = silhouettes('city')!

describe('Cidade — Fase 2 (vida diurna e noturna)', () => {
  beforeEach(() => {
    vi.useFakeTimers()
    if (!Element.prototype.animate) {
      Element.prototype.animate = (() => ({ onfinish: null, cancel: () => {} })) as unknown as typeof Element.prototype.animate
    }
  })

  afterEach(() => {
    vi.useRealTimers()
  })

  it('SkyLandscape: slot mid fica na frente das janelas de mid e atrás da camada front', () => {
    const el = document.createElement('div')
    const app = createApp({
      render: () =>
        h(
          SkyLandscape,
          {
            landscape: 'city',
            colors: COLORS,
            night: 1,
            reflection: null,
            paused: false,
            width: 1440,
            height: 900,
          },
          {
            mid: () => h('g', { class: 'slot-mid-probe' }),
          },
        ),
    })
    app.mount(el)

    const children = [...el.querySelector('svg')!.children]
    const midWinIdx = children.findIndex((n) => (n.getAttribute('class') || '').includes('city-windows mid'))
    const slotMidIdx = children.findIndex((n) => (n.getAttribute('class') || '').includes('slot-mid-probe'))
    const frontWinIdx = children.findIndex((n) => (n.getAttribute('class') || '').includes('city-windows front'))

    expect(midWinIdx).toBeGreaterThan(0)
    expect(slotMidIdx).toBeGreaterThan(midWinIdx)
    expect(frontWinIdx).toBeGreaterThan(slotMidIdx + 1) // path front fica entre slot-mid e front-windows
    app.unmount()
  })

  it('LandLife back: desenha guindaste nos prédios ao fundo, sem ponte estaiada', () => {
    const el = document.createElement('div')
    const app = createApp({
      render: () =>
        h('svg', [
          h(LandLife, {
            landscape: 'city',
            part: 'back',
            layers: LAYERS,
            colors: COLORS,
            night: 0.9,
            moments: { day: false, dawn: false, dusk: false },
            season: 'summer',
            wind: 0.2,
            snowy: false,
            width: 1440,
            paused: false,
          }),
        ]),
    })
    app.mount(el)

    expect(el.querySelector('.city-bridge')).toBeNull()
    expect(el.querySelector('.city-crane')).not.toBeNull()
    expect(el.querySelector('.crane-beacon')).not.toBeNull()
    app.unmount()
  })

  it('LandLife mid: desenha viaduto, estação elevada iluminada, vapor e trem que para na estação', async () => {
    let capturedFrames: Keyframe[] = []
    Element.prototype.animate = ((frames: Keyframe[]) => {
      capturedFrames = frames
      return { onfinish: null, cancel: () => {} }
    }) as unknown as typeof Element.prototype.animate

    const el = document.createElement('div')
    const app = createApp({
      render: () =>
        h('svg', [
          h(LandLife, {
            landscape: 'city',
            part: 'mid',
            layers: LAYERS,
            colors: COLORS,
            night: 0.95,
            moments: { day: false, dawn: true, dusk: false },
            season: 'winter',
            wind: 0.3,
            snowy: false,
            width: 1440,
            paused: false,
            often: true,
          }),
        ]),
    })
    app.mount(el)

    expect(el.querySelector('.city-viaduct')).not.toBeNull()
    expect(el.querySelector('.city-station')).not.toBeNull()
    expect(el.querySelector('.station-glow')).not.toBeNull()
    expect(el.querySelectorAll('.city-steam').length).toBeGreaterThanOrEqual(2)

    await vi.advanceTimersByTimeAsync(7000)
    await nextTick()

    expect(el.querySelector('.city-train')).not.toBeNull()
    expect(el.querySelectorAll('.city-train .train-window').length).toBeGreaterThanOrEqual(8)

    // Verifica que os keyframes do trem têm uma parada estacionária (mesmo transform em 2 keyframes seguidos com intervalo de espera)
    const hasStationStop = capturedFrames.some(
      (f, i) =>
        i > 0 &&
        f.transform === capturedFrames[i - 1]!.transform &&
        (f.offset ?? 0) - (capturedFrames[i - 1]!.offset ?? 0) >= 0.1,
    )
    expect(hasStationStop).toBe(true)
    app.unmount()
  })

  it('LandLife front: avenida fica acima da área do Dock e funciona de dia e à noite', () => {
    const mountFront = (night: number) => {
      const el = document.createElement('div')
      const app = createApp({
        render: () =>
          h('svg', [
            h(LandLife, {
              landscape: 'city',
              part: 'front',
              layers: LAYERS,
              colors: COLORS,
              night,
              moments: { day: night === 0, dawn: false, dusk: false },
              season: 'summer',
              wind: 0.15,
              snowy: false,
              width: 1440,
              paused: false,
            }),
          ]),
      })
      app.mount(el)
      return { el, app }
    }

    const dayView = mountFront(0)
    expect(dayView.el.querySelectorAll('.car').length).toBeGreaterThan(0)
    const dayRectY = Number(dayView.el.querySelector('.car rect')!.getAttribute('y'))
    expect(dayRectY).toBeGreaterThanOrEqual(250)
    expect(dayRectY).toBeLessThanOrEqual(272)
    dayView.app.unmount()

    const nightView = mountFront(1)
    expect(nightView.el.querySelectorAll('.car').length).toBeGreaterThan(0)
    expect(nightView.el.querySelectorAll('.streetlight-glow').length).toBeGreaterThanOrEqual(8)
    nightView.app.unmount()
  })

  it('Avião da cidade: de dia mostra rastro; ao anoitecer (mesmo no meio do voo) apaga o rastro e pisca as luzes', async () => {
    const night = ref(0)
    const el = document.createElement('div')
    const app = createApp({
      render: () =>
        h(SkyLandscape, {
          landscape: 'city',
          colors: COLORS,
          night: night.value,
          reflection: null,
          paused: false,
          width: 1440,
          height: 900,
          often: true,
        }),
    })
    app.mount(el)

    // De dia claro (night = 0): avião diurno com rastro de condensação, sem luzes noturnas
    await vi.advanceTimersByTimeAsync(7000)
    await nextTick()
    expect(el.querySelector('.plane .contrail')).not.toBeNull()
    expect(el.querySelector('.plane .beacon')).toBeNull()
    expect(el.querySelector('.plane .strobe')).toBeNull()

    // Anoiteceu no meio do voo (ex.: transição ou speed=300): rastro some e luzes piscam
    night.value = 0.85
    await nextTick()
    expect(el.querySelector('.plane .contrail')).toBeNull()
    expect(el.querySelector('.plane .beacon')).not.toBeNull()
    expect(el.querySelector('.plane .strobe')).not.toBeNull()

    // No crepúsculo escuro (night = 0.35), também usa as luzes piscando e nunca o avião diurno
    night.value = 0.35
    await nextTick()
    expect(el.querySelector('.plane .contrail')).toBeNull()
    expect(el.querySelector('.plane .beacon')).not.toBeNull()

    app.unmount()
  })

  it('Fase 4: clicar num prédio alterna as janelas dele (aceso -> apagado -> normal) e levanta pássaros', async () => {
    const city = makeCity()
    // Escolhe um prédio da camada mid que tenha janelas acesas e apagadas
    const targetBlock = city.blocks[1].find((b) => {
      const ws = city.windows.filter((w) => w.layer === 1 && w.x >= b.x && w.x <= b.x + b.w)
      return ws.some((w) => w.lit) && ws.some((w) => !w.lit)
    })!
    const blockWindowsTotal = city.windows.filter(
      (w) => w.layer === 1 && w.x >= targetBlock.x && w.x <= targetBlock.x + targetBlock.w,
    ).length

    const el = document.createElement('div')
    const app = createApp({
      render: () =>
        h(SkyLandscape, {
          landscape: 'city',
          colors: COLORS,
          night: 1,
          reflection: null,
          paused: false,
          width: 1440,
          height: 900,
        }),
    })
    app.mount(el)

    const svg = el.querySelector('svg.land')!
    const countLitInBlock = () =>
      [...el.querySelectorAll('.city-windows.mid .window')].filter((r) => {
        const rx = Number(r.getAttribute('x'))
        return rx >= targetBlock.x && rx <= targetBlock.x + targetBlock.w
      }).length

    const initialCount = countLitInBlock()
    const clickX = targetBlock.x + targetBlock.w / 2
    const clickY = targetBlock.bodyTop + 6

    // 1º clique: acende todas as janelas daquele prédio e levanta pássaros do telhado
    svg.dispatchEvent(new MouseEvent('click', { clientX: clickX, clientY: clickY }))
    await nextTick()
    expect(countLitInBlock()).toBe(blockWindowsTotal)
    expect(el.querySelectorAll('.roof-bird').length).toBeGreaterThanOrEqual(3)

    // 2º clique: apaga todas as janelas daquele prédio
    svg.dispatchEvent(new MouseEvent('click', { clientX: clickX, clientY: clickY }))
    await nextTick()
    expect(countLitInBlock()).toBe(0)

    // 3º clique: volta ao estado original
    svg.dispatchEvent(new MouseEvent('click', { clientX: clickX, clientY: clickY }))
    await nextTick()
    expect(countLitInBlock()).toBe(initialCount)

    app.unmount()
  })

  it('Fase 4: clicar na estação despacha o trem na hora; agentes trabalhando ativam trem expresso de 5 vagões e tráfego aumenta carros', async () => {
    const trainSignal = ref(0)
    let onStationClick = () => {
      trainSignal.value++
    }

    const el = document.createElement('div')
    const app = createApp({
      render: () =>
        h(
          SkyLandscape,
          {
            landscape: 'city',
            colors: COLORS,
            night: 0.9,
            reflection: null,
            paused: false,
            width: 1440,
            height: 900,
            onCallTrain: () => onStationClick(),
          },
          {
            mid: () =>
              h(LandLife, {
                landscape: 'city',
                part: 'mid',
                layers: LAYERS,
                colors: COLORS,
                night: 0.9,
                moments: { day: false, dawn: false, dusk: false },
                season: 'summer',
                wind: 0.2,
                snowy: false,
                width: 1440,
                paused: false,
                agentState: 'working',
                trainSignal: trainSignal.value,
              }),
            front: () =>
              h(LandLife, {
                landscape: 'city',
                part: 'front',
                layers: LAYERS,
                colors: COLORS,
                night: 0.9,
                moments: { day: false, dawn: false, dusk: false },
                season: 'summer',
                wind: 0.2,
                snowy: false,
                width: 1440,
                paused: false,
                traffic: 1,
              }),
          },
        ),
    })
    app.mount(el)

    // Sem avançar o relógio, ainda não há trem
    expect(el.querySelector('.city-train')).toBeNull()

    // Clica exatamente na estação aérea -> trem expresso de 5 vagões (20 janelas) aparece imediatamente!
    const svg = el.querySelector('svg.land')!
    svg.dispatchEvent(new MouseEvent('click', { clientX: CITY_STATION_X, clientY: 176 }))
    await nextTick()

    expect(el.querySelector('.city-train')).not.toBeNull()
    expect(el.querySelectorAll('.city-train .train-window')).toHaveLength(20)
    expect(el.querySelector('.station-board.working')).not.toBeNull()

    // Tráfego de rede no máximo coloca mais veículos na avenida (14 em vez dos 6 de repouso)
    expect(el.querySelectorAll('.city-avenue .car').length).toBeGreaterThanOrEqual(12)

    app.unmount()
  })

  it('Árvores urbanas na praça da estação mudam de cor com a estação do ano e ganham neve no inverno', () => {
    const mountSeason = (season: 'spring' | 'summer' | 'autumn' | 'winter', snowy = false) => {
      const el = document.createElement('div')
      const app = createApp({
        render: () =>
          h('svg', [
            h(LandLife, {
              landscape: 'city',
              part: 'front',
              layers: LAYERS,
              colors: COLORS,
              night: 0,
              moments: { day: true, dawn: false, dusk: false },
              season,
              wind: 0.15,
              snowy,
              width: 1440,
              paused: false,
            }),
          ]),
      })
      app.mount(el)
      return { el, app }
    }

    const summer = mountSeason('summer')
    const autumn = mountSeason('autumn')
    const winterSnow = mountSeason('winter', true)

    const summerTrees = summer.el.querySelectorAll('.city-park .park-tree')
    expect(summerTrees.length).toBeGreaterThanOrEqual(5)

    const summerCanopy = summer.el.querySelector('.park-canopy')?.getAttribute('fill')
    const autumnCanopy = autumn.el.querySelector('.park-canopy')?.getAttribute('fill')
    expect(summerCanopy).toBeTruthy()
    expect(autumnCanopy).toBeTruthy()
    expect(summerCanopy).not.toBe(autumnCanopy)

    expect(winterSnow.el.querySelectorAll('.park-snow').length).toBeGreaterThan(0)

    summer.app.unmount()
    autumn.app.unmount()
    winterSnow.app.unmount()
  })

  it('Heliponto e helicóptero raro: pousa/decola no prédio alto quando disparado como evento raro', async () => {
    const rareEvent = ref<{ seq: number; kind: 'helicopter' } | null>(null)
    const el = document.createElement('div')
    const app = createApp({
      render: () =>
        h('svg', [
          h(LandLife, {
            landscape: 'city',
            part: 'mid',
            layers: LAYERS,
            colors: COLORS,
            night: 0.9,
            moments: { day: false, dawn: false, dusk: false },
            season: 'summer',
            wind: 0.2,
            snowy: false,
            width: 1440,
            paused: false,
            rareEvent: rareEvent.value,
          }),
        ]),
    })
    app.mount(el)

    // Heliponto está sempre no topo do arranha-céu, mas o helicóptero começa ausente
    expect(el.querySelector('.city-helipad')).not.toBeNull()
    expect(el.querySelector('.city-helicopter')).toBeNull()

    // Simula disparo manual de evento raro pelo menu de debug
    rareEvent.value = { seq: 1, kind: 'helicopter' }
    await nextTick()

    expect(el.querySelector('.city-helicopter')).not.toBeNull()
    app.unmount()
  })

  it('OVNI aparece em qualquer paisagem quando sorteado ou disparado pelo debug, com feixe de luz', async () => {
    for (const landscape of ['city', 'field', 'mountains'] as const) {
      const rareEvent = ref<{ seq: number; kind: 'ufo' } | null>(null)
      const el = document.createElement('div')
      const app = createApp({
        render: () =>
          h(SkyLife, {
            landscape,
            moments: { day: false, dawn: false, dusk: false },
            night: 1,
            season: 'summer',
            newYear: false,
            wet: false,
            width: 1440,
            height: 900,
            paused: false,
            rareEvent: rareEvent.value,
          }),
      })
      app.mount(el)

      expect(el.querySelector('.ufo')).toBeNull()
      rareEvent.value = { seq: 1, kind: 'ufo' }
      await nextTick()

      expect(el.querySelector('.ufo')).not.toBeNull()
      expect(el.querySelector('.ufo-beam')).not.toBeNull()
      app.unmount()
    }
  })
})

describe('Montanhas: vida', () => {
  const mount = (part: 'back' | 'mid' | 'front', extra: Record<string, unknown>, rare = ref<{ seq: number; kind: 'goats' } | null>(null)) => {
    const el = document.createElement('div')
    const app = createApp({
      render: () =>
        h('svg', [
          h(LandLife, {
            landscape: 'mountains',
            part,
            layers: silhouettes('mountains'),
            colors: COLORS,
            night: 0,
            moments: { day: true, dawn: false, dusk: false },
            season: 'summer',
            wind: 0.2,
            snowy: false,
            width: 1440,
            paused: false,
            rareEvent: rare.value,
            ...extra,
          }),
        ]),
    })
    app.mount(el)
    return { el, app, rare }
  }

  beforeEach(() => {
    if (!Element.prototype.animate) {
      Element.prototype.animate = (() => ({ onfinish: null, cancel: () => {} })) as unknown as typeof Element.prototype.animate
    }
  })

  it('teleférico no fundo: uma cabine, duas com agentes trabalhando', () => {
    const calm = mount('back', {})
    expect(calm.el.querySelectorAll('.cable-car')).toHaveLength(1)
    calm.app.unmount()
    const busy = mount('back', { agentState: 'working' })
    expect(busy.el.querySelectorAll('.cable-car')).toHaveLength(2)
    busy.app.unmount()
  })

  it('lanternas de trilheiros só à noite', () => {
    const day = mount('mid', {})
    expect(day.el.querySelector('.trail-lamp')).toBeNull()
    day.app.unmount()

    const night = mount('mid', { night: 1, moments: { day: false, dawn: false, dusk: false } })
    expect(night.el.querySelectorAll('.trail-lamp')).toHaveLength(2)
    night.app.unmount()
  })

  it('cabana com fumaça e cabras pelo debug na encosta da frente', async () => {
    const front = mount('front', {})
    expect(front.el.querySelectorAll('.steam-puff').length).toBeGreaterThan(0)
    const before = front.el.querySelectorAll('g[opacity="0"]').length
    front.rare.value = { seq: 1, kind: 'goats' }
    await nextTick()
    expect(front.el.querySelectorAll('g[opacity="0"]').length).toBe(before + 1)
    front.app.unmount()
  })
})

describe('Colinas: eventos raros e ligação com o Mac', () => {
  const mountHills = (part: 'back' | 'mid' | 'front', extra: Record<string, unknown> = {}) => {
    const rare = ref<RareEventTrigger | null>(null)
    const el = document.createElement('div')
    const app = createApp({
      render: () =>
        h('svg', [
          h(LandLife, {
            landscape: 'hills',
            part,
            layers: silhouettes('hills'),
            colors: COLORS,
            night: 0,
            moments: { day: true, dawn: false, dusk: false },
            season: 'summer',
            wind: 0.2,
            snowy: false,
            width: 1440,
            paused: false,
            rareEvent: rare.value,
            ...extra,
          }),
        ]),
    })
    app.mount(el)
    return { el, app, rare }
  }

  beforeEach(() => {
    if (!Element.prototype.animate) {
      Element.prototype.animate = (() => ({ onfinish: null, cancel: () => {} })) as unknown as typeof Element.prototype.animate
    }
    window.localStorage.removeItem('deskweb.sky.ufoVisit')
    lastUfoVisit.value = null
  })

  it('viaduto sempre no vale; trem a vapor e círculo no trigo vêm pelo debug', async () => {
    const mid = mountHills('mid')
    expect(mid.el.querySelector('.hill-viaduct')).not.toBeNull()
    mid.app.unmount()

    // O trem fica atrás da colina do meio (camada do fundo), para surgir de trás da encosta
    const back = mountHills('back')
    expect(back.el.querySelectorAll('.hill-steam-train g[opacity="0"]')).toHaveLength(0)
    back.rare.value = { seq: 1, kind: 'steamtrain' }
    await nextTick()
    expect(back.el.querySelectorAll('.hill-steam-train g[opacity="0"]')).toHaveLength(1)
    back.app.unmount()

    const front = mountHills('front')
    expect(front.el.querySelector('.crop-circle')).toBeNull()
    front.rare.value = { seq: 2, kind: 'cropcircle' }
    await nextTick()
    expect(front.el.querySelector('.crop-circle')).not.toBeNull()
    front.app.unmount()
  })

  it('corvos no espantalho: quatro pousados, o espantalho dá o tranco e eles voam; no inverno não vêm', async () => {
    const front = mountHills('front')
    expect(front.el.querySelector('.crows')).toBeNull()
    front.rare.value = { seq: 3, kind: 'crows' }
    await nextTick()
    expect(front.el.querySelectorAll('.crows .crow')).toHaveLength(4)
    expect(front.el.querySelector('.scarecrow-body.jolt')).not.toBeNull()
    front.app.unmount()

    const winter = mountHills('front', { season: 'winter' })
    winter.rare.value = { seq: 4, kind: 'crows' }
    await nextTick()
    expect(winter.el.querySelector('.crows')).toBeNull()
    winter.app.unmount()
  })

  it('lanterna do celeiro pisca em âmbar com agente esperando', () => {
    const waiting = mountHills('mid', { agentState: 'waiting' })
    expect(waiting.el.querySelector('.barn-wait')).not.toBeNull()
    waiting.app.unmount()
    const idle = mountHills('mid', { agentState: 'idle' })
    expect(idle.el.querySelector('.barn-wait')).toBeNull()
    idle.app.unmount()
  })
})

describe('Dunas: vida e clima de deserto', () => {
  const NOON = { hour: 13, day: true, cpu: null, rainRecently: false }
  const mountDunes = (part: 'back' | 'mid' | 'front', extra: Record<string, unknown> = {}) => {
    const rare = ref<RareEventTrigger | null>(null)
    const el = document.createElement('div')
    const app = createApp({
      render: () =>
        h('svg', [
          h(DunesLife, {
            part,
            layers: silhouettes('dunes'),
            colors: COLORS,
            night: 0,
            moments: { day: true, dawn: false, dusk: false },
            wind: 0.2,
            width: 1440,
            paused: false,
            hour: 13,
            desert: desertWeather(null, NOON),
            sunX: 300,
            rareEvent: rare.value,
            ...extra,
          }),
        ]),
    })
    app.mount(el)
    return { el, app, rare }
  }

  beforeEach(() => {
    if (!Element.prototype.animate) {
      Element.prototype.animate = (() => ({ onfinish: null, cancel: () => {} })) as unknown as typeof Element.prototype.animate
    }
  })

  it('miragem ao meio-dia no fundo; sombra nas faces pelo lado do sol', () => {
    const back = mountDunes('back')
    expect(back.el.querySelector('.mirage')).not.toBeNull()
    expect(back.el.querySelector('.dune-shade')).not.toBeNull()
    back.app.unmount()
    const night = mountDunes('back', { sunX: null, night: 1, moments: { day: false, dawn: false, dusk: false }, desert: desertWeather(null, { ...NOON, day: false }) })
    expect(night.el.querySelector('.mirage')).toBeNull()
    expect(night.el.querySelector('.dune-shade')).toBeNull()
    night.app.unmount()
  })

  it('oásis e acampamento no meio; fogueira com agentes trabalhando, lampião âmbar esperando', () => {
    const idle = mountDunes('mid', { agentState: 'idle' })
    expect(idle.el.querySelector('.oasis .palm')).not.toBeNull()
    expect(idle.el.querySelector('.flame')).toBeNull()
    idle.app.unmount()
    const working = mountDunes('mid', { agentState: 'working' })
    expect(working.el.querySelector('.flame')).not.toBeNull()
    working.app.unmount()
    const waiting = mountDunes('mid', { agentState: 'waiting' })
    expect(waiting.el.querySelector('.lantern-wait')).not.toBeNull()
    waiting.app.unmount()
  })

  it('caravana com condutor, três camelos e filhote, pelo debug; abaixada na tempestade de areia', async () => {
    const mid = mountDunes('mid')
    expect(mid.el.querySelector('.caravan')).toBeNull()
    mid.rare.value = { seq: 1, kind: 'caravan' }
    await nextTick()
    expect(mid.el.querySelectorAll('.caravan > g')).toHaveLength(5)
    expect(mid.el.querySelectorAll('.caravan .leg').length).toBeGreaterThanOrEqual(18)
    mid.app.unmount()

    const storm = mountDunes('mid', { desert: { ...desertWeather(null, NOON), sandstorm: true } })
    expect(storm.el.querySelector('.resting')).not.toBeNull()
    expect(storm.el.querySelector('.flame')).toBeNull()
    storm.app.unmount()
  })

  it('bichos da frente e redemoinho vêm pelo debug; flores só depois da chuva', async () => {
    const front = mountDunes('front')
    expect(front.el.querySelector('.bloom')).toBeNull()
    front.rare.value = { seq: 1, kind: 'fennec' }
    await nextTick()
    expect(front.el.querySelector('.fox')).not.toBeNull()
    front.rare.value = { seq: 2, kind: 'lizard' }
    await nextTick()
    expect(front.el.querySelector('.pushups')).not.toBeNull()
    front.rare.value = { seq: 3, kind: 'scarab' }
    await nextTick()
    expect(front.el.querySelector('.beetle')).not.toBeNull()
    front.app.unmount()

    const mid = mountDunes('mid')
    mid.rare.value = { seq: 4, kind: 'dustdevil' }
    await nextTick()
    expect(mid.el.querySelector('.devil')).not.toBeNull()
    mid.app.unmount()

    const bloom = mountDunes('front', { desert: desertWeather(null, { ...NOON, rainRecently: true }) })
    expect(bloom.el.querySelectorAll('.bloom .petal').length).toBeGreaterThan(20)
    bloom.app.unmount()
  })
})
