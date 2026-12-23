<script setup lang="ts">
// O que vive dentro da paisagem (no SVG 1440×340), em três alturas: `back` logo depois da camada do fundo,
// `mid` depois da do meio e `front` por cima de tudo. Objetos parados ficam no chão de cada camada;
// quem anda (ovelhas, cervo, barco, patos) passa de vez em quando.
// O SVG estica na largura da tela: `scale(sx 1)` desfaz isso para os bichos não ficarem largos.
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue'
import { vFinished } from './finished'
import { gustLean } from './gust'
import { mixHex } from './scene'
import MusicNotes from './MusicNotes.vue'
import type { Festive } from './holidays'
import XmasLights from './XmasLights.vue'
import Bunting from './Bunting.vue'
import EasterEggs from './EasterEggs.vue'
import EasterBunny from './EasterBunny.vue'
import Serpentine from './Serpentine.vue'
import Pumpkin from './Pumpkin.vue'
import XmasTree from './XmasTree.vue'
import XmasWreath from './XmasWreath.vue'
import { CITY_STATION_X, LAYER_POINTS, makeCity, mountainShadePath, type Landscape } from './landscapes'
import type { RareEventTrigger } from './debug'
import {
  CROP_COLORS,
  HILL_FARM_X,
  MOUNTAIN_CABIN_X,
  hillRoad,
  hillRoadPoints,
  hillViaduct,
  makeHillFields,
  polylineLength,
  roadVehicleLimit,
  tractorPath,
  type Crop,
  groundY,
  walkFrames,
  type CityAgentState,
  type Moments,
  type Season,
} from './life'
import { useRecurring, useSmoothAnimation } from './recurring'
import { hasCropCircle, lastUfoVisit, recordUfoVisit } from './ufoTrace'

const props = defineProps<{
  landscape: Landscape
  part: 'back' | 'mid' | 'front'
  /** Caminhos das três camadas, quando a paisagem é de silhuetas. */
  layers: readonly [string, string, string] | null
  colors: readonly [string, string, string]
  night: number
  moments: Moments
  season: Season
  /** 0 a 1. */
  wind: number
  /** Rajada de vento (SkyScene): moinho mais rápido, pipa puxada. */
  gust?: boolean
  /** Neve no chão (clima) ou picos nevados (inverno). */
  snowy: boolean
  /** Largura da tela: desfaz o esticado do SVG. */
  width: number
  paused: boolean
  often?: boolean
  /** Nível de tráfego da rede do Mac (0 a 1): aumenta o movimento de veículos na avenida. */
  traffic?: number
  /** Sessões de agentes de IA: 'working' liga o trem expresso de 5 vagões; 'waiting' pulsa o placar em âmbar. */
  agentState?: CityAgentState
  /** Incrementado ao clicar na estação ou no viaduto para chamar um trem na hora. */
  trainSignal?: number
  /** Disparo manual de evento raro vindo do menu de debug. */
  rareEvent?: RareEventTrigger | null
  /** Música tocando no Mac: notas saem da casa. */
  music?: boolean
  /** Datas comemorativas (enfeites de Natal na temporada, brilho dos fogos no Réveillon). */
  festive?: Festive
  /** Hora local (0 a 23): as janelas da fazenda apagam tarde da noite. */
  hour?: number
  /** Cobertura de nuvens (0 a 1): sombras de nuvem passando nas colinas em dias parcialmente nublados. */
  cloudCover?: number
  /** Uso de CPU do Mac (0 a 100): o moinho gira mais rápido e a chaminé solta mais fumaça. */
  cpu?: number | null
  /** Chovendo ou logo depois da chuva: poças brilhando na estrada. */
  puddles?: boolean
}>()

const layerIndex = { back: 0, mid: 1, front: 2 }[props.part]
const sx = computed(() => 1440 / Math.max(1, props.width))
const is = (landscape: Landscape, part: typeof props.part) => props.landscape === landscape && props.part === part
const day = computed(() => props.moments.day)
const dark = computed(() => Math.min(1, props.night * 1.4))
const uid = Math.random().toString(36).slice(2, 8)

// ——— Quem anda ———
interface WalkFrame {
  x: number
  y: number
  offset?: number
  easing?: string
}

interface Walk {
  id: number
  frames: WalkFrame[]
  duration: number
  /** Indo para a esquerda: o desenho vira. */
  flip: boolean
}

const played = new WeakSet<Element>()
function play(el: unknown, walk: Walk, done: () => void) {
  if (!(el instanceof Element) || played.has(el)) return
  played.add(el)
  const last = walk.frames.length - 1
  const frames = walk.frames.map((p, i) => ({
    transform: `translate(${p.x}px, ${p.y}px)`,
    opacity: i === 0 || i === last ? 0 : 1,
    offset: p.offset ?? i / last,
    ...(p.easing ? { easing: p.easing } : {}),
  }))
  const animation = el.animate(frames, {
    duration: walk.duration * 1000,
    easing: 'linear',
    fill: 'forwards',
  })
  animation.onfinish = done
}

function useWalker(active: () => boolean, delay: (first: boolean) => number, make: () => Omit<Walk, 'id'>) {
  const walk = ref<Walk | null>(null)
  let count = 0
  useRecurring(
    () => active() && !props.paused,
    (first) => (props.often ? 3 + Math.random() * 3 : delay(first)),
    () => {
      if (!walk.value) walk.value = { ...make(), id: ++count }
    },
  )
  return walk
}

const between = (min: number, max: number) => min + Math.random() * (max - min)
const route = (landscape: Landscape, layer: 0 | 1 | 2, length: number, margin = 60) => {
  const toRight = Math.random() < 0.5
  const start = between(margin, 1440 - margin - length)
  const [from, to] = toRight ? [start, start + length] : [start + length, start]
  return { frames: walkFrames(landscape, layer, from, to), flip: !toRight }
}
const trainStopRoute = (y: number, stationX: number, sxVal: number, carsCount = 4, pad = 185) => {
  const toRight = Math.random() < 0.5
  const dir = toRight ? 1 : -1
  const [from, to] = toRight ? [-pad, 1440 + pad] : [1440 + pad, -pad]
  // Alinha o centro dos vagões (-(carsCount-1)*25 .. +23.6 no espaço local escalado por sx) com a estação
  const rear = -(carsCount - 1) * 25
  const centerOffset = -(rear + 23.6) / 2
  const stopX = stationX + dir * centerOffset * sxVal
  const brakeDist = 180
  const span = Math.abs(to - from)
  const hold = 0.14 // ~4 s parado na plataforma
  const move = 0.96 - hold
  const fracBefore = Math.abs(stopX - from) / span
  const tArrive = 0.02 + move * fracBefore
  const tApproach = Math.max(0.05, tArrive - (move * (brakeDist * 1.45)) / span)
  const tDepart = tArrive + hold
  const tCruise = Math.min(0.95, tDepart + (move * (brakeDist * 1.45)) / span)

  const frames: WalkFrame[] = [
    { x: from, y, offset: 0 },
    { x: from + dir * 20, y, offset: 0.02, easing: 'linear' },
    {
      x: stopX - dir * brakeDist,
      y,
      offset: Number(tApproach.toFixed(4)),
      easing: 'cubic-bezier(0.15, 0.6, 0.35, 1)',
    },
    { x: stopX, y, offset: Number(tArrive.toFixed(4)), easing: 'linear' },
    {
      x: stopX,
      y,
      offset: Number(tDepart.toFixed(4)),
      easing: 'cubic-bezier(0.55, 0, 0.85, 0.45)',
    },
    {
      x: stopX + dir * brakeDist,
      y,
      offset: Number(tCruise.toFixed(4)),
      easing: 'linear',
    },
    { x: to - dir * 20, y, offset: 0.98 },
    { x: to, y, offset: 1 },
  ]
  return { frames, flip: !toRight }
}

// Ovelhas de dia nas colinas.
const sheep = useWalker(
  () => is('hills', 'front') && day.value,
  (first) => (first ? between(20, 60) : between(60, 160)),
  () => ({ ...route('hills', 2, 180), duration: 55 }),
)
// Cabras-monteses de dia na encosta da frente das montanhas.
const goats = useWalker(
  () => is('mountains', 'front') && day.value,
  (first) => (first ? between(20, 70) : between(90, 240)),
  () => ({ ...route('mountains', 2, 150), duration: 70 }),
)
// ——— Colinas: estrada, trator e pipa ———
interface Vehicle extends Walk {
  kind: 'car' | 'bike'
  color: string
}
const CAR_COLORS = ['#c94f3d', '#3d6fc9', '#e0c25a', '#eef0f2', '#4a8a5a']
const roadPoints = hillRoadPoints()
const vehicles = ref<Vehicle[]>([])
let vehicleId = 0
function makeVehicle(): Vehicle {
  const up = Math.random() < 0.5
  const bike = day.value && Math.random() < 0.25
  return {
    id: ++vehicleId,
    kind: bike ? 'bike' : 'car',
    color: CAR_COLORS[Math.floor(Math.random() * CAR_COLORS.length)]!,
    frames: up ? roadPoints : [...roadPoints].reverse(),
    duration: bike ? 42 : between(16, 22),
    flip: !up,
  }
}
/** Mais tráfego na rede do Mac, mais gente na estrada (até 4 de uma vez, saindo com mais frequência). */
useRecurring(
  () => is('hills', 'mid') && !props.paused,
  (first) => (props.often ? 3 + Math.random() * 3 : first ? between(3, 10) : between(8, 24) * (1.3 - Math.min(1, props.traffic ?? 0.25))),
  () => {
    if (vehicles.value.length < roadVehicleLimit(props.traffic)) vehicles.value = [...vehicles.value, makeVehicle()]
  },
)
const doneVehicle = (id: number) => (vehicles.value = vehicles.value.filter((v) => v.id !== id))

// Trator arando uma faixa da colina da frente, de dia (menos no inverno); deixa a terra escura atrás.
const tractorPts = tractorPath()
const furrowPath = `M${tractorPts.map((p) => `${p.x} ${p.y + 1}`).join(' L')}`
const furrowLength = Math.ceil(polylineLength(tractorPts))
const TRACTOR_SECONDS = 75
const tractor = useWalker(
  () => is('hills', 'front') && day.value && !props.snowy && props.season !== 'winter',
  // Agentes trabalhando: o trator não para (sai de novo logo depois de terminar a faixa).
  (first) => (props.agentState === 'working' ? (first ? between(3, 8) : between(10, 25)) : first ? between(15, 60) : between(120, 300)),
  () => ({ frames: tractorPts, duration: TRACTOR_SECONDS, flip: false }),
)
// Trem a vapor cruzando o viaduto de pedra do vale (raro, de dia e à noite).
const viaduct = hillViaduct()
/** Comprimento da composição (locomotiva + 9 vagões) em unidades da caixa. */
const steamTrainLength = computed(() => 145 * 0.9 * sx.value)
/** Surge de trás da colina de um lado, cruza o viaduto e some atrás da colina do outro (desenhado antes da camada do meio). */
const steamTrainWalk = (duration: number) => {
  const toRight = Math.random() < 0.5
  const dir = toRight ? 1 : -1
  const [start, end] = toRight ? [viaduct.hideLeft, viaduct.hideRight] : [viaduct.hideRight, viaduct.hideLeft]
  const a = start - dir * 12
  const b = end + dir * (steamTrainLength.value + 12)
  const y = viaduct.deck
  return {
    frames: [
      { x: a, y, offset: 0 },
      { x: a + dir, y, offset: 0.005 },
      { x: b - dir, y, offset: 0.995 },
      { x: b, y, offset: 1 },
    ],
    duration,
    flip: !toRight,
  }
}
const steamTrain = useWalker(
  () => is('hills', 'back'),
  (first) => (first ? between(60, 240) : between(300, 720)),
  () => steamTrainWalk(40),
)
const stonePuffs = Array.from({ length: 5 }, (_, k) => ({
  delay: k * 0.6,
  r: 1 + k * 0.5,
}))
// Lebre saltando pelos lotes da frente (manhã, dia e fim de tarde).
const hare = useWalker(
  () => is('hills', 'front') && props.night < 0.6 && !props.snowy,
  (first) => (first ? between(60, 200) : between(180, 480)),
  () => ({ ...route('hills', 2, 240), duration: 13 }),
)
// Crianças descendo de trenó a encosta da frente, com neve de dia.
const sled = useWalker(
  () => is('hills', 'front') && props.snowy && day.value,
  (first) => (first ? between(5, 20) : between(20, 45)),
  () => ({
    frames: walkFrames('hills', 2, 1105, 880, 16).map((p, k, all) => ({
      ...p,
      y: p.y + 6,
      offset: (k / (all.length - 1)) ** 0.6,
    })),
    duration: 9,
    flip: true,
  }),
)
const furrow = ref<number | null>(null)
watch(
  () => tractor.value?.id,
  (id) => {
    if (id) furrow.value = id
  },
)
const furrowDone = (animationName: string) => {
  if (animationName.includes('furrow-fade')) furrow.value = null
}

// Trem elevado na cidade (de dia e à noite), com parada na estação aérea e modo expresso para agentes.
const VIADUCT_Y = 181
const expressTrain = computed(() => props.agentState === 'working')
const trainCarOffsets = computed(() => (expressTrain.value ? [0, -25, -50, -75, -100] : [0, -25, -50, -75]))
const makeTrainWalk = () => ({
  ...trainStopRoute(VIADUCT_Y, CITY_STATION_X, sx.value, trainCarOffsets.value.length),
  duration: expressTrain.value ? 23 : 28,
})
const train = useWalker(
  () => is('city', 'mid'),
  (first) => (expressTrain.value ? (first ? between(3, 8) : between(10, 24)) : first ? between(5, 14) : between(22, 52)),
  makeTrainWalk,
)
let manualTrainId = 10_000
watch(
  () => props.trainSignal,
  (sig, prev) => {
    if (is('city', 'mid') && sig && sig !== prev && !train.value && !props.paused) {
      train.value = { ...makeTrainWalk(), id: ++manualTrainId }
    }
  },
)

// ——— Eventos rápidos ———
interface Spot {
  id: number
  x: number
  y: number
}
function useSpot(active: () => boolean, delay: (first: boolean) => number, make: () => Omit<Spot, 'id'>) {
  const spot = ref<Spot | null>(null)
  let count = 0
  useRecurring(
    () => active() && !props.paused,
    (first) => (props.often ? 3 + Math.random() * 3 : delay(first)),
    () => {
      if (!spot.value) spot.value = { ...make(), id: ++count }
    },
  )
  return spot
}
// Helicóptero pousando e decolando de um heliponto (cidade, bem raro).
const helicopter = useSpot(
  () => is('city', 'mid'),
  (first) => (first ? between(90, 240) : between(240, 540)),
  () => ({ x: Math.random() < 0.5 ? 1 : -1, y: 0 }),
)

let manualRareId = 50_000
watch(
  () => props.rareEvent?.seq,
  () => {
    const kind = props.rareEvent?.kind
    if (!kind) return
    const id = ++manualRareId
    if (kind === 'helicopter' && is('city', 'mid')) helicopter.value = { id, x: Math.random() < 0.5 ? 1 : -1, y: 0 }
    else if (kind === 'train' && is('city', 'mid')) train.value = { ...makeTrainWalk(), id }
    else if (kind === 'sheep' && is('hills', 'front')) sheep.value = { ...route('hills', 2, 180), duration: 40, id }
    else if (kind === 'steamtrain' && is('hills', 'back')) steamTrain.value = { ...steamTrainWalk(22), id }
    else if (kind === 'hare' && is('hills', 'front')) hare.value = { ...route('hills', 2, 240), duration: 11, id }
    else if (kind === 'cropcircle' && is('hills', 'front')) recordUfoVisit()
    else if (kind === 'crows' && is('hills', 'front')) startCrows(id)
    else if (kind === 'tractor' && is('hills', 'front')) tractor.value = { frames: tractorPts, duration: 40, flip: false, id }
    else if (kind === 'car' && is('hills', 'mid')) vehicles.value = [...vehicles.value, { ...makeVehicle(), id }]
    else if (kind === 'goats' && is('mountains', 'front')) goats.value = { ...route('mountains', 2, 150), duration: 40, id }
  },
)

// ——— Mapas de lugar ———
const cabin = {
  x: MOUNTAIN_CABIN_X,
  y: groundY('mountains', 2, MOUNTAIN_CABIN_X)!,
}
const windmill = { x: 360, y: groundY('hills', 2, 360)! }

// ——— Colinas: colcha de lotes, estrada, árvores na crista e fazenda ———
const hillFields = makeHillFields()
const fieldsByLayer = ([0, 1, 2] as const).map((l) => hillFields.filter((f) => f.layer === l))
/** Quanto a cor da cultura aparece: menos ao longe (perspectiva do ar) e quase nada à noite. */
const FIELD_STRENGTH = [0.28, 0.38, 0.46]
function fieldFill(crop: Crop, layer: number) {
  const tone = props.snowy ? (crop === 'plough' ? '#cfd4de' : '#eef2f8') : CROP_COLORS[props.season][crop]
  return mixHex(props.colors[layer]!, tone, FIELD_STRENGTH[layer]! * (1 - props.night * 0.85))
}
const hedge = (layer: number) => mixHex(props.colors[layer]!, '#24381f', 0.4 * (1 - props.night * 0.7))
const road = hillRoad()
const roadColor = computed(() => mixHex(props.colors[1], props.snowy ? '#e4e8ef' : '#d4bd8f', 0.6 * (1 - props.night * 0.85)))
const fencePosts = Array.from({ length: 13 }, (_, i) => 600 + i * 18).map((x) => ({ x, y: groundY('hills', 1, x)! }))
/** Poucas árvores isoladas na crista, como ciprestes. */
const ridgeTrees = [
  { layer: 0 as const, x: 772, h: 14 },
  { layer: 0 as const, x: 818, h: 10 },
  { layer: 1 as const, x: 318, h: 20 },
  { layer: 2 as const, x: 1150, h: 30 },
].map((t) => ({ ...t, y: groundY('hills', t.layer, t.x)! }))
/** No outono as árvores da crista ficam alaranjadas. */
const treeColor = (layer: number) => mixHex(props.colors[layer]!, props.season === 'autumn' ? '#c06a2c' : '#21402a', 0.55 * (1 - props.night * 0.75))
/** Sombra comprida de manhã (para a direita) e no fim da tarde (para a esquerda), curta ao meio-dia. */
const treeShadow = computed(() => (props.moments.dawn ? 1 : props.moments.dusk ? -1 : 0))
const farm = {
  barn: { x: HILL_FARM_X + 26, y: groundY('hills', 1, HILL_FARM_X + 26)! },
  house: { x: HILL_FARM_X, y: groundY('hills', 1, HILL_FARM_X)! },
}
const barnRed = computed(() => mixHex(props.colors[1], '#b0452f', 0.75 * (1 - props.night * 0.8)))
const farmRoof = computed(() => mixHex(props.colors[1], '#4a3a33', 0.7 * (1 - props.night * 0.8)))
const whitewash = (layer: number) => mixHex(props.colors[layer]!, '#efe6d2', 0.75 * (1 - props.night * 0.8))
/** Janelas da casa acendem uma a uma no crepúsculo; tarde da noite só fica a da varanda. */
const houseWindows = computed(() => {
  const h = props.hour ?? 20
  const late = h >= 23 || h < 5
  return [0.18, 0.32, 0.46].map((threshold, i) => props.night > threshold && !(late && i > 0) && !(i === 2 && h >= 22))
})
const millWindow = computed(() => props.night > 0.4 && !((props.hour ?? 20) >= 0 && (props.hour ?? 20) < 5))
const farmPuffs = Array.from({ length: 4 }, (_, k) => ({
  delay: k * 1.35,
  r: 0.9 + k * 0.45,
}))
/** Pás do moinho: paradas sem vento, disparam com vento forte. */
const cpuLoad = computed(() => Math.min(1, Math.max(0, (props.cpu ?? 0) / 100)))
/** Pás do moinho: vento real, mais rápido com a CPU do Mac alta (usa playbackRate contínuo, sem travar ou resetar). */
const millStill = computed(() => props.wind < 0.04 && cpuLoad.value < 0.5)
const millEl = ref<SVGGElement | null>(null)
const millRate = computed(() => (props.paused || millStill.value ? 0 : (0.3 + props.wind * 4) * (1 + cpuLoad.value * 1.6) * (props.gust ? 1.7 : 1)))
useSmoothAnimation(millEl, [{ transform: 'rotate(0deg)' }, { transform: 'rotate(360deg)' }], 12_000, () => millRate.value)
/** Fumaça da casa: mais forte no inverno e com a CPU alta. */
const farmSmoke = computed(() => Math.min(0.9, (props.season === 'winter' || props.snowy ? 0.65 : props.night > 0.5 ? 0.55 : 0.4) + cpuLoad.value * 0.3))
const roadPuddles = [5, 11, 17].map((i) => roadPoints[i]!)
const puddleSheen = computed(() => mixHex('#cfe3f2', '#e8eefc', props.night))
const snowman = { x: 640, y: groundY('hills', 2, 640)! + 14 }
/** Círculo na plantação: aparece de dia depois de uma visita do OVNI. */
const cropCircle = { x: 1250, y: groundY('hills', 2, 1250)! + 18 }
const showCropCircle = computed(() => {
  void props.hour
  return day.value && !props.snowy && hasCropCircle(lastUfoVisit.value)
})
const harvest = computed(() => !props.snowy && (props.season === 'summer' || props.season === 'autumn'))
const hayBales = [520, 546, 574, 1236, 1262].map((x, i) => ({
  x,
  y: groundY('hills', 2, x)! + 12 + (i % 2) * 6,
}))
const scarecrow = { x: 1010, y: groundY('hills', 2, 1010)! + 20 }
/** Páscoa nas Colinas: coelho e ovos no primeiro plano, entre os fardos e o espantalho. */
const easterHill = { x: 820, y: groundY('hills', 2, 820)! + 16 }
const scarecrowUp = computed(() => props.season !== 'winter' && !props.snowy)
/**
 * Corvos no espantalho: pousados nos braços, no chapéu e no chão, ciscando; o espantalho dá um tranco
 * com o vento e eles se assustam e voam para longe, cada um para um lado, diminuindo até sumir no horizonte.
 * `dx`/`dy`: onde cada um some.
 */
const CROWS = [
  { x: -5, y: -12.4, dx: -46, dy: -92, delay: 0 },
  { x: 4.6, y: -12.4, dx: 58, dy: -100, delay: 0.12 },
  { x: 0.4, y: -21.2, dx: 14, dy: -112, delay: 0.24 },
  { x: -10, y: 0, dx: -84, dy: -78, delay: 0.06 },
] as const
const CROWS_SECONDS = 14
const crows = ref<{ id: number } | null>(null)
let crowsId = 0
let crowsTimer: number | undefined
function startCrows(id = ++crowsId) {
  if (!scarecrowUp.value) return
  window.clearTimeout(crowsTimer)
  crows.value = { id }
  crowsTimer = window.setTimeout(() => (crows.value = null), CROWS_SECONDS * 1000 + 600)
}
useRecurring(
  () => is('hills', 'front') && day.value && scarecrowUp.value && !props.paused,
  (first) => (props.often ? between(6, 10) : first ? between(60, 180) : between(300, 700)),
  () => {
    if (!crows.value) startCrows()
  },
)
onBeforeUnmount(() => window.clearTimeout(crowsTimer))
const plough = computed(() => mixHex(props.colors[2], '#6e4e33', 0.55 * (1 - props.night * 0.85)))
/** Pipa no alto da colina da frente quando venta de dia. */
const kite = { x: 1080, y: groundY('hills', 2, 1080)! }
const kiteUp = computed(() => day.value && props.wind > 0.3 && !props.snowy)
/** A rajada puxa a pipa (o balanço normal continua por dentro). */
const kiteLean = computed(() => ({ transform: `rotate(${props.gust ? gustLean(props.wind).toFixed(1) : 0}deg)` }))
/** Sombras de nuvem atravessando as encostas em dia parcialmente nublado. */
const cloudShadows = computed(() =>
  day.value && (props.cloudCover ?? 0) > 0.15 && (props.cloudCover ?? 0) < 0.75
    ? [
        { y: 128, rx: 150, ry: 14, delay: 0 },
        { y: 150, rx: 190, ry: 16, delay: 0.38 },
        { y: 112, rx: 120, ry: 10, delay: 0.7 },
      ]
    : [],
)
/**
 * Sombras de nuvem: a duração fica fixa (`CLOUD_SHADOW_SECONDS`) e o vento muda só a velocidade
 * (`playbackRate`). Trocar a duração de uma animação rodando faz as sombras pularem de lugar.
 */
const CLOUD_SHADOW_SECONDS = 200
const cloudShadowRate = computed(() => CLOUD_SHADOW_SECONDS / (160 / (0.5 + props.wind)))
const cloudShadowEls = ref<SVGElement[]>([])
function applyCloudShadowRate() {
  for (const el of cloudShadowEls.value) for (const a of el.getAnimations?.() ?? []) a.updatePlaybackRate(cloudShadowRate.value)
}
watch([cloudShadowRate, () => cloudShadows.value.length], () => nextTick(applyCloudShadowRate), { immediate: true })
/** Janelas distantes nas colinas: cada casa apaga numa hora (22h a 2h); duas ficam acesas a noite toda. */
const farLights = [
  { layer: 0, x: 150, off: 10, until: 22 },
  { layer: 0, x: 612, off: 8, until: 23 },
  { layer: 0, x: 1004, off: 12, until: 30 },
  { layer: 0, x: 1290, off: 10, until: 24 },
  { layer: 1, x: 205, off: 14, until: 23 },
  { layer: 1, x: 470, off: 10, until: 25 },
  { layer: 1, x: 1150, off: 12, until: 26 },
  { layer: 1, x: 1335, off: 9, until: 30 },
].map((l) => ({ ...l, y: groundY('hills', l.layer as 0 | 1, l.x)! + l.off }))
const farLightOn = (until: number) => {
  const h = props.hour ?? 20
  return props.night > 0.35 && (h < 12 ? h + 24 : h) < until
}
/** Coruja num mourão da cerca, à noite. */
const owlPost = fencePosts[9]!
/** Neblina baixa nos vales: forte ao amanhecer, leve de madrugada. */
const HILL_VALLEYS = [[520, 1100], [640, 1260], [760]].map((xs, layer) => xs.map((x) => ({ x, y: groundY('hills', layer as 0 | 1 | 2, x)! + 6 })))
const hillMist = computed(() => {
  const h = props.hour ?? 20
  return props.moments.dawn ? 0.75 : props.night > 0.6 && h >= 3 && h < 6 ? 0.35 : 0
})
const mist = (points: readonly (readonly [number, number])[] | undefined, dy: number) =>
  (points ?? []).filter((_, i, all) => i > 0 && i < all.length - 1).map(([x, y]) => ({ x, y: y + dy }))
const mountainMist = mist(
  LAYER_POINTS.mountains?.[1]?.filter((_, i) => i % 2 === 0),
  -4,
)
const mistAmount = computed(() => (props.moments.dawn ? 1 : 0))

// ——— Montanhas: cabana, pinheiros, teleférico e trilha ———
/** Faces na sombra de cada camada; mais marcadas de dia, quase somem à noite. */
const mountainShades = (LAYER_POINTS.mountains ?? []).map((points) => mountainShadePath(points))
const shadeOpacity = computed(() => 0.16 * (1 - props.night * 0.75))
const wintry = computed(() => props.snowy || props.season === 'winter')
const cabinWall = computed(() => mixHex(props.colors[2], '#a8744a', 0.75 * (1 - props.night * 0.8)))
const cabinRoof = computed(() => mixHex(props.colors[2], '#5b3626', 0.7 * (1 - props.night * 0.8)))
const cabinPuffs = Array.from({ length: 4 }, (_, k) => ({
  delay: k * 1.35,
  r: 1.2 + k * 0.6,
}))
/** Fumaça e lareira da cabana nas montanhas: reagem à CPU do Mac (0% apaga fora do inverno; 100% intensifica e acelera). */
const smokeOpacity = computed(() => {
  if (props.cpu == null) return wintry.value || props.night > 0.5 ? 0.7 : 0.4
  if (cpuLoad.value <= 0) return wintry.value ? 0.18 : 0
  const base = wintry.value ? 0.3 : props.night > 0.5 ? 0.22 : 0.16
  return Number(Math.min(0.95, base + cpuLoad.value * 0.72).toFixed(2))
})
const cabinGlowOpacity = computed(() =>
  Math.min(1, dark.value * (0.45 + cpuLoad.value * 0.45) + (props.cpu != null && cpuLoad.value > 0.5 ? (cpuLoad.value - 0.5) * 0.25 : 0)),
)
/** Cabo do teleférico entre dois picos do fundo (curva com barriga); as cabines seguem os keyframes `cable`. */
const CABLE_PATH = 'M420 44 Q560 72 700 62'
const cableExpress = computed(() => props.agentState === 'working')
const cableCars = computed(() => (cableExpress.value ? [0, 0.5] : [0]))
const cableDuration = computed(() => (cableExpress.value ? 36 : 70))
/** Lanternas de trilheiros à noite: mais gente na trilha com agentes trabalhando, âmbar com agente esperando. */
const trailLamps = computed(() => (props.agentState === 'working' ? [0, 0.25, 0.5, 0.75] : [0, 0.5]))
const lampColor = computed(() => (props.agentState === 'waiting' ? '#ffb340' : '#fff4d6'))
const TRAIL_DURATION = 80

// ——— Cidade: guindaste, heliponto, viaduto/estação, árvores da praça, vapor e avenida iluminada ———
const cityBlocks = makeCity().blocks
const craneBlock = cityBlocks[0].find((b) => b.x > 960 && b.w >= 34 && b.top === b.bodyTop) ?? cityBlocks[0][16]!
const crane = {
  x: Math.round(craneBlock.x + craneBlock.w * 0.55),
  y: craneBlock.bodyTop,
}
const helipadBlock =
  cityBlocks[1].find((b) => b.x > 610 && b.x < 960 && b.w >= 42 && b.top === b.bodyTop && b.top < 130) ??
  cityBlocks[1].find((b) => b.x > 580 && b.w >= 38 && b.top === b.bodyTop) ??
  cityBlocks[1][10]!
const helipad = {
  x: Math.round(helipadBlock.x + helipadBlock.w * 0.5),
  y: helipadBlock.bodyTop,
}
const parkTrees = [468, 492, 516, 540, 564, 588, 612].map((tx, idx) => {
  const b = cityBlocks[2].find((blk) => tx >= blk.x && tx <= blk.x + blk.w)
  return {
    x: tx,
    y: b ? b.bodyTop : 194,
    scale: 0.9 + (idx % 3) * 0.12,
    variant: idx % 3,
  }
})
const AUTUMN_PALETTE = ['#d17b36', '#b85335', '#dba03c']
function treeCanopyColor(variant: number): string {
  const base = props.season === 'spring' ? '#5fa668' : props.season === 'summer' ? '#488c55' : props.season === 'autumn' ? AUTUMN_PALETTE[variant % 3]! : '#647082'
  return mixHex(props.colors[2], base, 0.58 * (1 - props.night * 0.62))
}
const streetlights = Array.from({ length: 13 }, (_, i) => 56 + i * 110)
const steamSpots = [220, 760, 1180].map((tx, idx) => {
  const b = cityBlocks[1].find((blk) => blk.x >= tx && blk.top === blk.bodyTop && blk.w >= 40) ?? cityBlocks[1].find((blk) => blk.x >= tx) ?? cityBlocks[1][idx * 5]!
  return {
    x: Math.round(b.x + b.w * 0.62),
    y: b.bodyTop,
    puffs: Array.from({ length: 4 }, (_, k) => ({
      delay: (k * 1.35 + idx * 0.9) % 5.4,
      r: 1.8 + k * 0.85,
    })),
  }
})
const steamOpacity = computed(() => (props.season === 'winter' || props.moments.dawn ? 0.5 : props.night > 0.4 || props.moments.dusk ? 0.28 : 0.16))
const viaductColor = computed(() => mixHex(props.colors[2], props.colors[1], 0.45))
const stationRoofColor = computed(() => mixHex(props.colors[2], props.colors[0], 0.52))
const stationBackColor = computed(() => mixHex(props.colors[2], props.colors[1], 0.28))
const viaductPillars = Array.from({ length: 24 }, (_, i) => 30 + i * 60)
const trainBody = computed(() => mixHex(props.colors[2], '#d8e2f2', 0.34 * (1 - props.night * 0.72)))
const trainDarkWindow = computed(() => mixHex(props.colors[2], '#111827', 0.55))
const dayCarColor = computed(() => mixHex(props.colors[2], props.colors[0], 0.44))
const stationBoardColor = computed(() => {
  if (props.agentState === 'working') return '#38e29d'
  if (props.agentState === 'waiting') return '#ffb340'
  return props.night > 0.2 ? '#8ad4ff' : '#bfd6f2'
})
const allCars = Array.from({ length: 14 }, (_, i) => ({
  lane: i % 2,
  bus: i === 2 || i === 5 || i === 11,
  delay: (i * 2.7) % 19,
  baseDuration: (i === 2 || i === 5 || i === 11 ? 21 : 14) + (i % 3) * 4,
}))
const cars = computed(() => {
  const t = Math.min(1, Math.max(0, props.traffic ?? 0.25))
  const count = Math.round(6 + t * 8) // 6 veículos em repouso até 14 em tráfego intenso
  // Duração fixa por veículo: mudar animation-duration conforme a rede oscila fazia os carros teletransportarem.
  return allCars.slice(0, count).map((c) => ({
    ...c,
    duration: c.baseDuration,
  }))
})
</script>

<template>
  <!-- Montanhas -->
  <template v-if="is('mountains', 'back') && layers && (snowy || season === 'winter')">
    <defs>
      <linearGradient :id="`caps-${uid}`" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" stop-color="#f4f7ff" stop-opacity="0.92" />
        <stop offset="0.1" stop-color="#f4f7ff" stop-opacity="0.75" />
        <stop offset="0.16" stop-color="#f4f7ff" stop-opacity="0" />
      </linearGradient>
    </defs>
    <path :d="layers[0]" :fill="`url(#caps-${uid})`" :opacity="1 - night * 0.55" />
  </template>
  <g v-if="is('mountains', 'mid')" class="mist" :style="{ opacity: mistAmount * 0.6 }">
    <ellipse v-for="(m, i) in mountainMist" :key="i" :cx="m.x" :cy="m.y + 18" rx="170" ry="20" :fill="`url(#mist-${uid})`" />
    <defs>
      <radialGradient :id="`mist-${uid}`">
        <stop offset="0" stop-color="#ffffff" stop-opacity="0.7" />
        <stop offset="1" stop-color="#ffffff" stop-opacity="0" />
      </radialGradient>
    </defs>
  </g>
  <!-- Teleférico entre dois picos do fundo -->
  <g v-if="is('mountains', 'back')" class="cablecar">
    <path :d="CABLE_PATH" fill="none" :stroke="colors[1]" stroke-width="0.8" stroke-opacity="0.9" />
    <!-- Natal: luzinhas penduradas no cabo (mesma curva do CABLE_PATH) -->
    <XmasLights v-if="festive?.christmas" :night="night" :x1="420" :y1="44" :x2="700" :y2="62" :sag="9.5" :count="16" :r="1.1" :seed="1" />
    <rect v-for="x in [420, 700]" :key="x" :x="x - 4 * sx" :y="x === 420 ? 42 : 60" :width="8 * sx" height="5" :fill="colors[1]" />
    <g
      v-for="(phase, i) in cableCars"
      :key="i"
      class="cable-car"
      :style="{
        animationDuration: `${cableDuration}s`,
        animationDelay: `-${(phase * cableDuration).toFixed(1)}s`,
      }"
    >
      <g :transform="`scale(${sx} 1)`">
        <line x1="0" y1="0" x2="0" y2="4" :stroke="colors[1]" stroke-width="0.7" />
        <rect x="-3.5" y="4" width="7" height="5.5" rx="1" :fill="mixHex(colors[1], '#d84a3a', 0.6 * (1 - night * 0.7))" />
        <rect x="-2.5" y="5" width="5" height="2" :fill="night > 0.3 ? '#ffe3a1' : '#cfe3f2'" :opacity="night > 0.3 ? 0.95 : 0.6" />
      </g>
    </g>
  </g>

  <!-- Faces na sombra dos picos (logo depois de cada camada) -->
  <path v-if="landscape === 'mountains' && mountainShades[layerIndex]" :d="mountainShades[layerIndex]" fill="#0b1020" :opacity="shadeOpacity * (layerIndex === 2 ? 0.7 : 1)" />

  <!-- Lanternas de trilheiros subindo em ziguezague à noite -->
  <g v-if="is('mountains', 'mid') && night > 0.6" class="trail">
    <g
      v-for="(phase, i) in trailLamps"
      :key="i"
      class="trail-lamp"
      :style="{
        animationDuration: `${TRAIL_DURATION}s`,
        animationDelay: `-${(phase * TRAIL_DURATION).toFixed(1)}s`,
      }"
    >
      <circle :r="2.6" :fill="lampColor" opacity="0.25" :transform="`scale(${sx} 1)`" />
      <circle :r="0.9" :fill="lampColor" :transform="`scale(${sx} 1)`" />
    </g>
  </g>

  <!-- Cabana com fumaça na chaminé -->
  <g v-if="is('mountains', 'front')" :transform="`translate(${cabin.x} ${cabin.y + 2}) scale(${sx * 1.5} 1.5)`">
    <defs>
      <radialGradient :id="`cabin-glow-${uid}`">
        <stop offset="0" stop-color="#ffd98a" stop-opacity="0.55" />
        <stop offset="1" stop-color="#ffd98a" stop-opacity="0" />
      </radialGradient>
    </defs>
    <circle cx="-2.5" cy="-5" r="14" :fill="`url(#cabin-glow-${uid})`" :opacity="cabinGlowOpacity" />
    <g class="cabin-smoke" :opacity="smokeOpacity" transform="translate(5.5 -19)">
      <circle
        v-for="(p, k) in cabinPuffs"
        :key="k"
        class="steam-puff"
        :r="(p.r * (0.85 + cpuLoad * 0.45)).toFixed(2)"
        :fill="night > 0.5 ? '#9aa3b8' : '#eef1f6'"
        :style="{
          '--dx': `${(6 + wind * 18).toFixed(1)}px`,
          animationDelay: `-${p.delay}s`,
        }"
      />
    </g>
    <rect x="4" y="-19" width="3" height="6" :fill="cabinRoof" />
    <rect x="-9" y="-10" width="18" height="10" :fill="cabinWall" />
    <line v-for="ly in [-7.5, -5, -2.5]" :key="ly" x1="-9" :y1="ly" x2="9" :y2="ly" :stroke="cabinRoof" stroke-width="0.35" stroke-opacity="0.6" />
    <path d="M-11.5 -9.5 L0 -18 L11.5 -9.5 Z" :fill="cabinRoof" />
    <path v-if="wintry" d="M-11.5 -9.5 L0 -18 L11.5 -9.5 L10 -9.5 L0 -16.6 L-10 -9.5 Z" fill="#f4f7ff" :opacity="1 - night * 0.4" />
    <rect x="4" y="-6.5" width="3.4" height="6.5" :fill="cabinRoof" />
    <rect x="-5" y="-7" width="5" height="4" :fill="night > 0.3 ? '#ffd98a' : '#cfe3f2'" :opacity="Math.max(0.55, dark)" />
    <MusicNotes v-if="music" :night="night" :x="-3" :y="-14" :scale="1.15" :dir="-1" :seed="3" />
    <!-- Natal: árvore na janela, luzinhas no telhado e guirlanda na porta -->
    <template v-if="festive?.christmas">
      <XmasTree :x="-2.5" :y="-3.2" :h="3.4" :night="night" />
      <XmasLights :night="night" :x1="-11.5" :y1="-9.5" :x2="0" :y2="-18" :sag="0.3" :count="5" :r="0.45" />
      <XmasLights :night="night" :x1="0" :y1="-18" :x2="11.5" :y2="-9.5" :sag="0.3" :count="5" :r="0.45" :seed="2" />
      <XmasWreath :x="5.7" :y="-4.2" :r="0.9" />
    </template>
    <template v-if="festive?.halloween">
      <Pumpkin :x="-8" :y="0" :s="0.8" :night="night" />
      <Pumpkin :x="8.5" :y="0" :s="0.7" :night="night" />
    </template>
    <template v-if="festive?.easter">
      <EasterEggs :x="-8" :y="0" :s="0.8" :night="night" :seed="0" />
      <EasterEggs :x="8.5" :y="0" :s="0.7" :night="night" :seed="1" />
    </template>
    <template v-if="festive?.junina">
      <Bunting :night="night" :x1="-11.5" :y1="-9.5" :x2="0" :y2="-18" :sag="0.3" :count="4" :r="0.45" />
      <Bunting :night="night" :x1="0" :y1="-18" :x2="11.5" :y2="-9.5" :sag="0.3" :count="4" :r="0.45" :seed="2" />
    </template>
    <template v-if="festive?.carnaval">
      <Serpentine :night="night" :x1="-11.5" :y1="-9.5" :x2="0" :y2="-18" :sag="0.3" :count="4" :r="0.45" />
      <Serpentine :night="night" :x1="0" :y1="-18" :x2="11.5" :y2="-9.5" :sag="0.3" :count="4" :r="0.45" :seed="2" />
    </template>
    <line x1="-2.5" y1="-7" x2="-2.5" y2="-3" :stroke="cabinRoof" stroke-width="0.4" />
  </g>

  <!-- Cabras-monteses na encosta, de dia -->
  <g v-if="goats" :key="goats.id" :ref="(el) => play(el, goats!, () => (goats = null))" opacity="0">
    <g :transform="`scale(${sx * (goats.flip ? -1 : 1)} 1)`">
      <g v-for="(dx, i) in [0, -16]" :key="i" :transform="`translate(${dx} ${i ? -1 : 0})`">
        <line v-for="lx in [-3.5, -2, 2.5, 4]" :key="lx" :x1="lx" y1="-4" :x2="lx" y2="0" stroke="#4a4038" stroke-width="0.9" />
        <ellipse cx="0" cy="-5.5" rx="5.5" ry="3" fill="#ece5d8" />
        <path d="M4 -6.5 L6.5 -9.5 L8.5 -8.6 L8 -7 L6 -5 Z" fill="#ece5d8" />
        <path d="M6.4 -9.4 Q5.6 -12.6 3.6 -12.4" fill="none" stroke="#4a4038" stroke-width="0.8" stroke-linecap="round" />
        <path d="M7.6 -7.4 L7.4 -5.6" stroke="#cfc6b6" stroke-width="0.8" />
      </g>
    </g>
  </g>

  <!-- Colinas: colcha de lotes com sebes (logo depois de cada camada) -->
  <g v-if="landscape === 'hills'" class="hill-fields" :stroke="hedge(layerIndex)" :stroke-width="[0.4, 0.55, 0.7][layerIndex]" stroke-linejoin="round" stroke-opacity="0.8">
    <path v-for="(f, i) in fieldsByLayer[layerIndex]" :key="i" :d="f.d" :fill="fieldFill(f.crop, layerIndex)" />
  </g>

  <!-- Neblina baixa nos vales (amanhecer e madrugada) -->
  <g v-if="landscape === 'hills'" class="mist" :style="{ opacity: hillMist }">
    <defs>
      <radialGradient :id="`hmist-${uid}`">
        <stop offset="0" stop-color="#ffffff" stop-opacity="0.65" />
        <stop offset="1" stop-color="#ffffff" stop-opacity="0" />
      </radialGradient>
    </defs>
    <ellipse v-for="(m, i) in HILL_VALLEYS[layerIndex]" :key="i" :cx="m.x" :cy="m.y" rx="180" :ry="10 + layerIndex * 3" :fill="`url(#hmist-${uid})`" />
  </g>

  <!-- Janelas distantes que apagam ao longo da noite -->
  <g v-if="landscape === 'hills' && layerIndex < 2 && night > 0.35">
    <g v-for="(l, i) in farLights.filter((l) => l.layer === layerIndex)" :key="i" :transform="`translate(${l.x} ${l.y}) scale(${sx} 1)`">
      <template v-if="farLightOn(l.until)">
        <circle r="2.6" fill="#ffd98a" opacity="0.18" />
        <rect x="-0.7" y="-0.6" width="1.4" height="1.2" fill="#ffd98a" />
      </template>
    </g>
  </g>

  <!-- Árvores isoladas na crista, com sombra conforme a hora -->
  <template v-if="landscape === 'hills'">
    <g v-for="(t, i) in ridgeTrees.filter((t) => t.layer === layerIndex)" :key="`t${i}`" class="ridge-tree" :transform="`translate(${t.x} ${t.y + 1})`">
      <ellipse v-if="treeShadow" :cx="treeShadow * t.h * 0.7 * sx" cy="0.5" :rx="t.h * 0.75 * sx" :ry="t.h * 0.07" fill="#0b1020" :opacity="0.22 * (1 - night)" />
      <g :transform="`scale(${sx} 1)`" :fill="treeColor(layerIndex)">
        <rect :x="-t.h * 0.03" :y="-t.h * 0.18" :width="t.h * 0.06" :height="t.h * 0.18" />
        <ellipse cx="0" :cy="-t.h * 0.58" :rx="t.h * 0.17" :ry="t.h * 0.45" />
      </g>
    </g>
  </template>

  <!-- Estrada de terra subindo até a fazenda, com cerca -->
  <g v-if="is('hills', 'mid')" class="hill-road">
    <path :d="road" fill="none" :stroke="roadColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
    <g :stroke="farmRoof" stroke-width="0.6" :opacity="0.85 - night * 0.4">
      <polyline :points="fencePosts.map((p) => `${p.x},${p.y + 9}`).join(' ')" fill="none" />
      <line v-for="p in fencePosts" :key="p.x" :x1="p.x" :y1="p.y + 6.5" :x2="p.x" :y2="p.y + 11" />
    </g>

    <!-- Poças na estrada, depois da chuva -->
    <template v-if="puddles">
      <ellipse v-for="(p, i) in roadPuddles" :key="`pd${i}`" :cx="p.x" :cy="p.y + 0.3" :rx="3.4 * sx" ry="0.9" :fill="puddleSheen" :opacity="0.75 - night * 0.35" />
    </template>

    <!-- Carros e bicicletas; à noite, faróis na frente e lanterna vermelha atrás -->
    <g v-for="v in vehicles" :key="v.id" :ref="(el) => play(el, v, () => doneVehicle(v.id))" class="road-vehicle" opacity="0">
      <g :transform="`translate(0 0.6) scale(${sx * 0.8 * (v.flip ? -1 : 1)} 0.8)`">
        <template v-if="v.kind === 'car'">
          <path v-if="night > 0.35" d="M4 -2 L22 -5 L22 2 Z" fill="#fff1b8" :opacity="0.35 * night" />
          <rect x="-4.5" y="-3.2" width="9" height="2.6" rx="0.8" :fill="mixHex(colors[1], v.color, 0.8 * (1 - night * 0.85))" />
          <path d="M-2.6 -3.2 L-1.6 -5 L1.8 -5 L2.8 -3.2 Z" :fill="mixHex(colors[1], v.color, 0.7 * (1 - night * 0.85))" />
          <circle cx="-2.6" cy="-0.5" r="0.9" fill="#1d2230" />
          <circle cx="2.6" cy="-0.5" r="0.9" fill="#1d2230" />
          <template v-if="night > 0.35">
            <circle cx="4.4" cy="-2.2" r="0.7" fill="#fff6cf" />
            <circle cx="-4.5" cy="-2.2" r="0.6" fill="#ff4a3a" />
          </template>
        </template>
        <template v-else>
          <g fill="none" :stroke="mixHex(colors[1], '#2b2f3a', 0.7)" stroke-width="0.5">
            <circle cx="-2.2" cy="-1.3" r="1.3" />
            <circle cx="2.2" cy="-1.3" r="1.3" />
            <path d="M-2.2 -1.3 L-0.4 -3.6 L1.6 -3.6 L2.2 -1.3 M-0.4 -3.6 L0 -1.3" />
          </g>
          <circle cx="-0.2" cy="-6.4" r="0.8" :fill="mixHex(colors[1], v.color, 0.8 * (1 - night * 0.85))" />
          <path d="M-0.4 -5.6 L-0.4 -3.6" :stroke="mixHex(colors[1], v.color, 0.8 * (1 - night * 0.85))" stroke-width="1.2" />
        </template>
      </g>
    </g>

    <!-- Coruja num mourão da cerca, à noite -->
    <g v-if="night > 0.6" class="hill-owl" :transform="`translate(${owlPost.x} ${owlPost.y + 6.5}) scale(${sx} 1)`">
      <ellipse cy="-2.2" rx="1.6" ry="2.2" fill="#2a2734" />
      <g class="hill-owl-head">
        <circle cy="-5" r="1.5" fill="#2a2734" />
        <path d="M-1.3 -6 L-1.1 -7.2 L-0.4 -6.3 M1.3 -6 L1.1 -7.2 L0.4 -6.3" fill="#2a2734" stroke="#2a2734" stroke-width="0.4" />
        <g class="hill-owl-eyes">
          <circle cx="-0.55" cy="-5.1" r="0.4" fill="#ffd35a" />
          <circle cx="0.55" cy="-5.1" r="0.4" fill="#ffd35a" />
        </g>
      </g>
    </g>
  </g>

  <!-- Trem a vapor (raro): passa atrás da colina do meio, que o esconde nas pontas; só aparece no vão do viaduto -->
  <g v-if="is('hills', 'back')" class="hill-steam-train">
    <clipPath :id="`vclip-${uid}`">
      <rect :x="viaduct.hideLeft" :y="viaduct.deck - 40" :width="viaduct.hideRight - viaduct.hideLeft" height="42" />
    </clipPath>
    <g :clip-path="`url(#vclip-${uid})`">
      <g v-if="steamTrain" :key="`st${steamTrain.id}`" :ref="(el) => play(el, steamTrain!, () => (steamTrain = null))" opacity="0">
        <g :transform="`translate(0 -1.4) scale(${sx * 0.9 * (steamTrain.flip ? -1 : 1)} 0.9)`">
          <g opacity="0.75" transform="translate(5 -12)">
            <circle
              v-for="(p, k) in stonePuffs"
              :key="k"
              class="steam-puff"
              :r="p.r"
              :fill="night > 0.5 ? '#9aa3b8' : '#f2f4f8'"
              :style="{
                '--dx': '-16px',
                animationDelay: `-${p.delay}s`,
                animationDuration: '3s',
              }"
            />
          </g>
          <rect x="-2" y="-9" width="11" height="6" rx="2.6" fill="#22252e" />
          <rect x="4" y="-12.6" width="2.2" height="4" fill="#22252e" />
          <rect x="-6" y="-11" width="5" height="8" fill="#3a2f2a" />
          <rect x="-5" y="-10" width="3" height="2.4" :fill="night > 0.3 ? '#ffd98a' : '#cfe3f2'" />
          <circle v-for="wx in [-3.6, 1, 5.4]" :key="wx" :cx="wx" cy="-2" r="1.8" fill="#9b2f22" />
          <!-- Nove vagões alternando verde e vinho -->
          <g v-for="k in 9" :key="k" :transform="`translate(${-19 - (k - 1) * 14} 0)`">
            <rect x="0" y="-9.6" width="12.4" height="7" rx="0.8" :fill="mixHex(colors[1], k % 2 ? '#2f5a3e' : '#7a2e2a', 0.8 * (1 - night * 0.7))" />
            <rect v-for="w in [1.4, 5, 8.6]" :key="w" :x="w" y="-8.2" width="2.4" height="2" :fill="night > 0.3 ? '#ffd98a' : '#cfe3f2'" :opacity="night > 0.3 ? 0.95 : 0.7" />
            <circle cx="2.6" cy="-2.2" r="1.2" fill="#22252e" />
            <circle cx="9.8" cy="-2.2" r="1.2" fill="#22252e" />
          </g>
        </g>
      </g>
    </g>
  </g>

  <!-- Viaduto de pedra no vale -->
  <g v-if="is('hills', 'mid')" class="hill-viaduct">
    <defs>
      <mask :id="`arches-${uid}`" maskUnits="userSpaceOnUse" x="0" y="0" width="1440" height="340">
        <rect width="1440" height="340" fill="#fff" />
        <path
          v-for="(a, i) in viaduct.arches"
          :key="i"
          :d="`M${a.x - a.r} ${a.ground} L${a.x - a.r} ${viaduct.deck + 4 + a.r} A${a.r} ${a.r} 0 0 1 ${a.x + a.r} ${viaduct.deck + 4 + a.r} L${a.x + a.r} ${a.ground} Z`"
          fill="#000"
        />
      </mask>
    </defs>
    <path :d="viaduct.wall" :fill="mixHex(colors[1], '#b9ab92', 0.5 * (1 - night * 0.85))" :mask="`url(#arches-${uid})`" />
    <rect :x="viaduct.left" :y="viaduct.deck - 1.4" :width="viaduct.right - viaduct.left" height="1.6" :fill="mixHex(colors[1], '#7a6e5c', 0.6 * (1 - night * 0.7))" />
  </g>

  <!-- Fazenda: casa com fumaça e celeiro vermelho na crista do meio; galo no telhado ao amanhecer -->
  <g v-if="is('hills', 'mid')" class="hill-farm">
    <g :transform="`translate(${farm.house.x} ${farm.house.y + 1.5}) scale(${sx} 1)`">
      <g :opacity="farmSmoke" transform="translate(3.6 -15)">
        <circle
          v-for="(p, k) in farmPuffs"
          :key="k"
          class="steam-puff"
          :r="p.r"
          :fill="night > 0.5 ? '#9aa3b8' : '#eef1f6'"
          :style="{
            '--dx': `${(5 + wind * 14).toFixed(1)}px`,
            animationDelay: `-${p.delay}s`,
          }"
        />
      </g>
      <rect x="2.6" y="-15" width="2" height="5" :fill="farmRoof" />
      <rect x="-7" y="-7" width="14" height="7" :fill="whitewash(1)" />
      <path d="M-8.5 -6.5 L0 -12.5 L8.5 -6.5 Z" :fill="farmRoof" />
      <rect v-for="(on, i) in houseWindows" :key="i" :x="-5.5 + i * 4" y="-5" width="2.4" height="2.4" :fill="on ? '#ffd98a' : mixHex(colors[1], '#1d2433', 0.5)" />
      <MusicNotes v-if="music" :night="night" :x="-1" :y="-12.5" :scale="1.5" :seed="2" />
      <template v-if="festive?.christmas">
        <XmasLights :night="night" :x1="-8.5" :y1="-6.5" :x2="0" :y2="-12.5" :sag="0.2" :count="4" :r="0.42" />
        <XmasLights :night="night" :x1="0" :y1="-12.5" :x2="8.5" :y2="-6.5" :sag="0.2" :count="4" :r="0.42" :seed="1" />
      </template>
      <template v-if="festive?.halloween">
        <Pumpkin :x="-6" :y="0" :s="0.7" :night="night" />
      </template>
      <template v-if="festive?.easter">
        <EasterEggs :x="-6" :y="0" :s="0.7" :night="night" :seed="0" />
      </template>
      <template v-if="festive?.junina">
        <Bunting :night="night" :x1="-8.5" :y1="-6.5" :x2="0" :y2="-12.5" :sag="0.2" :count="3" :r="0.42" />
        <Bunting :night="night" :x1="0" :y1="-12.5" :x2="8.5" :y2="-6.5" :sag="0.2" :count="3" :r="0.42" :seed="1" />
      </template>
      <template v-if="festive?.carnaval">
        <Serpentine :night="night" :x1="-8.5" :y1="-6.5" :x2="0" :y2="-12.5" :sag="0.2" :count="3" :r="0.42" />
        <Serpentine :night="night" :x1="0" :y1="-12.5" :x2="8.5" :y2="-6.5" :sag="0.2" :count="3" :r="0.42" :seed="1" />
      </template>
    </g>
    <g :transform="`translate(${farm.barn.x} ${farm.barn.y + 1.5}) scale(${sx} 1)`">
      <path d="M-9 0 L-9 -9 L-6.5 -14 L0 -17 L6.5 -14 L9 -9 L9 0 Z" :fill="barnRed" />
      <path d="M-10 -8.6 L-6.8 -14.6 L0 -17.8 L6.8 -14.6 L10 -8.6" fill="none" :stroke="farmRoof" stroke-width="1.4" stroke-linejoin="round" />
      <g :stroke="whitewash(1)" stroke-width="0.6" fill="none" :opacity="1 - night * 0.6">
        <rect x="-3.5" y="-7.5" width="7" height="7.5" />
        <path d="M-3.5 -7.5 L3.5 0 M3.5 -7.5 L-3.5 0" />
      </g>
      <!-- Lanterna do celeiro: pisca em âmbar quando um agente espera -->
      <rect
        x="-1.2"
        y="-13"
        width="2.4"
        height="2.4"
        :class="{ 'barn-wait': agentState === 'waiting' }"
        :fill="agentState === 'waiting' ? '#ffb340' : night > 0.3 ? '#ffd98a' : whitewash(1)"
        :opacity="night > 0.3 || agentState === 'waiting' ? 0.95 : 0.8"
      />
      <g v-if="moments.dawn" class="rooster" transform="translate(0 -17.6)">
        <path d="M-1.8 0 Q-2.4 -2 -0.6 -2.6 L0.4 -4.4 L1.4 -3.8 L1.2 -2.4 Q1.8 -1 0.8 0 Z" :fill="mixHex(colors[1], '#3a2a24', 0.7)" />
        <path d="M0.4 -4.4 L0.8 -5.3 L1.3 -4.6" fill="#d8402e" />
        <path class="crow" d="M2.4 -4.4 Q3.6 -3.8 2.4 -3" fill="none" stroke="#fff4d6" stroke-width="0.4" />
      </g>
      <!-- Natal: luzinhas no beiral do celeiro e guirlanda na porta -->
      <template v-if="festive?.christmas">
        <XmasLights :night="night" :x1="-10" :y1="-8.6" :x2="0" :y2="-17.8" :sag="0.3" :count="6" :r="0.5" :seed="3" />
        <XmasLights :night="night" :x1="0" :y1="-17.8" :x2="10" :y2="-8.6" :sag="0.3" :count="6" :r="0.5" :seed="4" />
        <XmasWreath :x="0" :y="-3.8" :r="1.4" />
      </template>
      <template v-if="festive?.junina">
        <Bunting :night="night" :x1="-10" :y1="-8.6" :x2="0" :y2="-17.8" :sag="0.3" :count="5" :r="0.5" :seed="3" />
        <Bunting :night="night" :x1="0" :y1="-17.8" :x2="10" :y2="-8.6" :sag="0.3" :count="5" :r="0.5" :seed="4" />
      </template>
      <template v-if="festive?.carnaval">
        <Serpentine :night="night" :x1="-10" :y1="-8.6" :x2="0" :y2="-17.8" :sag="0.3" :count="5" :r="0.5" :seed="3" />
        <Serpentine :night="night" :x1="0" :y1="-17.8" :x2="10" :y2="-8.6" :sag="0.3" :count="5" :r="0.5" :seed="4" />
      </template>
    </g>
  </g>

  <!-- Moinho na colina da frente: caiado, pás com treliça, janela acesa à noite -->
  <g v-if="is('hills', 'front')" :transform="`translate(${windmill.x} ${windmill.y + 3}) scale(${sx * 1.2} 1.2)`">
    <path d="M-8 0 L-5 -34 L5 -34 L8 0 Z" :fill="whitewash(2)" />
    <path d="M-6.5 -33 Q0 -41 6.5 -33 Z" :fill="farmRoof" />
    <rect x="-2.2" y="-7" width="4.4" height="7" rx="2" :fill="farmRoof" />
    <rect x="-1.5" y="-22" width="3" height="3.6" rx="1.4" :fill="millWindow ? '#ffd98a' : farmRoof" />
    <XmasWreath v-if="festive?.christmas" :x="0" :y="-10" :r="1.6" />
    <g transform="translate(0 -35)">
      <g ref="millEl" class="spin">
        <g v-for="a in [0, 90, 180, 270]" :key="a" :transform="`rotate(${a})`">
          <rect x="-0.7" y="-27" width="1.4" height="27" :fill="farmRoof" />
          <rect x="0.7" y="-26" width="4.6" height="19" :fill="whitewash(2)" opacity="0.85" :stroke="farmRoof" stroke-width="0.4" />
          <path d="M0.7 -21.2 L5.3 -21.2 M0.7 -16.4 L5.3 -16.4 M0.7 -11.6 L5.3 -11.6 M3 -26 L3 -7" :stroke="farmRoof" stroke-width="0.35" />
        </g>
      </g>
      <circle r="1.8" :fill="farmRoof" />
    </g>
  </g>

  <!-- Trator arando: a faixa de terra escura cresce atrás dele e depois some devagar -->
  <path
    v-if="is('hills', 'front') && furrow"
    :key="`f${furrow}`"
    class="furrow"
    :d="furrowPath"
    fill="none"
    :stroke="plough"
    stroke-width="5"
    stroke-linecap="round"
    :style="{
      '--len': furrowLength,
      strokeDasharray: furrowLength,
      animationDuration: `${tractor?.duration ?? TRACTOR_SECONDS}s, 25s`,
      animationDelay: `0s, ${tractor?.duration ?? TRACTOR_SECONDS}s`,
    }"
    v-finished="furrowDone"
  />
  <g v-if="tractor" :key="`tr${tractor.id}`" :ref="(el) => play(el, tractor!, () => (tractor = null))" opacity="0">
    <g :transform="`translate(0 1) scale(${sx} 1)`">
      <path d="M-9 -1.6 L-5 -1.6" :stroke="mixHex(colors[2], '#3a3a3a', 0.7)" stroke-width="0.8" />
      <rect x="-11" y="-2.6" width="2.4" height="2.4" :fill="mixHex(colors[2], '#5a5a5a', 0.7)" />
      <rect x="-5" y="-5" width="8" height="3.4" rx="0.6" :fill="mixHex(colors[2], '#c8452f', 0.8 * (1 - night * 0.8))" />
      <rect x="-4.6" y="-9" width="4" height="4" :fill="mixHex(colors[2], '#c8452f', 0.8 * (1 - night * 0.8))" />
      <rect x="-4" y="-8.4" width="2.8" height="2.4" fill="#cfe3f2" opacity="0.7" />
      <rect x="1.8" y="-7.2" width="0.7" height="2.2" fill="#3a3a3a" />
      <circle cx="-3" cy="-1.8" r="2.6" fill="#1d2230" />
      <circle cx="2.4" cy="-1.2" r="1.6" fill="#1d2230" />
    </g>
  </g>

  <!-- Pipa no alto da colina quando venta -->
  <g v-if="is('hills', 'front') && kiteUp" :transform="`translate(${kite.x} ${kite.y}) scale(${sx} 1)`">
    <path d="M0 0 L0 -4.6" :stroke="mixHex(colors[2], '#2b2f3a', 0.6)" stroke-width="1.1" />
    <circle cy="-5.6" r="1" :fill="mixHex(colors[2], '#2b2f3a', 0.6)" />
    <g class="lean" :style="kiteLean">
    <g
      class="kite"
      :style="{
        '--sway': `${(3 + wind * 7).toFixed(1)}deg`,
        animationDuration: `${(4.5 - wind * 2).toFixed(1)}s`,
      }"
    >
      <path d="M0.6 -4 Q-18 -40 -38 -70" fill="none" stroke="#f4f6fa" stroke-width="0.35" stroke-opacity="0.8" />
      <g transform="translate(-38 -70) rotate(-20)">
        <path d="M0 -6 L4 0 L0 7 L-4 0 Z" fill="#e8533f" />
        <path d="M0 -6 L4 0 L0 0 Z M0 0 L-4 0 L0 7 Z" fill="#ffd34d" />
        <path class="kite-tail" d="M0 7 Q2 10 0 13 Q-2 16 0 19 Q2 22 0 25" fill="none" stroke="#f4f6fa" stroke-width="0.4" />
      </g>
    </g>
    </g>
  </g>

  <!-- Sombras de nuvem passando nas encostas -->
  <g v-if="is('hills', 'front') && cloudShadows.length">
    <defs>
      <radialGradient :id="`cshadow-${uid}`">
        <stop offset="0" stop-color="#0b1020" stop-opacity="0.16" />
        <stop offset="1" stop-color="#0b1020" stop-opacity="0" />
      </radialGradient>
    </defs>
    <ellipse
      v-for="(c, i) in cloudShadows"
      :key="i"
      ref="cloudShadowEls"
      class="cloud-shadow"
      cx="0"
      :cy="c.y"
      :rx="c.rx"
      :ry="c.ry"
      :fill="`url(#cshadow-${uid})`"
      :style="{
        animationDuration: `${CLOUD_SHADOW_SECONDS}s`,
        animationDelay: `-${(c.delay * CLOUD_SHADOW_SECONDS).toFixed(0)}s`,
      }"
    />
  </g>

  <!-- Círculo na plantação, na manhã depois de o OVNI passar -->
  <g
    v-if="is('hills', 'front') && showCropCircle"
    class="crop-circle"
    :transform="`translate(${cropCircle.x} ${cropCircle.y})`"
    fill="none"
    :stroke="mixHex(colors[2], '#f1e3ad', 0.6 * (1 - night * 0.8))"
  >
    <ellipse :rx="24 * sx" ry="4.6" stroke-width="1.6" />
    <ellipse :rx="14 * sx" ry="2.7" stroke-width="1.2" />
    <ellipse :rx="4 * sx" ry="0.9" stroke-width="1" :fill="mixHex(colors[2], '#f1e3ad', 0.6 * (1 - night * 0.8))" />
    <ellipse v-for="dx in [-36, 36]" :key="dx" :cx="dx * sx" rx="5" ry="1.1" :transform="`scale(${sx} 1)`" stroke-width="0.9" />
    <path :d="`M${-24 * sx} 0 L${-31 * sx} 0 M${24 * sx} 0 L${31 * sx} 0`" stroke-width="0.8" />
  </g>

  <!-- Inverno com neve: boneco de neve e crianças descendo de trenó -->
  <g v-if="is('hills', 'front') && snowy" :transform="`translate(${snowman.x} ${snowman.y}) scale(${sx} 1)`">
    <circle cy="-3.4" r="3.6" fill="#f4f7ff" :opacity="1 - night * 0.4" />
    <circle cy="-8.6" r="2.4" fill="#f4f7ff" :opacity="1 - night * 0.4" />
    <path d="M0.6 -8.8 L3 -8.4 L0.6 -8.2 Z" fill="#f08a3a" />
    <rect x="-2" y="-12.6" width="4" height="2.4" fill="#2b2f3a" />
    <path d="M-2 -6.2 L2.4 -6.2 L2.8 -4.6" stroke="#c94f3d" stroke-width="0.9" fill="none" />
    <path d="M-3.4 -4.4 L-6.6 -7 M3.4 -4.4 L6.6 -7.4" stroke="#5a4636" stroke-width="0.5" />
  </g>
  <g v-if="sled" :key="`sl${sled.id}`" :ref="(el) => play(el, sled!, () => (sled = null))" opacity="0">
    <g :transform="`scale(${-sx} 1) rotate(-8)`">
      <path d="M-5 0 L5 0 Q7 0 7 -1.6" fill="none" stroke="#8a4a2a" stroke-width="0.8" />
      <rect x="-4.6" y="-1.8" width="9" height="1.4" fill="#b8462f" />
      <circle cx="-1.6" cy="-5" r="1.2" fill="#3d6fc9" />
      <rect x="-2.8" y="-4" width="2.6" height="2.6" fill="#3d6fc9" />
      <circle cx="2" cy="-4.4" r="1.1" fill="#e0c25a" />
      <rect x="1" y="-3.4" width="2.2" height="2" fill="#e0c25a" />
    </g>
  </g>

  <!-- Lebre saltando pelos lotes -->
  <g v-if="hare" :key="`hr${hare.id}`" :ref="(el) => play(el, hare!, () => (hare = null))" opacity="0">
    <g :transform="`translate(0 4) scale(${sx * 0.8 * (hare.flip ? -1 : 1)} 0.8)`">
      <g class="hare-hop" :fill="mixHex(colors[2], '#a07a55', 0.75 * (1 - night * 0.7))">
        <ellipse cx="0" cy="-2.4" rx="3" ry="1.8" />
        <circle cx="2.8" cy="-3.6" r="1.2" />
        <path d="M2.6 -4.4 L2.2 -7.6 L3 -7.6 L3.4 -4.6 Z" />
        <circle cx="-3" cy="-2.6" r="0.7" fill="#f4f1ea" />
      </g>
    </g>
  </g>

  <g v-if="is('hills', 'front') && festive?.easter" :transform="`translate(${easterHill.x} ${easterHill.y}) scale(${sx} 1)`">
    <EasterEggs :x="-40" :y="0" :s="2" :night="night" :seed="2" />
    <EasterEggs :x="46" :y="2" :s="1.8" :night="night" :seed="4" />
    <EasterBunny :x="0" :y="0" :s="2.1" :range="26" :night="night" :paused="paused" :delay="3" />
  </g>
  <!-- Fardos de feno no verão e no outono; espantalho fora do inverno -->
  <g v-if="is('hills', 'front') && harvest">
    <g v-for="(b, i) in hayBales" :key="i" :transform="`translate(${b.x} ${b.y}) scale(${sx} 1)`">
      <circle r="4.2" cy="-4.2" :fill="mixHex(colors[2], '#d8b45e', 0.75 * (1 - night * 0.8))" />
      <circle r="2.2" cy="-4.2" fill="none" :stroke="mixHex(colors[2], '#9c7a35', 0.7 * (1 - night * 0.8))" stroke-width="0.6" />
    </g>
  </g>
  <g
    v-if="is('hills', 'front') && scarecrowUp"
    :transform="`translate(${scarecrow.x} ${scarecrow.y}) scale(${sx} 1)`"
    :stroke="mixHex(colors[2], '#4a3a2a', 0.7 * (1 - night * 0.7))"
    stroke-width="1"
    stroke-linecap="round"
    fill="none"
  >
    <g class="scarecrow-body" :class="{ jolt: crows, paused }" :key="crows?.id ?? 0">
    <path d="M0 0 L0 -16 M-6 -12 L6 -12" />
    <circle cy="-17.6" r="1.8" :fill="mixHex(colors[2], '#d8b45e', 0.7 * (1 - night * 0.8))" stroke="none" />
    <path d="M-3 -19 L3 -19 M-1.6 -19 L-1.2 -21 L1.2 -21 L1.6 -19" />
    <path class="scarecrow-shirt" d="M-4.6 -12 L-3 -7 L3 -7 L4.6 -12 Z" :fill="mixHex(colors[2], '#a8442f', 0.6 * (1 - night * 0.8))" stroke="none" />
    </g>
    <!-- Corvos: ciscam, se assustam com o tranco do espantalho e saem voando -->
    <g v-if="crows" :key="crows.id" class="crows" :class="{ paused }" stroke="none">
      <g
        v-for="(c, i) in CROWS"
        :key="i"
        :transform="`translate(${c.x} ${c.y})`"
      >
        <g class="crow" :style="{ '--dx': `${c.dx}px`, '--dy': `${c.dy}px`, animationDelay: `${c.delay}s` }">
          <g :fill="mixHex('#16161c', colors[2], 0.15 + night * 0.4)">
            <g class="crow-perched" :style="{ animationDelay: `${c.delay}s` }">
              <g class="crow-peck" :style="{ animationDelay: `${-i * 0.4}s` }">
                <ellipse cx="0" cy="-1.2" rx="1.7" ry="1" />
                <circle cx="1.5" cy="-2" r="0.75" />
                <path d="M2.1 -2.2 L3.2 -1.9 L2.1 -1.6 Z" />
                <path d="M-1.4 -1.2 L-3 -0.6 L-1.4 -0.6 Z" />
              </g>
            </g>
            <g class="crow-flying" :style="{ animationDelay: `${c.delay}s` }">
              <ellipse cx="0" cy="-1.2" rx="1.6" ry="0.8" />
              <circle cx="1.6" cy="-1.6" r="0.7" />
              <path class="crow-wings" d="M-0.4 -1.4 Q-2.2 -4.6 -4.2 -3 M0.4 -1.4 Q2.2 -4.6 4.2 -3" fill="none" :stroke="mixHex('#16161c', colors[2], 0.15 + night * 0.4)" stroke-width="0.9" stroke-linecap="round" />
            </g>
          </g>
        </g>
      </g>
    </g>
  </g>
  <g v-if="sheep" :key="sheep.id" :ref="(el) => play(el, sheep!, () => (sheep = null))" opacity="0">
    <g :transform="`scale(${sx * 0.68 * (sheep.flip ? -1 : 1)} 0.68)`">
      <!-- Cão pastor correndo em volta do rebanho -->
      <g class="sheepdog">
        <g class="sheepdog-hop">
          <ellipse cx="0" cy="-3.4" rx="3.4" ry="1.6" fill="#2b2a30" />
          <ellipse cx="0.6" cy="-2.6" rx="1.6" ry="0.9" fill="#f2efe8" :opacity="1 - night * 0.6" />
          <circle cx="3.4" cy="-4.6" r="1.3" fill="#2b2a30" />
          <path d="M4.2 -4.4 L5.4 -4 L4.4 -3.6 Z" fill="#f2efe8" :opacity="1 - night * 0.6" />
          <path d="M-3.2 -3.8 Q-5 -5.4 -5.6 -4" fill="none" stroke="#2b2a30" stroke-width="0.8" stroke-linecap="round" />
          <path d="M-2 -2 L-2.4 0 M2 -2 L2.4 0" stroke="#2b2a30" stroke-width="0.7" />
        </g>
      </g>
      <g v-for="(dx, i) in [0, -20, -34]" :key="i" :transform="`translate(${dx} ${i === 1 ? 1 : 0})`">
        <line x1="-4" y1="-3" x2="-4" y2="0" stroke="#3a3a3a" stroke-width="1.2" />
        <line x1="4" y1="-3" x2="4" y2="0" stroke="#3a3a3a" stroke-width="1.2" />
        <ellipse cx="0" cy="-6" rx="7" ry="4.5" fill="#eeebe3" :opacity="1 - night * 0.6" />
        <ellipse cx="7" cy="-7" rx="2.6" ry="2" fill="#3a3a3a" />
      </g>
    </g>
  </g>


  <!-- Cidade: guindaste ao fundo, viaduto/estação/vapor no meio e avenida iluminada na frente -->
  <g v-if="is('city', 'back')" class="city-crane" :transform="`translate(${crane.x} ${crane.y + 1}) scale(${sx} 1)`">
    <g :fill="colors[0]" :stroke="colors[0]">
      <rect x="-1.1" y="-34" width="2.2" height="34" stroke="none" />
      <path d="M-1.1 -34 L0 -41 L1.1 -34 Z" stroke="none" />
      <line x1="0" y1="-40.5" x2="-13" y2="-34" stroke-width="0.6" opacity="0.8" />
      <line x1="0" y1="-40.5" x2="28" y2="-34" stroke-width="0.6" opacity="0.8" />
      <rect x="-15" y="-34.6" width="52" height="1.4" stroke="none" />
      <rect x="-13.5" y="-33.4" width="4.5" height="3" stroke="none" />
      <rect x="-2.4" y="-31.5" width="4.6" height="3.6" stroke="none" />
      <g class="crane-trolley" :class="{ idle: night >= 0.75 }">
        <rect x="-1.6" y="-33.4" width="3.2" height="1.4" stroke="none" />
        <line x1="0" y1="-32" x2="0" y2="-19" stroke-width="0.55" />
        <rect x="-2.6" y="-19" width="5.2" height="2" rx="0.4" stroke="none" />
      </g>
    </g>
    <g v-if="night > 0.25" class="crane-beacon" :opacity="Math.min(1, (night - 0.25) * 1.8)">
      <circle cx="36.5" cy="-34.5" r="3" fill="#ff4a4a" fill-opacity="0.24" />
      <circle cx="36.5" cy="-34.5" r="1.1" fill="#ff6262" />
    </g>
  </g>

  <template v-if="is('city', 'mid')">
    <!-- Heliponto num arranha-céu alto e helicóptero raro pousando/decolando -->
    <g class="city-helipad" :transform="`translate(${helipad.x} ${helipad.y}) scale(${sx} 1)`">
      <rect x="-9" y="-1.5" width="18" height="1.6" rx="0.4" :fill="mixHex(colors[1], '#cfd8ea', 0.25)" />
      <g v-if="night > 0.22" :opacity="Math.min(1, (night - 0.22) * 1.7)">
        <circle cx="-8" cy="-1.8" r="0.7" fill="#3ce38e" />
        <circle cx="8" cy="-1.8" r="0.7" fill="#3ce38e" />
      </g>

      <g v-if="helicopter" :key="helicopter.id" :transform="`scale(${helicopter.x} 1)`">
        <g class="city-helicopter" v-finished="() => (helicopter = null)">
          <!-- Facho de farol de pouso à noite -->
          <path v-if="night > 0.28" d="M5 -3 L19 7 L11 8 Z" fill="#fff5cf" :fill-opacity="Math.min(0.32, (night - 0.28) * 0.45)" />
          <!-- Esquis de pouso -->
          <path d="M-4.5 -1.5 L5.5 -1.5 M-2.2 -1.5 L-2.2 -3 M2.6 -1.5 L2.6 -3" fill="none" :stroke="colors[2]" stroke-width="0.65" stroke-linecap="round" />
          <!-- Cauda e estabilizador -->
          <path d="M-3.5 -4.6 L-12 -5.4 L-13.2 -7.4 L-11.8 -7.4 L-10.8 -5.6 L-3.5 -3.8 Z" :fill="night > 0.4 ? colors[2] : mixHex(colors[1], '#141c2c', 0.55)" />
          <!-- Cabine -->
          <ellipse cx="1" cy="-4.6" rx="5.2" ry="2.4" :fill="night > 0.4 ? colors[2] : mixHex(colors[1], '#1a2438', 0.55)" />
          <path d="M2.2 -6.2 Q5.4 -6 5.8 -4.3 L2.2 -4.3 Z" :fill="night > 0.25 ? '#ffe39e' : '#b9d4f2'" :fill-opacity="night > 0.25 ? 0.85 : 0.55" />
          <!-- Mastro e rotores -->
          <rect x="0.4" y="-8.1" width="0.9" height="1.4" :fill="colors[2]" />
          <rect class="heli-rotor" x="-8.5" y="-8.4" width="18" height="0.55" rx="0.25" :fill="night > 0.5 ? '#cfd8ee' : colors[2]" opacity="0.75" />
          <!-- Luz anticolisão piscando à noite -->
          <circle v-if="night > 0.22" class="heli-beacon" cx="-12.4" cy="-7.4" r="0.85" fill="#ff5858" />
        </g>
      </g>
    </g>

    <!-- Vapor suave nas chaminés dos prédios -->
    <g v-for="(s, i) in steamSpots" :key="`st-${i}`" class="city-steam" :transform="`translate(${s.x} ${s.y})`">
      <rect :x="-1.4 * sx" y="-3.5" :width="2.8 * sx" height="4" :fill="colors[1]" />
      <g :opacity="steamOpacity" :transform="`translate(0 -4) scale(${sx} 1)`">
        <circle
          v-for="(p, k) in s.puffs"
          :key="k"
          class="steam-puff"
          :r="p.r"
          fill="#eef3ff"
          :style="{
            '--dx': `${(8 + wind * 24).toFixed(1)}px`,
            animationDelay: `-${p.delay}s`,
          }"
        />
      </g>
    </g>

    <!-- Viaduto do metrô/trem elevado -->
    <g class="city-viaduct">
      <rect v-for="px in viaductPillars" :key="px" :x="px - 1.1 * sx" :y="VIADUCT_Y + 2" :width="2.2 * sx" height="24" :fill="viaductColor" opacity="0.88" />
      <rect x="0" :y="VIADUCT_Y" width="1440" height="2.3" :fill="viaductColor" />
      <rect x="0" :y="VIADUCT_Y" width="1440" height="0.6" fill="#ffffff" :fill-opacity="0.08 * (1 - night * 0.45)" />
    </g>

    <!-- Estação aérea (plano de trás: pórticos, plataforma, luz interna e passageiros esperando) -->
    <g class="city-station" :transform="`translate(${CITY_STATION_X} ${VIADUCT_Y}) scale(${sx} 1)`">
      <defs>
        <linearGradient :id="`stglow-${uid}`" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stop-color="#ffe7a3" stop-opacity="0.48" />
          <stop offset="1" stop-color="#ffe7a3" stop-opacity="0.05" />
        </linearGradient>
      </defs>
      <!-- Pórticos reforçados sob a estação -->
      <path d="M-42 2.2 L-36 2.2 L-33 24 L-45 24 Z M36 2.2 L42 2.2 L45 24 L33 24 Z" :fill="viaductColor" />
      <path d="M-36 6 Q0 2 36 6 L36 8.5 Q0 4.5 -36 8.5 Z" :fill="viaductColor" opacity="0.85" />
      <!-- Plataforma e painel de fundo translúcido -->
      <rect x="-58" y="-9.8" width="116" height="9.8" rx="1" :fill="stationBackColor" fill-opacity="0.52" />
      <rect v-if="night > 0.2" class="station-glow" x="-55" y="-11" width="110" height="11" :fill="`url(#stglow-${uid})`" :opacity="Math.min(1, (night - 0.2) * 1.6)" />
      <!-- Passageiros esperando na plataforma -->
      <g :fill="night > 0.45 ? colors[2] : mixHex(colors[2], '#0d1320', 0.45)" opacity="0.85">
        <g v-for="px in [-31, -14, 9, 27]" :key="px" :transform="`translate(${px} -0.5)`">
          <rect x="-0.75" y="-3.8" width="1.5" height="3.8" rx="0.4" />
          <circle cy="-4.7" r="0.8" />
        </g>
      </g>
      <rect x="-61" y="-0.6" width="122" height="3.6" rx="0.8" :fill="stationRoofColor" />
    </g>

    <!-- Trem elevado passando (entra sob a marquise e atrás das colunas frontais da estação) -->
    <g v-if="train" :key="train.id" class="city-train" :ref="(el) => play(el, train!, () => (train = null))" opacity="0">
      <defs v-if="night > 0.3">
        <linearGradient :id="`tbeam-${uid}`" x1="0" y1="0" x2="1" y2="0">
          <stop offset="0" stop-color="#fff6d6" stop-opacity="0.55" />
          <stop offset="1" stop-color="#fff6d6" stop-opacity="0" />
        </linearGradient>
      </defs>
      <g :transform="`scale(${sx * (train.flip ? -1 : 1)} 1)`">
        <path v-if="night > 0.3" d="M23 -3.5 L52 -6.5 L52 -0.5 Z" :fill="`url(#tbeam-${uid})`" :opacity="dark * 0.8" />
        <g v-for="(dx, k) in trainCarOffsets" :key="k" :transform="`translate(${dx} -0.4)`">
          <rect v-if="k > 0" x="22.4" y="-5.2" width="2.8" height="4.4" :fill="colors[2]" />
          <path v-if="k === 0" d="M0 0 L0 -6 L19 -6 Q22.5 -6 23.6 -2.4 L23.6 0 Z" :fill="trainBody" />
          <rect v-else x="0" y="-6" width="22.6" height="6" rx="1" :fill="trainBody" />
          <rect x="1" y="-2.1" width="20.6" height="0.7" :fill="expressTrain ? '#4ee2b8' : '#7aa7e8'" :opacity="expressTrain ? 0.78 : 0.45 * (1 - night * 0.6)" />
          <rect
            v-for="wx in [2.4, 7.2, 12, 16.8]"
            :key="wx"
            class="train-window"
            :x="wx"
            y="-4.8"
            width="3.4"
            height="2.1"
            rx="0.4"
            :fill="night > 0.25 ? '#ffe39e' : trainDarkWindow"
            :fill-opacity="night > 0.25 ? Math.min(0.95, 0.35 + night * 0.7) : 0.65"
          />
        </g>
      </g>
    </g>

    <!-- Estação aérea (plano da frente: colunas, guarda-corpo, marquise arqueada, luminárias e placar) -->
    <g class="city-station-front" :transform="`translate(${CITY_STATION_X} ${VIADUCT_Y}) scale(${sx} 1)`">
      <!-- Colunas sustentando a cobertura -->
      <rect v-for="cx in [-48, -24, 0, 24, 48]" :key="cx" :x="cx - 0.55" y="-11.4" width="1.1" height="11" :fill="stationRoofColor" />
      <!-- Guarda-corpo frontal translúcido -->
      <rect x="-57" y="-2.1" width="114" height="1.5" fill="#dce6f7" :fill-opacity="0.18 + (1 - night) * 0.14" />
      <!-- Luminárias sob a marquise à noite -->
      <g v-if="night > 0.2" :opacity="Math.min(1, (night - 0.2) * 1.8)">
        <rect v-for="lx in [-36, -12, 12, 36]" :key="lx" :x="lx - 6" y="-10.6" width="12" height="1" rx="0.5" fill="#fff3c9" />
      </g>
      <!-- Marquise arqueada -->
      <path d="M-60 -10.2 Q0 -16.8 60 -10.2 L58 -8.6 Q0 -14.6 -58 -8.6 Z" :fill="stationRoofColor" />
      <path d="M-59 -10.3 Q0 -16.7 59 -10.3" fill="none" stroke="#ffffff" :stroke-opacity="0.16 * (1 - night * 0.5)" stroke-width="0.6" />
      <!-- Placar central da estação (sinaliza agentes trabalhando ou esperando) -->
      <rect x="-8.5" y="-12.2" width="17" height="2.4" rx="0.6" :fill="colors[2]" />
      <rect
        class="station-board"
        :class="agentState || 'idle'"
        x="-6.8"
        y="-11.5"
        width="13.6"
        height="1"
        rx="0.4"
        :fill="stationBoardColor"
        :fill-opacity="agentState && agentState !== 'idle' ? 0.95 : night > 0.2 ? 0.88 : 0.55"
      />
    </g>
  </template>

  <g v-if="is('city', 'front')" class="city-avenue">
    <!-- Boulevard de árvores urbanas na praça abaixo da estação aérea (mudam com a estação do ano) -->
    <g class="city-park">
      <g v-for="(tr, ti) in parkTrees" :key="ti" class="park-tree" :transform="`translate(${tr.x} ${tr.y + 0.8}) scale(${sx * tr.scale} ${tr.scale})`">
        <rect x="-0.55" y="-4.2" width="1.1" height="4.4" :fill="mixHex(colors[2], '#2c241d', 0.35)" />
        <template v-if="season === 'winter' && !snowy">
          <!-- Inverno seco: galhos finos e copa rala -->
          <path d="M0 -3.6 L-2.2 -6.4 M0 -4.2 L2.1 -6.8 M0 -3.8 L0 -7.4" fill="none" :stroke="treeCanopyColor(tr.variant)" stroke-width="0.6" stroke-linecap="round" />
          <ellipse class="park-canopy" cx="0" cy="-6.2" rx="3.1" ry="2.3" :fill="treeCanopyColor(tr.variant)" fill-opacity="0.45" />
        </template>
        <template v-else>
          <ellipse class="park-canopy" cx="0" cy="-6.2" rx="3.7" ry="3.1" :fill="treeCanopyColor(tr.variant)" />
          <circle cx="-1.6" cy="-5.5" r="2.1" :fill="treeCanopyColor((tr.variant + 1) % 3)" opacity="0.88" />
          <circle cx="1.6" cy="-5.4" r="2" :fill="treeCanopyColor((tr.variant + 2) % 3)" opacity="0.85" />
          <!-- Florzinhas sutis na primavera -->
          <template v-if="season === 'spring'">
            <circle cx="-1.2" cy="-7.1" r="0.55" :fill="tr.variant === 1 ? '#ffe082' : '#f5a8cb'" :opacity="0.85 * (1 - night * 0.55)" />
            <circle cx="1.4" cy="-6.3" r="0.5" :fill="tr.variant === 1 ? '#ffe082' : '#f5a8cb'" :opacity="0.85 * (1 - night * 0.55)" />
          </template>
          <!-- Neve acumulada nas copas no inverno nevado -->
          <path v-if="snowy" class="park-snow" d="M-3.3 -6.4 Q0 -9.7 3.3 -6.4 Q1.5 -7.2 0 -6.8 Q-1.5 -7.2 -3.3 -6.4 Z" fill="#eef4ff" :fill-opacity="0.85 * (1 - night * 0.4)" />
        </template>
      </g>
    </g>

    <defs v-if="night > 0.2">
      <radialGradient :id="`lamp-${uid}`" cx="0.5" cy="0.15" r="0.85">
        <stop offset="0" stop-color="#ffe69c" stop-opacity="0.34" />
        <stop offset="1" stop-color="#ffe69c" stop-opacity="0" />
      </radialGradient>
    </defs>

    <!-- Postes de iluminação ao longo da avenida -->
    <g class="city-streetlights">
      <g v-for="lx in streetlights" :key="lx" :transform="`translate(${lx} 264) scale(${sx} 1)`">
        <path d="M0 0 L0 -8.5 Q0 -10 2.4 -10" fill="none" :stroke="mixHex(colors[2], colors[0], 0.35)" stroke-width="0.65" />
        <template v-if="night > 0.2">
          <ellipse class="streetlight-glow" cx="2.6" cy="-2.5" rx="13" ry="7.5" :fill="`url(#lamp-${uid})`" :opacity="Math.min(1, (night - 0.2) * 1.5)" />
          <circle cx="2.6" cy="-9.9" r="0.85" fill="#fff0be" :opacity="Math.min(0.95, (night - 0.2) * 1.8)" />
        </template>
      </g>
    </g>

    <rect x="0" y="264" width="1440" height="0.8" fill="#ffffff" :fill-opacity="0.05 + night * 0.04" />
    <g
      v-for="(c, i) in cars"
      :key="i"
      class="car"
      :class="{ back: c.lane }"
      :style="{
        animationDuration: `${c.duration}s`,
        animationDelay: `-${c.delay}s`,
      }"
    >
      <g :transform="`scale(${sx} 1)`">
        <template v-if="c.lane === 0">
          <!-- Silhueta diurna indo para a direita -->
          <rect v-if="night < 0.7" x="0" :y="c.bus ? 255.4 : 256.8" :width="c.bus ? 13 : 6.8" :height="c.bus ? 3.4 : 2.2" rx="0.9" :fill="dayCarColor" :opacity="1 - night * 1.2" />
          <!-- Faróis noturnos indo para a direita -->
          <g v-if="night > 0.32" :opacity="Math.min(1, (night - 0.32) * 1.9)">
            <rect v-if="c.bus" x="2" y="256.4" width="7.5" height="1.2" rx="0.3" fill="#ffe39e" fill-opacity="0.55" />
            <rect :x="c.bus ? 11.5 : 4.6" y="257.2" width="2.5" height="1.5" rx="0.5" fill="#fff4cf" />
            <rect :x="c.bus ? 14 : 7.1" y="257.4" width="4.5" height="1.1" rx="0.5" fill="#fff4cf" fill-opacity="0.28" />
          </g>
        </template>
        <template v-else>
          <!-- Silhueta diurna indo para a esquerda -->
          <rect v-if="night < 0.7" x="0" :y="c.bus ? 260.4 : 261.6" :width="c.bus ? 13 : 6.8" :height="c.bus ? 3.4 : 2.2" rx="0.9" :fill="dayCarColor" :opacity="1 - night * 1.2" />
          <!-- Lanternas vermelhas indo para a esquerda -->
          <g v-if="night > 0.32" :opacity="Math.min(1, (night - 0.32) * 1.9)">
            <rect v-if="c.bus" x="3.5" y="261.4" width="7.5" height="1.2" rx="0.3" fill="#ffe39e" fill-opacity="0.5" />
            <rect :x="c.bus ? 11.2 : 5" y="262.1" width="2.3" height="1.4" rx="0.5" fill="#ff5252" />
            <rect :x="c.bus ? 13.5 : 7.3" y="262.2" width="3.5" height="1.1" rx="0.5" fill="#ff5252" fill-opacity="0.28" />
          </g>
        </template>
      </g>
    </g>
  </g>

</template>

<style scoped>
/* Rajada: inclina a planta inteira para o lado do vento e volta devagar. */
.lean {
  transform-box: fill-box;
  transform-origin: 50% 100%;
  transition: transform 2.2s ease-in-out;
}
.mist {
  transition: opacity 20s linear;
}
.mist ellipse {
  animation: drift 40s ease-in-out infinite alternate;
}
@keyframes drift {
  to {
    transform: translateX(60px);
  }
}
.beam {
  transform-box: view-box;
  transform-origin: 0 -34px;
  animation: sweep 8s linear infinite;
}
@keyframes sweep {
  0% {
    transform: scaleX(1);
  }
  25% {
    transform: scaleX(0.04);
    opacity: 0.9;
  }
  50% {
    transform: scaleX(-1);
  }
  75% {
    transform: scaleX(0.04);
    opacity: 0.05;
  }
  100% {
    transform: scaleX(1);
  }
}
.whale {
  transform-box: fill-box;
  transform-origin: center;
  animation: breach 3.2s ease-in-out forwards;
}
@keyframes breach {
  0% {
    transform: translate(-30px, 34px) rotate(-35deg);
  }
  45% {
    transform: translate(0, -16px) rotate(-8deg);
  }
  100% {
    transform: translate(34px, 40px) rotate(40deg);
  }
}
.splash {
  opacity: 0;
  animation: splash 3.2s ease-out forwards;
}
@keyframes splash {
  0%,
  10% {
    opacity: 0;
    transform: translateY(6px);
  }
  20% {
    opacity: 0.9;
  }
  45% {
    opacity: 0;
    transform: translateY(-8px);
  }
  80% {
    opacity: 0;
  }
  88% {
    opacity: 0.9;
    transform: translate(34px, -6px);
  }
  100% {
    opacity: 0;
    transform: translate(34px, -12px);
  }
}
.car {
  animation: drive linear infinite;
}
.car.back {
  animation-name: drive-back;
}
.station-board.waiting,
.station-board.working {
  animation: board-pulse 2.2s ease-in-out infinite;
}
.city-helicopter {
  opacity: 0;
  animation: heli-mission 13s ease-in-out forwards;
}
@keyframes heli-mission {
  0% {
    transform: translate(-115px, -78px) rotate(8deg);
    opacity: 0;
  }
  8% {
    opacity: 1;
  }
  34% {
    transform: translate(0, -7px) rotate(1deg);
  }
  42%,
  64% {
    transform: translate(0, 0) rotate(0deg);
    opacity: 1;
  }
  73% {
    transform: translate(3px, -10px) rotate(-7deg);
  }
  92% {
    opacity: 1;
  }
  100% {
    transform: translate(135px, -90px) rotate(-9deg);
    opacity: 0;
  }
}
.heli-rotor {
  transform-box: fill-box;
  transform-origin: center;
  animation: rotor-spin 0.14s linear infinite alternate;
}
@keyframes rotor-spin {
  from {
    transform: scaleX(1);
  }
  to {
    transform: scaleX(0.18);
  }
}
.heli-beacon {
  animation: crane-blink 1.1s steps(1) infinite;
}
@keyframes board-pulse {
  0%,
  100% {
    opacity: 1;
  }
  50% {
    opacity: 0.38;
  }
}
.crane-trolley {
  transform: translateX(10px);
  animation: trolley 18s ease-in-out infinite alternate;
}
.crane-trolley.idle {
  animation: none;
  transform: translateX(14px);
}
@keyframes trolley {
  from {
    transform: translateX(8px);
  }
  to {
    transform: translateX(29px);
  }
}
.crane-beacon {
  animation: crane-blink 3.2s ease-in-out infinite;
}
@keyframes crane-blink {
  0%,
  100% {
    opacity: 0.95;
  }
  50% {
    opacity: 0.2;
  }
}
.cable-car {
  animation: cable linear infinite;
}
/* Ida (8%→46%), parada no alto (46%→54%), volta (54%→92%), parada embaixo; pontos sobre a curva do cabo. */
@keyframes cable {
  0%,
  8% {
    transform: translate(420px, 44px);
    animation-timing-function: ease-in;
  }
  17.5% {
    transform: translate(490px, 55.6px);
  }
  27% {
    transform: translate(560px, 62.5px);
  }
  36.5% {
    transform: translate(630px, 64.6px);
    animation-timing-function: ease-out;
  }
  46%,
  54% {
    transform: translate(700px, 62px);
    animation-timing-function: ease-in;
  }
  63.5% {
    transform: translate(630px, 64.6px);
  }
  73% {
    transform: translate(560px, 62.5px);
  }
  82.5% {
    transform: translate(490px, 55.6px);
    animation-timing-function: ease-out;
  }
  92%,
  100% {
    transform: translate(420px, 44px);
  }
}
.trail-lamp {
  opacity: 0;
  animation: trail linear infinite;
}
/* Ziguezague subindo a encosta do meio (x 700→845), sempre abaixo da crista. */
@keyframes trail {
  0% {
    transform: translate(700px, 150px);
    opacity: 0;
  }
  4% {
    opacity: 1;
  }
  14% {
    transform: translate(760px, 146px);
  }
  28% {
    transform: translate(725px, 138px);
  }
  42% {
    transform: translate(790px, 132px);
  }
  56% {
    transform: translate(760px, 124px);
  }
  70% {
    transform: translate(820px, 118px);
  }
  82% {
    transform: translate(802px, 113px);
  }
  94% {
    transform: translate(845px, 104px);
    opacity: 1;
  }
  100% {
    transform: translate(845px, 104px);
    opacity: 0;
  }
}
.furrow {
  stroke-dashoffset: var(--len);
  animation-name: furrow-draw, furrow-fade;
  animation-timing-function: linear, ease-in;
  animation-fill-mode: forwards, forwards;
}
@keyframes furrow-draw {
  to {
    stroke-dashoffset: 0;
  }
}
@keyframes furrow-fade {
  to {
    opacity: 0;
  }
}
.sheepdog {
  animation: herd 7s ease-in-out infinite;
}
/* Corre de trás do rebanho até a frente e volta, virando nas pontas. */
@keyframes herd {
  0% {
    transform: translateX(-50px) scaleX(1);
  }
  46% {
    transform: translateX(12px) scaleX(1);
  }
  50% {
    transform: translateX(12px) scaleX(-1);
  }
  96% {
    transform: translateX(-50px) scaleX(-1);
  }
  100% {
    transform: translateX(-50px) scaleX(1);
  }
}
.sheepdog-hop {
  animation: hop 0.35s ease-in-out infinite alternate;
}
@keyframes hop {
  to {
    transform: translateY(-1.2px);
  }
}
.kite {
  transform-origin: 0.6px -4px;
  animation: kite-sway ease-in-out infinite alternate;
}
@keyframes kite-sway {
  from {
    transform: rotate(calc(var(--sway) * -1));
  }
  to {
    transform: rotate(var(--sway));
  }
}
.kite-tail {
  animation: kite-tail 0.9s ease-in-out infinite alternate;
}
@keyframes kite-tail {
  to {
    transform: skewX(14deg);
  }
}
.cloud-shadow {
  animation: cloud-pass linear infinite;
}
@keyframes cloud-pass {
  from {
    transform: translateX(-300px);
  }
  to {
    transform: translateX(1740px);
  }
}
.hill-owl-eyes {
  animation: owl-look 9s ease-in-out infinite;
}
@keyframes owl-look {
  0%,
  30% {
    transform: translateX(0);
  }
  36%,
  60% {
    transform: translateX(0.6px);
  }
  66%,
  88% {
    transform: translateX(-0.6px);
  }
  90% {
    transform: translateX(-0.6px) scaleY(0.1);
  }
  92%,
  100% {
    transform: translateX(0);
  }
}
.barn-wait {
  animation: barn-wait 1.2s ease-in-out infinite;
}
@keyframes barn-wait {
  50% {
    opacity: 0.25;
  }
}
.hare-hop {
  animation: hare-hop 0.55s ease-out infinite;
}
@keyframes hare-hop {
  0%,
  100% {
    transform: translateY(0);
  }
  45% {
    transform: translateY(-3.2px);
  }
}
.rooster .crow {
  opacity: 0;
  animation: crow 4s ease-out infinite;
}
@keyframes crow {
  0%,
  60% {
    opacity: 0;
    transform: translateX(0);
  }
  70% {
    opacity: 1;
  }
  100% {
    opacity: 0;
    transform: translateX(2px);
  }
}
.steam-puff {
  opacity: 0;
  animation: steam-rise 5.4s ease-out infinite;
}
@keyframes steam-rise {
  0% {
    transform: translate(0, 0) scale(0.5);
    opacity: 0;
  }
  20% {
    opacity: 0.85;
  }
  100% {
    transform: translate(var(--dx), -22px) scale(1.7);
    opacity: 0;
  }
}
@keyframes drive {
  from {
    transform: translateX(-20px);
  }
  to {
    transform: translateX(1460px);
  }
}
@keyframes drive-back {
  from {
    transform: translateX(1460px);
  }
  to {
    transform: translateX(-20px);
  }
}
.owl {
  transform-box: fill-box;
  transform-origin: center;
  animation: owl 7s infinite;
}
@keyframes owl {
  0%,
  92%,
  100% {
    transform: scaleY(1);
  }
  95% {
    transform: scaleY(0.1);
  }
}
.fish {
  transform-box: fill-box;
  transform-origin: center;
  animation: jump 1.1s ease-in-out forwards;
}
@keyframes jump {
  0% {
    transform: translate(0, 4px) rotate(-60deg);
    opacity: 0;
  }
  10% {
    opacity: 1;
  }
  50% {
    transform: translate(14px, -20px) rotate(0deg);
  }
  90% {
    opacity: 1;
  }
  100% {
    transform: translate(28px, 4px) rotate(60deg);
    opacity: 0;
  }
}
.ring {
  transform-box: fill-box;
  transform-origin: center;
  opacity: 0;
  animation: ring 2.4s ease-out forwards;
}
.ring2 {
  animation-delay: 0.3s;
}
.ring3 {
  animation-delay: 1s;
}
.ring4 {
  animation-delay: 1.3s;
}
@keyframes ring {
  0% {
    transform: scale(0.2);
    opacity: 0.7;
  }
  100% {
    transform: scale(1.8);
    opacity: 0;
  }
}
.sway {
  animation: sway ease-in-out infinite alternate;
}
@keyframes sway {
  from {
    transform: rotate(calc(var(--a) * -0.4));
  }
  to {
    transform: rotate(var(--a));
  }
}
@media (prefers-reduced-motion: reduce) {
  .spin,
  .mist ellipse,
  .beam,
  .car,
  .station-board,
  .crane-trolley,
  .crane-beacon,
  .steam-puff,
  .owl,
  .sway {
    animation: none;
  }
}
/* Movimento reduzido pedido pelo app (Ajustes › Energia): as mesmas regras. */
:root.deskweb-reduce-motion .spin,
:root.deskweb-reduce-motion .mist ellipse,
:root.deskweb-reduce-motion .beam,
:root.deskweb-reduce-motion .car,
:root.deskweb-reduce-motion .station-board,
:root.deskweb-reduce-motion .crane-trolley,
:root.deskweb-reduce-motion .crane-beacon,
:root.deskweb-reduce-motion .steam-puff,
:root.deskweb-reduce-motion .owl,
:root.deskweb-reduce-motion .sway {
  animation: none;
}
.scarecrow-body.jolt {
  transform-box: fill-box;
  transform-origin: 50% 100%;
  animation: scarecrow-jolt 14s ease-in-out forwards;
}
@keyframes scarecrow-jolt {
  0%,
  29% {
    transform: rotate(0);
  }
  30.5% {
    transform: rotate(-7deg);
  }
  32% {
    transform: rotate(6deg);
  }
  34% {
    transform: rotate(-3deg);
  }
  36%,
  100% {
    transform: rotate(0);
  }
}
/*
 * Pousado até o tranco (~4,2 s), pulinho de susto e voo para longe: sobe em direção ao horizonte
 * diminuindo (perspectiva) e cada vez mais devagar, e só some quando já é um pontinho.
 */
.crow {
  transform-box: fill-box;
  transform-origin: 50% 50%;
  animation: crow-flee 14s forwards;
}
@keyframes crow-flee {
  0%,
  31% {
    transform: translate(0, 0) scale(1);
    opacity: 1;
    animation-timing-function: ease-out;
  }
  33.5% {
    transform: translate(calc(var(--dx) * 0.06), -5px) scale(1.05);
    animation-timing-function: cubic-bezier(0.25, 0.6, 0.4, 1);
  }
  90% {
    opacity: 1;
  }
  100% {
    transform: translate(var(--dx), var(--dy)) scale(0.12);
    opacity: 0;
  }
}
.crow-perched {
  animation: crow-until 14s steps(1, end) forwards;
}
@keyframes crow-until {
  0% {
    visibility: visible;
  }
  32%,
  100% {
    visibility: hidden;
  }
}
.crow-flying {
  visibility: hidden;
  animation: crow-after 14s steps(1, end) forwards;
}
@keyframes crow-after {
  0% {
    visibility: hidden;
  }
  32%,
  100% {
    visibility: visible;
  }
}
.crow-peck {
  transform-box: fill-box;
  transform-origin: 30% 100%;
  animation: crow-peck 0.9s ease-in-out infinite alternate;
}
@keyframes crow-peck {
  0%,
  60% {
    transform: rotate(0);
  }
  100% {
    transform: rotate(22deg);
  }
}
.crow-wings {
  transform-box: fill-box;
  transform-origin: 50% 100%;
  animation: crow-flap 0.16s ease-in-out infinite alternate;
}
@keyframes crow-flap {
  to {
    transform: scaleY(-0.6);
  }
}
.crows.paused *,
.scarecrow-body.paused {
  animation-play-state: paused;
}
@media (prefers-reduced-motion: reduce) {
  .crow-peck,
  .crow-wings {
    animation: none;
  }
}
:root.deskweb-reduce-motion .crow-peck,
:root.deskweb-reduce-motion .crow-wings {
  animation: none;
}
</style>
