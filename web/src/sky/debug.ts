import type { Landscape } from './landscapes'
import { parseHolidayOverride, type HolidayOverride } from './holidays'
import { SHOWERS } from './showers'
import { CONSTELLATION_MODES, type ConstellationMode } from './starfield'
import type { CityAgentState } from './life'

export type RareEventId =
  | 'bats'
  | 'helicopter'
  | 'train'
  | 'plane'
  | 'fireworks'
  | 'meteor'
  | 'whale'
  | 'dolphins'
  | 'boat'
  | 'ship'
  | 'fisher'
  | 'seagulls'
  | 'submarine'
  | 'ghostship'
  | 'biolum'
  | 'iceberg'
  | 'caravan'
  | 'deer'
  | 'fox'
  | 'bear'
  | 'wolf'
  | 'owl'
  | 'forestbirds'
  | 'fireflies'
  | 'sheep'
  | 'birds'
  | 'eagle'
  | 'fish'
  | 'ducks'
  | 'swan'
  | 'rowboat'
  | 'heron'
  | 'dragonfly'
  | 'goats'
  | 'tractor'
  | 'car'
  | 'balloons'
  | 'steamtrain'
  | 'hare'
  | 'horse'
  | 'swallows'
  | 'dandelion'
  | 'bullet'
  | 'metro'
  | 'freight'
  | 'steamloco'
  | 'christmastrain'
  | 'mainttrain'
  | 'cropcircle'
  | 'dustdevil'
  | 'fennec'
  | 'lizard'
  | 'scarab'
  | 'vultures'
  | 'ufo'
  | 'aurora'
  | 'polarbear'
  | 'arcticfox'
  | 'calving'
  | 'snowowl'
  | 'crows'
  // Efeitos da cena, em qualquer paisagem (Debug da Cena › Efeitos).
  | 'gust'
  | 'lightning'
  | 'mist'
  | 'santa'

export interface RareEventTrigger {
  seq: number
  kind: RareEventId
}

const UFO = { id: 'ufo', label: 'OVNI 👽' } as const

/** Efeitos que valem em qualquer paisagem: forçam na hora o que normalmente depende do tempo e da hora. */
export const SCENE_EFFECTS: readonly { id: RareEventId; label: string }[] = [
  { id: 'gust', label: 'Rajada de vento' },
  { id: 'lightning', label: 'Raio' },
  { id: 'mist', label: 'Neblina no vale' },
]

/** Datas comemorativas: valem em qualquer paisagem (o Papai Noel só aparece de noite; os fogos, a qualquer hora). */
export const FESTIVE_EVENTS: readonly { id: RareEventId; label: string }[] = [
  { id: 'santa', label: 'Papai Noel 🎅' },
  { id: 'fireworks', label: 'Fogos' },
  { id: 'bats', label: 'Morcegos 🦇' },
]

export const RARE_EVENTS_BY_LANDSCAPE: Record<Landscape, readonly { id: RareEventId; label: string }[]> = {
  city: [
    { id: 'helicopter', label: 'Helicóptero' },
    { id: 'train', label: 'Trem aéreo' },
    { id: 'plane', label: 'Avião' },
    { id: 'meteor', label: 'Meteoro' },
    UFO,
  ],
  sea: [
    { id: 'whale', label: 'Baleia' },
    { id: 'dolphins', label: 'Golfinhos' },
    { id: 'boat', label: 'Barco' },
    { id: 'ship', label: 'Navio' },
    { id: 'fisher', label: 'Pesqueiro' },
    { id: 'seagulls', label: 'Gaivotas' },
    { id: 'submarine', label: 'Submarino' },
    { id: 'ghostship', label: 'Fantasma' },
    { id: 'biolum', label: 'Biolum.' },
    { id: 'iceberg', label: 'Iceberg' },
    { id: 'meteor', label: 'Meteoro' },
    UFO,
  ],
  lake: [
    { id: 'fish', label: 'Peixe' },
    { id: 'ducks', label: 'Patos' },
    { id: 'swan', label: 'Cisne' },
    { id: 'rowboat', label: 'Barco' },
    { id: 'heron', label: 'Garça' },
    { id: 'dragonfly', label: 'Libélulas' },
    { id: 'fireflies', label: 'Vaga-lumes' },
    { id: 'meteor', label: 'Meteoro' },
    UFO,
  ],
  mountains: [
    { id: 'eagle', label: 'Águia' },
    { id: 'goats', label: 'Cabras' },
    { id: 'meteor', label: 'Meteoro' },
    UFO,
  ],
  hills: [
    { id: 'sheep', label: 'Ovelhas' },
    { id: 'tractor', label: 'Trator' },
    { id: 'car', label: 'Carro' },
    { id: 'balloons', label: 'Balões' },
    { id: 'steamtrain', label: 'Trem a vapor' },
    { id: 'hare', label: 'Lebre' },
    { id: 'cropcircle', label: 'Círculo no trigo' },
    { id: 'birds', label: 'Bando em V' },
    { id: 'crows', label: 'Corvos no espantalho' },
    { id: 'meteor', label: 'Meteoro' },
    UFO,
  ],
  dunes: [
    { id: 'caravan', label: 'Caravana' },
    { id: 'dustdevil', label: 'Redemoinho' },
    { id: 'fennec', label: 'Feneco' },
    { id: 'lizard', label: 'Lagarto' },
    { id: 'scarab', label: 'Escaravelho' },
    { id: 'vultures', label: 'Urubus' },
    { id: 'meteor', label: 'Meteoro' },
    UFO,
  ],
  forest: [
    { id: 'deer', label: 'Cervo' },
    { id: 'fox', label: 'Raposa' },
    { id: 'bear', label: 'Urso' },
    { id: 'wolf', label: 'Lobo' },
    { id: 'owl', label: 'Coruja' },
    { id: 'forestbirds', label: 'Pássaros' },
    { id: 'fireflies', label: 'Vaga-lumes' },
    { id: 'meteor', label: 'Meteoro' },
    UFO,
  ],
  field: [
    { id: 'horse', label: 'Cavalo' },
    { id: 'hare', label: 'Lebre' },
    { id: 'swallows', label: 'Andorinhas' },
    { id: 'dandelion', label: 'Dente-de-leão' },
    { id: 'fireflies', label: 'Vaga-lumes' },
    { id: 'meteor', label: 'Meteoro' },
    UFO,
  ],
  station: [
    { id: 'bullet', label: 'Trem-bala' },
    { id: 'metro', label: 'Metrô' },
    { id: 'freight', label: 'Carga' },
    { id: 'steamloco', label: 'Maria-Fumaça' },
    { id: 'christmastrain', label: 'Trem Natal' },
    { id: 'mainttrain', label: 'Manutenção' },
    { id: 'meteor', label: 'Meteoro' },
    UFO,
  ],
  glacier: [
    { id: 'aurora', label: 'Aurora boreal' },
    { id: 'polarbear', label: 'Urso-polar' },
    { id: 'arcticfox', label: 'Raposa-do-ártico' },
    { id: 'snowowl', label: 'Coruja-das-neves' },
    { id: 'calving', label: 'Gelo caindo' },
    { id: 'meteor', label: 'Meteoro' },
    UFO,
  ],
}

export interface DebugOverrides {
  cpu: number | null
  traffic: number | null
  agents: CityAgentState | null
  moonPhase: number | null
  meteorsOften: boolean
  /** `?holiday=`: força uma data comemorativa (ou nenhuma). */
  holiday: HolidayOverride
  /** `?constellations=never|sometimes|interaction|always`: força as linhas das constelações; null segue a opção. */
  constellations: ConstellationMode | null
  /** `?eclipse=solar|lunar`: eclipse total agora, onde estiver o sol ou a lua. */
  eclipse: 'solar' | 'lunar' | null
  /** `?shower=perseids` (id de SHOWERS): chuva de meteoros no pico. */
  shower: string | null
  /** `?supermoon=1`: lua no perigeu (disco maior). */
  supermoon: boolean
  /** `?iss=1`: uma passagem de mentira da ISS a cada 90 s. */
  iss: boolean
  /** `?analemma=1`: desenha o 8 do sol nesta hora do relógio. */
  analemma: boolean
}

/** Fração iluminada (0 a 1) a partir do ângulo de fase lunar em graus (0 = nova, 180 = cheia). */
export function moonIlluminationForAngle(angle: number): number {
  return (1 - Math.cos((((angle % 360) + 360) % 360) * (Math.PI / 180))) / 2
}

/**
 * O modo debug fica ativo automaticamente fora do DeskWeb.app real (sem ponte ou com `version === 'mock'` do `npm run dev`),
 * a menos que `?debug=0`. Dentro do DeskWeb.app real, só aparece se `?debug=1` (ou `?debug`).
 */
export function isDebugEnabled(search: string, appVersion: string | null | undefined): boolean {
  const params = new URLSearchParams(search)
  const raw = params.get('debug')
  if (raw === '0') return false
  if (params.has('debug')) return true
  const isRealApp = Boolean(appVersion && appVersion !== 'mock')
  return !isRealApp
}

export function parseDebugOverrides(search: string): DebugOverrides {
  const params = new URLSearchParams(search)
  const cpuRaw = params.has('cpu') ? Number.parseFloat(params.get('cpu')!) : Number.NaN
  const trafficRaw = params.has('traffic') ? Number.parseFloat(params.get('traffic')!) : Number.NaN
  const moonRaw = params.has('moon') ? Number.parseFloat(params.get('moon')!) : Number.NaN
  const agentsRaw = params.get('agents')

  return {
    cpu: Number.isFinite(cpuRaw) ? Math.min(100, Math.max(0, cpuRaw)) : null,
    traffic: Number.isFinite(trafficRaw) ? Math.min(1, Math.max(0, trafficRaw)) : null,
    agents: agentsRaw === 'working' || agentsRaw === 'waiting' || agentsRaw === 'idle' ? agentsRaw : null,
    moonPhase: Number.isFinite(moonRaw) ? ((moonRaw % 360) + 360) % 360 : null,
    meteorsOften: params.get('meteors') === 'often',
    holiday: parseHolidayOverride(params.get('holiday')),
    constellations: CONSTELLATION_MODES.find((m) => m === params.get('constellations')) ?? null,
    eclipse: params.get('eclipse') === 'solar' || params.get('eclipse') === 'lunar' ? (params.get('eclipse') as 'solar' | 'lunar') : null,
    shower: SHOWERS.find((s) => s.id === params.get('shower'))?.id ?? null,
    supermoon: params.get('supermoon') === '1',
    iss: params.get('iss') === '1',
    analemma: params.get('analemma') === '1',
  }
}

/** Aplica alterações na query string removendo chaves com valor `null` ou vazio. */
export function patchSearch(currentSearch: string, patch: Record<string, string | null | undefined>): string {
  const params = new URLSearchParams(currentSearch)
  for (const [key, value] of Object.entries(patch)) {
    if (value === null || value === undefined || value === '') params.delete(key)
    else params.set(key, value)
  }
  const str = params.toString()
  return str ? `?${str}` : ''
}

/** Lugares de teste do Debug da Cena (`?lat=&lon=&city=`): latitudes que mostram o céu bem diferente. */
export const TEST_PLACES = [
  { id: 'poa', city: 'Porto Alegre', lat: -30.03, lon: -51.23 },
  { id: 'quito', city: 'Quito', lat: -0.18, lon: -78.47 },
  { id: 'oslo', city: 'Oslo', lat: 59.91, lon: 10.75 },
  { id: 'tromso', city: 'Tromsø', lat: 69.65, lon: 18.96 },
] as const
