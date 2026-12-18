import { describe, expect, it } from 'vitest'
import { LAYER_POINTS } from './landscapes'
import {
  CROP_COLORS,
  HILL_FARM_X,
  UFO_CHANCE,
  UFO_CHECK_SECONDS,
  agentActivity,
  curveY,
  groundY,
  isNewYear,
  litByCpu,
  makeBurst,
  hillRoad,
  hillRoadPoints,
  hillViaduct,
  polylineLength,
  roadVehicleLimit,
  tractorPath,
  makeFlowers,
  makeHillFields,
  makeTufts,
  makeUfo,
  momentsFor,
  networkTrafficLevel,
  parseSeason,
  seasonFor,
  shouldSpawnUfo,
  walkFrames,
} from './life'

describe('estação', () => {
  it('inverte no hemisfério sul', () => {
    const july = new Date(2026, 6, 15)
    expect(seasonFor(july, 45)).toBe('summer')
    expect(seasonFor(july, -23.5)).toBe('winter')
    expect(seasonFor(new Date(2026, 3, 10), -23.5)).toBe('autumn')
    expect(seasonFor(new Date(2026, 11, 25), -23.5)).toBe('summer')
  })

  it('lê a estação da URL', () => {
    expect(parseSeason('autumn')).toBe('autumn')
    expect(parseSeason('verão')).toBeNull()
  })
})

describe('Réveillon', () => {
  it('só perto da meia-noite da virada', () => {
    expect(isNewYear(new Date(2026, 11, 31, 23, 55))).toBe(true)
    expect(isNewYear(new Date(2027, 0, 1, 0, 20))).toBe(true)
    expect(isNewYear(new Date(2026, 11, 31, 23, 40))).toBe(false)
    expect(isNewYear(new Date(2027, 0, 1, 1, 0))).toBe(false)
    expect(isNewYear(new Date(2026, 5, 1, 0, 10))).toBe(false)
  })
})

describe('momentos do dia', () => {
  it('amanhecer, entardecer e dia', () => {
    expect(momentsFor(-4, true)).toEqual({ day: false, dawn: true, dusk: false })
    expect(momentsFor(5, false)).toEqual({ day: true, dawn: false, dusk: true })
    expect(momentsFor(50, false)).toEqual({ day: true, dawn: false, dusk: false })
  })
})

describe('chão das camadas', () => {
  it('passa pelos pontos da curva', () => {
    for (const [x, y] of LAYER_POINTS.hills![2]!) expect(groundY('hills', 2, x)).toBeCloseTo(y, 1)
    expect(groundY('mountains', 0, 120)).toBeCloseTo(81.6, 1) // entre (95,96) e (140,70), em linha reta
  })

  it('fica entre os pontos vizinhos numa curva suave', () => {
    const y = curveY([[0, 100], [100, 50], [200, 100]], 50)
    expect(y).toBeGreaterThan(50)
    expect(y).toBeLessThan(100)
  })

  it('sem curva conhecida, null', () => {
    expect(groundY('sea', 0, 100)).toBeNull()
  })

  it('quem anda segue o chão do começo ao fim', () => {
    const frames = walkFrames('dunes', 1, 600, 900, 10)
    expect(frames).toHaveLength(11)
    expect(frames[0]!.x).toBe(600)
    expect(frames[10]!.x).toBe(900)
    for (const f of frames) expect(f.y).toBeCloseTo(groundY('dunes', 1, f.x)!, 5)
  })
})

describe('campo', () => {
  it('capim cobre a largura, sempre igual', () => {
    const tufts = makeTufts()
    expect(tufts.length).toBeGreaterThan(40)
    expect(tufts[0]!.x).toBeLessThan(30)
    expect(tufts.at(-1)!.x).toBeGreaterThan(1400)
    expect(makeTufts()).toEqual(tufts)
  })

  it('mais flores na primavera que no inverno', () => {
    expect(makeFlowers('spring').length).toBeGreaterThan(makeFlowers('winter').length * 4)
    for (const f of makeFlowers('winter')) expect(f.color).toBe('#ffffff')
  })
})

describe('cidade e fogos', () => {
  it('mais CPU, mais janelas acesas', () => {
    const ranks = Array.from({ length: 200 }, (_, i) => i / 200)
    const lit = (cpu: number) => ranks.filter((r) => litByCpu(r, cpu)).length
    expect(lit(0)).toBe(30)
    expect(lit(100)).toBe(150)
    expect(lit(50)).toBeGreaterThan(lit(10))
    expect(lit(250)).toBe(lit(100))
  })

  it('tráfego de rede vira intensidade de trânsito de 0 a 1', () => {
    expect(networkTrafficLevel(null)).toBe(0)
    expect(networkTrafficLevel(5_000)).toBe(0)
    expect(networkTrafficLevel(500_000)).toBeGreaterThan(0.3)
    expect(networkTrafficLevel(500_000)).toBeLessThan(0.8)
    expect(networkTrafficLevel(25_000_000)).toBe(1)
  })

  it('prioriza agentes trabalhando sobre esperando e inativos', () => {
    expect(agentActivity(undefined)).toBe('idle')
    expect(agentActivity([{ state: 'done' }, { state: 'idle' }])).toBe('idle')
    expect(agentActivity([{ state: 'done' }, { state: 'waiting' }])).toBe('waiting')
    expect(agentActivity([{ state: 'waiting' }, { state: 'working' }])).toBe('working')
  })

  it('fogos ficam no alto da tela', () => {
    for (let i = 0; i < 50; i++) {
      const b = makeBurst(i, 1440, 900)
      expect(b.x).toBeGreaterThan(0)
      expect(b.x).toBeLessThan(1440)
      expect(b.y).toBeLessThan(900 * 0.45)
      expect(b.sparks.length).toBeGreaterThanOrEqual(18)
    }
  })

  it('OVNI: sorteio raro (1 ou 2 por semana com o Mac ligado à noite) e paira acima da paisagem', () => {
    const meanHours = UFO_CHECK_SECONDS / 3600 / UFO_CHANCE
    // Uma noite fechada tem umas 9 h: a média fica entre 3 e 7 noites inteiras.
    expect(meanHours).toBeGreaterThanOrEqual(3 * 9)
    expect(meanHours).toBeLessThanOrEqual(7 * 9)
    const perNight = 1 - (1 - UFO_CHANCE) ** ((9 * 3600) / UFO_CHECK_SECONDS)
    expect(perNight).toBeLessThan(0.3)

    expect(shouldSpawnUfo(() => UFO_CHANCE * 0.5)).toBe(true)
    expect(shouldSpawnUfo(() => UFO_CHANCE + 0.01)).toBe(false)

    for (let i = 0; i < 30; i++) {
      const u = makeUfo(i, 1440, 900)
      expect(u.x).toBeGreaterThanOrEqual(1440 * 0.18)
      expect(u.x).toBeLessThanOrEqual(1440 * 0.82)
      expect(u.y).toBeGreaterThanOrEqual(900 * 0.26)
      expect(u.y).toBeLessThanOrEqual(900 * 0.5)
    }
  })
})


describe('Colinas: campos e estrada', () => {
  it('lotes nas três camadas, sem cultura repetida lado a lado, e cores para cada estação', () => {
    const fields = makeHillFields()
    for (const layer of [0, 1, 2] as const) expect(fields.filter((f) => f.layer === layer).length).toBeGreaterThan(8)
    for (const f of fields) expect(f.d).toMatch(/^M-?[\d.]+ [\d.]+( L-?[\d.]+ [\d.]+)+ Z$/)
    // Determinístico: mesma colcha a cada carregamento
    expect(makeHillFields().map((f) => f.d)).toEqual(fields.map((f) => f.d))
    for (const season of ['spring', 'summer', 'autumn', 'winter'] as const) {
      expect(Object.keys(CROP_COLORS[season]).sort()).toEqual(['bloom', 'grass', 'meadow', 'plough', 'wheat'])
    }
  })

  it('a estrada termina na crista, junto da fazenda', () => {
    const d = hillRoad()
    const last = d.split(' L').at(-1)!.split(' ').map(Number)
    expect(last[0]).toBeCloseTo(HILL_FARM_X - 18)
    expect(last[1]! - groundY('hills', 1, last[0]!)!).toBeCloseTo(1, 0)
  })
})

describe('Colinas: movimento', () => {
  it('mais veículos na estrada com mais tráfego, de 1 a 4', () => {
    expect(roadVehicleLimit(0)).toBe(1)
    expect(roadVehicleLimit(null)).toBe(2)
    expect(roadVehicleLimit(1)).toBe(4)
    expect(roadVehicleLimit(5)).toBe(4)
  })

  it('estrada e trator seguem o chão; o comprimento soma os trechos', () => {
    const road = hillRoadPoints()
    expect(road[0]!.y).toBeGreaterThan(road.at(-1)!.y)
    for (const p of tractorPath()) expect(p.y - groundY('hills', 2, p.x)!).toBeCloseTo(9, 0)
    expect(polylineLength([{ x: 0, y: 0 }, { x: 3, y: 4 }, { x: 3, y: 10 }])).toBe(11)
  })
})

describe('Colinas: viaduto de pedra', () => {
  it('liga as duas encostas na altura do tabuleiro, com arcos só onde há vão', () => {
    const v = hillViaduct()
    expect(groundY('hills', 1, v.left)!).toBeGreaterThan(v.deck)
    expect(groundY('hills', 1, v.left - 2)!).toBeLessThanOrEqual(v.deck)
    expect(groundY('hills', 1, v.right)!).toBeGreaterThan(v.deck)
    expect(v.right - v.left).toBeGreaterThan(200)
    expect(v.arches.length).toBeGreaterThan(3)
    for (const a of v.arches) expect(a.ground - v.deck - a.r).toBeGreaterThan(7.9)
    // O trem some atrás da crista dos dois lados, antes de chegar à borda da tela
    expect(v.hideLeft).toBeGreaterThan(0)
    expect(v.hideRight).toBeLessThan(1440)
    expect(groundY('hills', 1, v.hideLeft)!).toBeLessThanOrEqual(v.deck - 13)
    expect(groundY('hills', 1, v.hideRight)!).toBeLessThanOrEqual(v.deck - 13)
  })
})
