import { Horizon, Observer } from 'astronomy-engine'
import { describe, expect, it } from 'vitest'
import { arcFor } from './geometry'
import {
  constellationName,
  galacticToEquatorial,
  limitingMagnitude,
  localSiderealDegrees,
  milkyWayStrength,
  parseConstellationMode,
  projectConstellations,
  projectMilkyWay,
  projectPlanets,
  projectStars,
  showConstellations,
  pickSpotlight,
  spotlightDelaySeconds,
  starArc,
  starLook,
  toHorizon,
} from './starfield'
import { CONSTELLATIONS, STARS } from './starData'

const SP = { lat: -23.55, lon: -46.63, city: 'São Paulo' }
const PARIS = { lat: 48.85, lon: 2.35, city: 'Paris' }
const arc = starArc(arcFor(1440, 900))
// Noite de Natal em São Paulo, 23h (UTC−3): Órion alto no nordeste.
const XMAS_NIGHT = new Date('2026-12-25T02:00:00Z')

describe('dados do céu', () => {
  it('tem as estrelas até a magnitude 5, da mais brilhante para a mais fraca, e as 88 constelações', () => {
    expect(STARS.length / 4).toBeGreaterThan(1500)
    expect(STARS[2]).toBeLessThan(-1.4) // Sírius primeiro
    for (let i = 6; i < STARS.length; i += 4) expect(STARS[i]!).toBeGreaterThanOrEqual(STARS[i - 4]!)
    expect(new Set(CONSTELLATIONS.map((c) => c.id)).size).toBeGreaterThanOrEqual(88)
  })

  it('dá o nome da constelação no idioma da página', () => {
    const ori = CONSTELLATIONS.find((c) => c.id === 'Cru')!
    expect(constellationName(ori.name, 'pt')).toBe('Cruzeiro do Sul')
    expect(constellationName(ori.name, 'en')).toBe('Southern Cross')
    expect(constellationName(ori.name, 'de')).toBe('Crux')
  })
})

describe('posição das estrelas', () => {
  it('põe no zênite a estrela com declinação igual à latitude, na passagem pelo meridiano', () => {
    expect(toHorizon(100, -23.55, 100, -23.55).altitude).toBeCloseTo(90, 5)
  })

  it('bate com a astronomy-engine para Sírius (menos de 0,5° de diferença)', () => {
    const lst = localSiderealDegrees(XMAS_NIGHT, SP.lon)
    const mine = toHorizon(STARS[0]!, STARS[1]!, lst, SP.lat)
    const ref = Horizon(XMAS_NIGHT, new Observer(SP.lat, SP.lon, 0), STARS[0]! / 15, STARS[1]!, undefined)
    expect(Math.abs(mine.altitude - ref.altitude)).toBeLessThan(0.5)
    expect(Math.abs(((mine.azimuth - ref.azimuth + 540) % 360) - 180)).toBeLessThan(0.5)
  })

  it('converte o centro da galáxia para Sagitário (AR 266,4°, dec −28,9°)', () => {
    const c = galacticToEquatorial(0, 0)
    expect(c.ra).toBeCloseTo(266.4, 1)
    expect(c.dec).toBeCloseTo(-28.94, 1)
  })
})

describe('quantas estrelas aparecem', () => {
  it('a cidade apaga quase tudo, o deserto mostra o céu inteiro, e o luar apaga as fracas', () => {
    expect(limitingMagnitude('city', 0, 1)).toBeLessThan(limitingMagnitude('mountains', 0, 1))
    expect(limitingMagnitude('dunes', 0, 1)).toBeGreaterThan(limitingMagnitude('mountains', 0, 1))
    expect(limitingMagnitude('mountains', 1, 1)).toBeLessThan(limitingMagnitude('mountains', 0, 1))
    const dunes = projectStars(XMAS_NIGHT, SP, arc, limitingMagnitude('dunes', 0, 1)).length
    const city = projectStars(XMAS_NIGHT, SP, arc, limitingMagnitude('city', 0, 1)).length
    expect(dunes).toBeGreaterThan(500)
    expect(city).toBeLessThan(80)
  })

  it('estrela mais brilhante é maior e mais forte', () => {
    expect(starLook(-1.4, 4.4).r).toBeGreaterThan(starLook(4, 4.4).r)
    expect(starLook(-1.4, 4.4).alpha).toBeGreaterThan(starLook(4, 4.4).alpha)
  })

  it('Via Láctea some na cidade e com lua cheia, e é forte no deserto', () => {
    expect(milkyWayStrength('city', 0, 1)).toBe(0)
    expect(milkyWayStrength('dunes', 0, 1)).toBe(1)
    expect(milkyWayStrength('dunes', 1, 1)).toBe(0)
    expect(milkyWayStrength('dunes', 0, 0.5)).toBe(0)
  })

  it('todas as estrelas ficam dentro da tela ou perto dela', () => {
    for (const s of projectStars(XMAS_NIGHT, SP, arc, 5)) {
      expect(s.y).toBeGreaterThanOrEqual(-1)
      expect(s.y).toBeLessThanOrEqual(arc.baseY + 1)
    }
  })
})

describe('constelações e planetas', () => {
  it('Órion aparece na noite de Natal em São Paulo, e o Cruzeiro do Sul nunca em Paris', () => {
    const sp = projectConstellations(XMAS_NIGHT, SP, arc)
    expect(sp.find((c) => c.id === 'Ori')?.label).not.toBeNull()
    for (let h = 0; h < 24; h += 3) {
      const paris = projectConstellations(new Date(XMAS_NIGHT.getTime() + h * 3_600_000), PARIS, arc)
      expect(paris.some((c) => c.id === 'Cru')).toBe(false)
    }
  })

  it('só mostra planeta acima do horizonte e mais brilhante que o limite', () => {
    const night = projectPlanets(XMAS_NIGHT, SP, arc, 4.4)
    for (const p of night) expect(p.altitude).toBeGreaterThan(0)
    expect(projectPlanets(XMAS_NIGHT, SP, arc, -6)).toEqual([])
  })

  it('a faixa da Via Láctea tem manchas acima do horizonte', () => {
    expect(projectMilkyWay(XMAS_NIGHT, SP, arc).length).toBeGreaterThan(10)
  })

  it('modo das constelações: padrão no modo interação', () => {
    expect(parseConstellationMode('x')).toBe('interaction')
    expect(parseConstellationMode('always')).toBe('always')
    expect(showConstellations('interaction', false)).toBe(false)
    expect(showConstellations('interaction', true)).toBe(true)
    expect(showConstellations('always', false)).toBe(true)
    expect(showConstellations('never', true)).toBe(false)
    expect(parseConstellationMode('sometimes')).toBe('sometimes')
    expect(showConstellations('sometimes', false)).toBe(false)
    expect(showConstellations('sometimes', true)).toBe(false)
  })
})

describe('constelação de vez em quando', () => {
  it('escolhe uma com nome à vista, sem repetir a anterior', () => {
    const shapes = [
      { id: 'Ori', label: { x: 1, y: 1 } },
      { id: 'Ori', label: null },
      { id: 'Tau', label: { x: 2, y: 2 } },
      { id: 'Lep', label: null },
    ]
    expect(pickSpotlight(shapes, 'Ori', () => 0)).toBe('Tau')
    expect(pickSpotlight(shapes, null, () => 0.99)).toBe('Tau')
    expect(pickSpotlight([{ id: 'Ori', label: { x: 0, y: 0 } }], 'Ori', () => 0.5)).toBe('Ori')
    expect(pickSpotlight([{ id: 'Lep', label: null }], null)).toBeNull()
    const size = { width: 1000, height: 800 }
    expect(pickSpotlight([{ id: 'Eri', label: { x: 980, y: 300 } }, { id: 'Ori', label: { x: 500, y: 300 } }], null, () => 0, size)).toBe('Ori')
    expect(pickSpotlight([{ id: 'Eri', label: { x: 980, y: 300 } }], null, () => 0, size)).toBeNull()
  })

  it('espera de 2 a 6 minutos entre uma e outra', () => {
    expect(spotlightDelaySeconds(() => 0)).toBe(120)
    expect(spotlightDelaySeconds(() => 1)).toBe(360)
  })
})
