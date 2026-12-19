<script setup lang="ts">
// Vida nas dunas, no SVG 1440×340 da paisagem, nas mesmas três alturas do LandLife:
// `back` (fundo: miragem e névoa), `mid` (oásis, tenda, caravana, redemoinho) e `front` (raposa, lagarto, escaravelho).
// Em todas: sombra nas faces das dunas pelo lado do sol, ondulações na areia e areia voando das cristas.
// O SVG estica na largura da tela: `scale(sx 1)` desfaz isso para os bichos não ficarem largos.
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { gustLean } from './gust'
import { seeded } from './geometry'
import { mixHex } from './scene'
import MusicNotes from './MusicNotes.vue'
import type { Festive } from './holidays'
import XmasLights from './XmasLights.vue'
import Bunting from './Bunting.vue'
import EasterEggs from './EasterEggs.vue'
import Serpentine from './Serpentine.vue'
import Pumpkin from './Pumpkin.vue'
import { groundY, type CityAgentState, type Moments } from './life'
import { duneCrests, duneShadeFaces, type DesertWeather } from './desert'
import type { RareEventTrigger } from './debug'
import { useRecurring } from './recurring'

const props = defineProps<{
  part: 'back' | 'mid' | 'front'
  layers: readonly [string, string, string] | null
  colors: readonly [string, string, string]
  night: number
  moments: Moments
  wind: number
  /** Rajada de vento (SkyScene): inclina as plantas por alguns segundos. */
  gust?: boolean
  width: number
  paused: boolean
  often?: boolean
  hour: number
  cpu?: number | null
  /** 'working' acende a fogueira do acampamento; 'waiting' acende o lampião em âmbar. */
  agentState?: CityAgentState
  rareEvent?: RareEventTrigger | null
  /** Música tocando no Mac: notas saem da casa. */
  music?: boolean
  /** Datas comemorativas (enfeites de Natal na temporada, brilho dos fogos no Réveillon). */
  festive?: Festive
  desert: DesertWeather
  /** Posição do sol na caixa (0 a 1440); null com o sol abaixo do horizonte. */
  sunX: number | null
}>()

const layer = { back: 0, mid: 1, front: 2 }[props.part] as 0 | 1 | 2
const sx = computed(() => 1440 / Math.max(1, props.width))
const day = computed(() => props.moments.day)
const dark = computed(() => Math.min(1, props.night * 1.4))
const lowSun = computed(() => props.moments.dawn || props.moments.dusk)
const uid = Math.random().toString(36).slice(2, 8)
const between = (min: number, max: number) => min + Math.random() * (max - min)
const ground = (l: 0 | 1 | 2, x: number) => groundY('dunes', l, Math.min(1440, Math.max(0, x))) ?? 150
const pace = (first: boolean, firstRange: [number, number], range: [number, number]) =>
  props.often ? between(3, 6) : first ? between(...firstRange) : between(...range)
const canMove = () => !props.paused && !props.desert.sandstorm

// ——— Sombra nas faces das dunas, do lado oposto ao sol ———
const shade = computed(() => {
  if (props.sunX === null) return null
  const strength = (1 - props.night) * (lowSun.value ? 0.3 : 0.14)
  if (strength <= 0.01) return null
  // Rampa suave: a crista das dunas é arredondada, então a sombra começa um pouco antes dela,
  // fica mais forte logo depois e clareia até a baixada.
  const stops: { offset: number; opacity: number }[] = []
  const faces = duneShadeFaces(layer, props.sunX).sort((a, b) => Math.min(a.crest, a.trough) - Math.min(b.crest, b.trough))
  for (const f of faces) {
    const dir = f.trough > f.crest ? 1 : -1
    const ramp = [
      { offset: f.crest - dir * 70, opacity: 0 },
      { offset: f.crest + dir * 60, opacity: strength },
      { offset: f.trough - dir * 40, opacity: strength * 0.35 },
      { offset: f.trough, opacity: 0 },
    ]
    stops.push(...(dir === 1 ? ramp : ramp.reverse()))
  }
  return stops.map((s) => ({ offset: Math.min(1, Math.max(0, s.offset / 1440)), opacity: s.opacity }))
})

// ——— Ondulações na areia: mais visíveis com o sol baixo (luz rasante) ———
const RIPPLE_DEPTH = [26, 26, 60]
const ripples = (() => {
  const rand = seeded(401 + layer * 17)
  return Array.from({ length: layer === 2 ? 30 : 18 }, () => {
    const x = rand() * 1440
    const y = ground(layer, x) + 5 + rand() * RIPPLE_DEPTH[layer]!
    const w = 26 + rand() * 50
    const bend = 1.5 + rand() * 2.5
    return `M${(x - w / 2).toFixed(0)} ${y.toFixed(1)} Q${x.toFixed(0)} ${(y - bend).toFixed(1)} ${(x + w / 2).toFixed(0)} ${y.toFixed(1)}`
  })
})()
const rippleOpacity = computed(() => (1 - props.night * 0.85) * (lowSun.value ? 0.55 : 0.25))
const rippleLight = computed(() => mixHex(props.colors[layer], '#fff1cf', 0.3 * (1 - dark.value)))
const rippleDark = computed(() => mixHex(props.colors[layer], '#2a1a0c', 0.3))

// ——— Areia voando das cristas, a favor do vento ———
const plumes = computed(() => {
  const lift = props.desert.sandLift
  const count = 2 + Math.round(lift * 6)
  return duneCrests(layer).map((c, i) => ({
    x: c.x,
    y: c.y,
    wisps: Array.from({ length: count }, (_, k) => ({
      dy: (k % 3) * 1.6 - 1,
      rx: 4 + ((k * 7 + i) % 5),
      delay: ((k * 0.61 + i * 0.37) % 3).toFixed(2),
    })),
  }))
})
const plumeSeconds = computed(() => (3.6 - props.desert.sandLift * 2.2).toFixed(1))
const plumeReach = computed(() => 40 + props.desert.sandLift * 90)
const plumeOpacity = computed(() => (0.12 + props.desert.sandLift * 0.7) * (1 - props.night * 0.6))
const sandLight = computed(() => mixHex('#f3dcaa', props.colors[layer], 0.35 + dark.value * 0.4))

// ——— Miragem (fundo): faixa de "água" tremendo no horizonte ———
const MIRAGES = [
  { x: 900, y: 151, rx: 190 },
  { x: 230, y: 152, rx: 110 },
]
const mirageColor = computed(() => mixHex('#cfe6f5', '#f4e6c8', 0.25))

// ——— Névoa baixa nas baixadas ———
const MIST = [
  [{ x: 900, y: 146, rx: 280 }],
  [{ x: 1020, y: 172, rx: 240 }, { x: 60, y: 176, rx: 200 }],
  [{ x: 1200, y: 192, rx: 280 }],
][layer]!
const mistColor = computed(() => mixHex('#f2efe8', '#3c4258', dark.value))

// ——— Flores do deserto depois da chuva ———
const FLOWER_COLORS = ['#f06aa0', '#ffd24a', '#b583e0', '#ff8a4c', '#fff4ef']
const flowers = (() => {
  if (layer === 0) return []
  const rand = seeded(919 + layer)
  return Array.from({ length: layer === 2 ? 46 : 22 }, () => {
    const x = 10 + rand() * 1420
    return {
      x,
      y: ground(layer, x) + 2 + rand() * (layer === 2 ? 40 : 10),
      color: FLOWER_COLORS[Math.floor(rand() * FLOWER_COLORS.length)]!,
      size: 1.1 + rand() * 1.1,
      delay: (rand() * 4).toFixed(1),
    }
  })
})()

// ——— Oásis (meio): lago, palmeiras e capim, na baixada ———
const pond = { x: 1012, y: ground(1, 1012) + 3 }
const pondColor = computed(() => mixHex('#79c0e4', '#1d2848', dark.value))
const palms = [
  { x: 968, size: 1, lean: -6, delay: 0 },
  { x: 1050, size: 0.82, lean: 5, delay: 1.3 },
  { x: 1082, size: 0.62, lean: 9, delay: 0.6 },
].map((p) => ({ ...p, y: ground(1, p.x) + 1 }))
const FRONDS = [-150, -118, -86, -55, -24, 8]
const palmGreen = computed(() => mixHex(mixHex('#4f7a3a', props.colors[2], 0.25), props.colors[2], dark.value))
const trunkColor = computed(() => mixHex('#7a5636', props.colors[2], 0.4 + dark.value * 0.6))
const leanStyle = computed(() => ({ transform: `rotate(${props.gust ? (gustLean(props.wind) * 0.6).toFixed(1) : 0}deg)` }))
const palmSway = computed(() => 1.5 + props.wind * 7 + (props.desert.sandstorm ? 6 : 0))
const tufts = [976, 994, 1034, 1046].map((x) => ({ x, y: ground(1, x) + 2 }))

// ——— Acampamento beduíno: tenda, fogueira e lampião ———
const tent = { x: 1180, y: ground(1, 1180) + 1 }
const fire = { x: 1222, y: ground(1, 1222) + 1 }
const working = computed(() => props.agentState === 'working')
const waiting = computed(() => props.agentState === 'waiting')
/** De noite a fogueira fica acesa; trabalhando, mais alta. De dia, só com os agentes trabalhando. */
const fireLevel = computed(() => {
  if (props.desert.sandstorm) return 0
  if (props.night > 0.5) return working.value ? 1 : 0.55
  return working.value ? 0.4 : 0
})
const tentColor = computed(() => mixHex('#4a3426', props.colors[2], 0.3 + dark.value * 0.5))
const tentStripe = computed(() => mixHex('#a4553a', props.colors[2], 0.35 + dark.value * 0.6))

// ——— Rochas e o lagarto (frente) ———
const rock = { x: 300, y: ground(2, 300) + 6 }
const rockColor = computed(() => mixHex('#7d6650', props.colors[2], 0.45 + dark.value * 0.5))

// ——— Quem anda: animações pela Web Animations API, quadro a quadro pelo chão ———
interface Frame {
  x: number
  y: number
  angle?: number
  offset?: number
  opacity?: number
}
const played = new WeakSet<Element>()
function animate(el: unknown, frames: Frame[], seconds: number, flip: boolean, options: { delay?: number; done?: () => void; scale?: number } = {}) {
  if (!(el instanceof Element) || played.has(el)) return
  played.add(el)
  const k = (options.scale ?? 1) * sx.value
  const animation = el.animate(
    frames.map((f, i) => ({
      transform: `translate(${f.x}px, ${f.y}px) scale(${flip ? -k : k}, ${options.scale ?? 1}) rotate(${((flip ? -1 : 1) * (f.angle ?? 0)).toFixed(2)}deg)`,
      opacity: f.opacity ?? 1,
      offset: f.offset ?? i / (frames.length - 1),
    })),
    { duration: seconds * 1000, delay: (options.delay ?? 0) * 1000, easing: 'linear', fill: 'both' },
  )
  if (options.done) animation.onfinish = options.done
}

/** Quadros pelo chão da camada, com a inclinação da encosta como ela aparece na tela. */
function groundFrames(l: 0 | 1 | 2, from: number, to: number, steps: number, lift = 0): Frame[] {
  return Array.from({ length: steps + 1 }, (_, i) => {
    const x = from + ((to - from) * i) / steps
    const y = ground(l, x) + lift
    const slope = (ground(l, x + 4) - ground(l, x - 4)) / 8
    return { x, y, angle: (Math.atan(slope * sx.value) * 180) / Math.PI }
  })
}

// ——— Caravana: condutor de turbante, camelos amarrados em fila e um filhote ———
interface Member {
  kind: 'driver' | 'camel' | 'calf'
  /** Distância até o condutor, em pixels da tela. */
  gap: number
  /** Distância até quem vai na frente (para a corda). */
  ahead: number
  bags: string
  carpet?: boolean
}
const MEMBERS: Member[] = [
  { kind: 'driver', gap: 0, ahead: 0, bags: '' },
  { kind: 'camel', gap: 34, ahead: 34, bags: '#b0473a' },
  { kind: 'camel', gap: 74, ahead: 40, bags: '#3f7f86', carpet: true },
  { kind: 'camel', gap: 114, ahead: 40, bags: '#c79a3c' },
  { kind: 'calf', gap: 150, ahead: 36, bags: '' },
]
interface Caravan {
  id: number
  toRight: boolean
  from: number
  to: number
  duration: number
  frames: Frame[]
}
const caravan = ref<Caravan | null>(null)
const prints = ref<{ id: number; toRight: boolean; delay: number; reveal: number; fade: number } | null>(null)
let caravanCount = 0
function startCaravan(duration: number) {
  const toRight = Math.random() < 0.5
  const [from, to] = toRight ? [-170, 1610] : [1610, -170]
  const id = ++caravanCount
  caravan.value = { id, toRight, from, to, duration, frames: groundFrames(1, from, to, 48, 1) }
  const span = Math.abs(to - from)
  const enter = (170 / span) * duration
  prints.value = {
    id,
    toRight,
    delay: enter + (MEMBERS[1]!.gap * sx.value * duration) / span,
    reveal: (1440 / span) * duration,
    fade: duration * 1.4 + 60 / (0.3 + props.desert.sandLift),
  }
}
const memberDelay = (m: Member) => (caravan.value ? (m.gap * sx.value * caravan.value.duration) / Math.abs(caravan.value.to - caravan.value.from) : 0)
useRecurring(
  () => props.part === 'mid' && canMove() && !caravan.value,
  (first) => (props.often ? 3 : day.value ? (first ? between(20, 70) : between(150, 420)) : first ? between(60, 200) : between(400, 900)),
  () => startCaravan(props.often ? 45 : 100),
)
const caravanDone = (id: number) => {
  if (caravan.value?.id === id) caravan.value = null
}
/** Revela as pegadas atrás da caravana e o vento apaga devagar. */
function playPrints(el: unknown) {
  const p = prints.value
  if (!(el instanceof Element) || !p || played.has(el)) return
  played.add(el)
  el.animate([{ transform: 'scaleX(0)' }, { transform: 'scaleX(1)' }], { duration: p.reveal * 1000, delay: p.delay * 1000, easing: 'linear', fill: 'both' })
}
function fadePrints(el: unknown) {
  const p = prints.value
  if (!(el instanceof Element) || !p || played.has(el)) return
  played.add(el)
  const id = p.id
  el.animate([{ opacity: 0.55 }, { opacity: 0.55, offset: 0.55 }, { opacity: 0 }], { duration: p.fade * 1000, fill: 'forwards' }).onfinish = () => {
    if (prints.value?.id === id) prints.value = null
  }
}
const footprintPath = (() => {
  const pts = Array.from({ length: 73 }, (_, i) => `${i * 20} ${(ground(1, i * 20) + 1.5).toFixed(1)}`)
  return `M${pts.join(' L')}`
})()
const camelColor = computed(() => mixHex(mixHex('#7d5a3a', props.colors[2], 0.35), props.colors[2], dark.value))
const farLeg = computed(() => mixHex(camelColor.value, '#000000', 0.25))
const robe = computed(() => mixHex('#3c4f7a', props.colors[2], 0.3 + dark.value * 0.6))
const turban = computed(() => mixHex('#efe6d2', props.colors[2], 0.15 + dark.value * 0.7))
const fabric = (c: string) => mixHex(c, props.colors[2], 0.25 + dark.value * 0.65)
const lantern = computed(() => props.night > 0.45)

// ——— Redemoinho de poeira atravessando à tarde ———
const devil = ref<{ id: number; frames: Frame[]; duration: number } | null>(null)
let devilCount = 0
function startDevil(duration: number) {
  const toRight = Math.random() < 0.5
  const start = between(150, 800)
  const [from, to] = toRight ? [start, start + 520] : [start + 520, start]
  const frames = groundFrames(1, from, to, 12, 2).map((f, i, all) => ({
    ...f,
    angle: 0,
    opacity: i === 0 || i === all.length - 1 ? 0 : 1,
  }))
  devil.value = { id: ++devilCount, frames, duration }
}
useRecurring(
  () => props.part === 'mid' && canMove() && day.value && props.hour >= 11 && props.hour <= 18,
  (first) => (props.often ? 4 : props.desert.devils ? (first ? between(30, 90) : between(90, 240)) : first ? between(120, 400) : between(400, 900)),
  () => {
    if (!devil.value) startDevil(30)
  },
)
const devilColor = computed(() => mixHex('#e2c290', props.colors[1], 0.35))
const DEVIL_RINGS = Array.from({ length: 7 }, (_, i) => ({ y: -8 - i * 8.5, rx: 4 + i * 3.1, delay: (i * 0.23).toFixed(2) }))

// ——— Feneco (raposa do deserto) ao entardecer: corre, para de orelha em pé e some ———
const fennec = ref<{ id: number; frames: Frame[]; flip: boolean } | null>(null)
const fennecStopped = ref(false)
let fennecCount = 0
let fennecTimers: number[] = []
function startFennec() {
  const toRight = Math.random() < 0.5
  const start = between(60, 640)
  const [from, to] = toRight ? [start, start + 720] : [start + 720, start]
  const path = groundFrames(2, from, to, 20)
  const mid = path[10]!
  const frames: Frame[] = [
    ...path.slice(0, 11).map((f, i) => ({ ...f, offset: (i / 10) * 0.35, opacity: i === 0 ? 0 : 1 })),
    { ...mid, offset: 0.65 },
    ...path.slice(11).map((f, i, all) => ({ ...f, offset: 0.65 + ((i + 1) / 10) * 0.35, opacity: i === all.length - 1 ? 0 : 1 })),
  ]
  fennec.value = { id: ++fennecCount, frames, flip: !toRight }
  fennecTimers.forEach(clearTimeout)
  fennecStopped.value = false
  fennecTimers = [window.setTimeout(() => (fennecStopped.value = true), fennecSeconds() * 350), window.setTimeout(() => (fennecStopped.value = false), fennecSeconds() * 650)]
}
const FENNEC_SECONDS = 16
const fennecSeconds = () => (props.often ? 9 : FENNEC_SECONDS)
useRecurring(
  () => props.part === 'front' && canMove() && (props.moments.dusk || (props.night > 0.3 && props.night < 0.95)),
  (first) => pace(first, [10, 40], [90, 240]),
  () => {
    if (!fennec.value) startFennec()
  },
)
const foxColor = computed(() => mixHex('#d9a86a', props.colors[2], 0.3 + dark.value * 0.6))

// ——— Lagarto que sobe na pedra de dia, faz flexões e foge ———
const lizard = ref<{ id: number; frames: Frame[]; flip: boolean } | null>(null)
let lizardCount = 0
function startLizard() {
  const toRight = Math.random() < 0.5
  const dir = toRight ? 1 : -1
  const g = (x: number) => ground(2, x) + 4
  const frames: Frame[] = [
    { x: rock.x - dir * 70, y: g(rock.x - dir * 70), opacity: 0, offset: 0 },
    { x: rock.x - dir * 50, y: g(rock.x - dir * 50), offset: 0.08 },
    { x: rock.x - dir * 9, y: rock.y - 4, angle: -22, offset: 0.2 },
    { x: rock.x, y: rock.y - 9, offset: 0.24 },
    { x: rock.x, y: rock.y - 9, offset: 0.78 },
    { x: rock.x + dir * 10, y: rock.y - 4, angle: 22, offset: 0.81 },
    { x: rock.x + dir * 90, y: g(rock.x + dir * 90), offset: 0.94 },
    { x: rock.x + dir * 110, y: g(rock.x + dir * 110), opacity: 0, offset: 1 },
  ]
  lizard.value = { id: ++lizardCount, frames, flip: !toRight }
}
useRecurring(
  () => props.part === 'front' && canMove() && day.value && props.hour >= 8 && props.hour <= 17,
  (first) => pace(first, [20, 80], [120, 360]),
  () => {
    if (!lizard.value) startLizard()
  },
)
const lizardColor = computed(() => mixHex('#b59a52', props.colors[2], 0.2 + dark.value * 0.7))

// ——— Escaravelho andando na duna da frente, deixando um rastro ———
const beetle = ref<{ id: number; frames: Frame[]; flip: boolean; dots: { x: number; y: number; delay: number }[] } | null>(null)
let beetleCount = 0
const BEETLE_SECONDS = 40
function startBeetle() {
  const toRight = Math.random() < 0.5
  const start = between(420, 1300)
  const [from, to] = toRight ? [start, start + 100] : [start + 100, start]
  const y = (x: number) => ground(2, x) + 14 + Math.sin(x / 9) * 1.2
  const frames = Array.from({ length: 21 }, (_, i) => {
    const x = from + ((to - from) * i) / 20
    return { x, y: y(x), opacity: i === 0 || i === 20 ? 0 : 1 }
  })
  const dots = Array.from({ length: 30 }, (_, i) => {
    const x = from + ((to - from) * (i + 1)) / 31
    return { x, y: y(x) + 1.2, delay: ((i + 1) / 31) * BEETLE_SECONDS }
  })
  beetle.value = { id: ++beetleCount, frames, flip: !toRight, dots }
}
useRecurring(
  () => props.part === 'front' && canMove() && day.value,
  (first) => pace(first, [15, 60], [100, 260]),
  () => {
    if (!beetle.value) startBeetle()
  },
)

// ——— Eventos do menu de debug ———
watch(
  () => props.rareEvent?.seq,
  () => {
    const kind = props.rareEvent?.kind
    if (kind === 'caravan' && props.part === 'mid') startCaravan(45)
    else if (kind === 'dustdevil' && props.part === 'mid') startDevil(20)
    else if (kind === 'fennec' && props.part === 'front') startFennec()
    else if (kind === 'lizard' && props.part === 'front') startLizard()
    else if (kind === 'scarab' && props.part === 'front') startBeetle()
  },
)
onBeforeUnmount(() => fennecTimers.forEach(clearTimeout))
</script>

<template>
  <g class="dunes-life" :class="[part, { paused }]">
    <defs>
      <linearGradient v-if="shade" :id="`dshade-${uid}`" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="1440" y2="0">
        <stop v-for="(s, i) in shade" :key="i" :offset="s.offset" stop-color="#2a170a" :stop-opacity="s.opacity" />
      </linearGradient>
      <radialGradient :id="`dglow-${uid}`">
        <stop offset="0" stop-color="#ffb347" stop-opacity="0.75" />
        <stop offset="1" stop-color="#ff7a1a" stop-opacity="0" />
      </radialGradient>
      <linearGradient :id="`dmirage-${uid}`" x1="0" y1="0" x2="1" y2="0">
        <stop offset="0" :stop-color="mirageColor" stop-opacity="0" />
        <stop offset="0.3" :stop-color="mirageColor" stop-opacity="0.9" />
        <stop offset="0.7" :stop-color="mirageColor" stop-opacity="0.9" />
        <stop offset="1" :stop-color="mirageColor" stop-opacity="0" />
      </linearGradient>
      <radialGradient :id="`dmist-${uid}`">
        <stop offset="0" :stop-color="mistColor" stop-opacity="0.9" />
        <stop offset="0.6" :stop-color="mistColor" stop-opacity="0.45" />
        <stop offset="1" :stop-color="mistColor" stop-opacity="0" />
      </radialGradient>
      <linearGradient :id="`dfunnel-${uid}`" x1="0" y1="1" x2="0" y2="0">
        <stop offset="0" :stop-color="devilColor" stop-opacity="0.75" />
        <stop offset="0.5" :stop-color="devilColor" stop-opacity="0.35" />
        <stop offset="1" :stop-color="devilColor" stop-opacity="0" />
      </linearGradient>
      <filter :id="`dblur-${uid}`" x="-50%" y="-50%" width="200%" height="200%">
        <feGaussianBlur stdDeviation="2" />
      </filter>
      <clipPath v-if="prints" :id="`dprints-${uid}`">
        <rect :key="prints.id" :ref="playPrints" class="print-reveal" :class="{ left: !prints.toRight }" x="0" y="0" width="1440" height="340" />
      </clipPath>
    </defs>

    <!-- Sombra nas faces e ondulações na areia (sobre a camada desta altura) -->
    <path v-if="shade && layers" class="dune-shade" :d="layers[layer]" :fill="`url(#dshade-${uid})`" />
    <g class="ripples" fill="none" :opacity="rippleOpacity" stroke-linecap="round">
      <path v-for="(d, i) in ripples" :key="`rd${i}`" :d="d" :stroke="rippleDark" stroke-width="1.1" transform="translate(0 1)" />
      <path v-for="(d, i) in ripples" :key="`rl${i}`" :d="d" :stroke="rippleLight" stroke-width="0.9" />
    </g>

    <!-- Miragem (fundo) -->
    <g v-if="part === 'back' && desert.mirage > 0" class="mirage" :opacity="desert.mirage * 0.75">
      <g v-for="(m, i) in MIRAGES" :key="i" :transform="`translate(${m.x} ${m.y})`">
        <g class="shimmer" :style="{ animationDelay: `-${i * 1.3}s` }">
          <ellipse :rx="m.rx" ry="6" :fill="`url(#dmirage-${uid})`" />
          <rect v-for="k in 3" :key="k" class="mirage-line" :x="-m.rx * 0.6" :y="-3 + k * 2" :width="m.rx * 1.2" height="0.8" fill="#ffffff" :style="{ animationDelay: `-${k * 0.7}s` }" />
        </g>
      </g>
    </g>

    <!-- Névoa baixa nas baixadas -->
    <g v-if="desert.mist > 0" class="dune-mist" :opacity="desert.mist * 0.6">
      <ellipse v-for="(m, i) in MIST" :key="i" :cx="m.x" :cy="m.y" :rx="m.rx" ry="22" :fill="`url(#dmist-${uid})`" :style="{ animationDelay: `-${i * 9}s` }" />
    </g>

    <!-- Oásis: lago, capim e palmeiras -->
    <g v-if="part === 'mid'" class="oasis">
      <ellipse :cx="pond.x" :cy="pond.y" :rx="desert.wetSand > 0 ? 70 : 54" :ry="desert.wetSand > 0 ? 4 : 3.2" :fill="pondColor" class="pond" />
      <ellipse class="pond-glint" :cx="pond.x - 10" :cy="pond.y - 0.6" rx="22" ry="0.6" fill="#ffffff" :opacity="0.5 * (1 - dark)" />
      <g v-for="(t, i) in tufts" :key="`t${i}`" :transform="`translate(${t.x} ${t.y}) scale(${sx} 1)`" :fill="palmGreen">
        <path d="M-3 0 L-2 -5 L-1 0 L0 -6.5 L1 0 L2 -4.5 L3 0 Z" />
      </g>
      <g v-for="(p, i) in palms" :key="`p${i}`" :transform="`translate(${p.x} ${p.y}) scale(${sx * p.size} ${p.size})`">
        <g class="lean" :style="leanStyle"><g class="palm" :style="{ '--sway': `${palmSway}deg`, animationDelay: `-${p.delay}s`, animationDuration: `${(4.5 - wind * 2).toFixed(1)}s` }">
          <path :d="`M-1.6 0 Q${p.lean * 0.4 - 1.4} -20 ${p.lean - 0.9} -40 L${p.lean + 0.9} -40 Q${p.lean * 0.4 + 1.4} -20 1.6 0 Z`" :fill="trunkColor" />
          <path v-for="k in 6" :key="k" :d="`M-1.4 ${-k * 6.2} L1.4 ${-k * 6.2 - 0.8}`" :transform="`translate(${(p.lean * k * 6.2) / 40 * 0.7} 0)`" :stroke="mixHex(trunkColor, '#000000', 0.25)" stroke-width="0.6" />
          <g :transform="`translate(${p.lean} -40)`">
            <g class="crown" :style="{ animationDelay: `-${p.delay}s` }">
              <path
                v-for="(a, k) in FRONDS"
                :key="k"
                :transform="`rotate(${a})`"
                d="M0 0 Q9 -4.5 19 2.5 Q16 1.6 14 3.6 Q12 1.8 10 3.6 Q8 1.6 6 3 Q3 1.2 0 1.6 Z"
                :fill="palmGreen"
              />
              <circle cx="-1" cy="1.6" r="1.3" :fill="trunkColor" />
              <circle cx="1.2" cy="1.8" r="1.2" :fill="trunkColor" />
            </g>
          </g>
        </g></g>
      </g>
    </g>

    <!-- Acampamento: tenda, lampião e fogueira -->
    <g v-if="part === 'mid'" class="camp">
      <g :transform="`translate(${tent.x} ${tent.y}) scale(${sx} 1)`">
        <path d="M-24 0 L-21 -9 L-12 -13 L0 -11 L12 -14 L21 -9 L24 0 Z" :fill="tentColor" />
        <path d="M-21 -9 L-12 -13 L0 -11 L12 -14 L21 -9" fill="none" :stroke="tentStripe" stroke-width="1.2" />
        <path d="M-18 -4 L18 -4" :stroke="tentStripe" stroke-width="0.8" />
        <path d="M-6 0 L-4 -9 L4 -9 L6 0 Z" :fill="fireLevel > 0 && night > 0.4 ? '#7a3c18' : mixHex(tentColor, '#000000', 0.45)" />
        <path d="M-24 0 L-27 -6 M24 0 L27 -6" :stroke="tentColor" stroke-width="0.8" />
        <MusicNotes v-if="music" :night="night" :x="0" :y="-12" :scale="1.6" :seed="7" />
        <!-- Natal: fio de luzinhas pelas cumeeiras da tenda -->
        <template v-if="festive?.christmas">
          <XmasLights :night="night" :x1="-21" :y1="-9" :x2="-12" :y2="-13" :sag="0.4" :count="4" :r="0.6" />
          <XmasLights :night="night" :x1="-12" :y1="-13" :x2="0" :y2="-11" :sag="0.6" :count="5" :r="0.6" :seed="2" />
          <XmasLights :night="night" :x1="0" :y1="-11" :x2="12" :y2="-14" :sag="0.6" :count="5" :r="0.6" :seed="4" />
          <XmasLights :night="night" :x1="12" :y1="-14" :x2="21" :y2="-9" :sag="0.4" :count="4" :r="0.6" :seed="1" />
        </template>
        <template v-if="festive?.halloween">
          <Pumpkin :x="-18" :y="0" :s="0.8" :night="night" />
          <Pumpkin :x="18" :y="0" :s="0.7" :night="night" />
        </template>
        <template v-if="festive?.easter">
          <EasterEggs :x="-18" :y="0" :s="0.8" :night="night" :seed="0" />
          <EasterEggs :x="18" :y="0" :s="0.7" :night="night" :seed="1" />
        </template>
        <template v-if="festive?.junina">
          <Bunting :night="night" :x1="-21" :y1="-9" :x2="-12" :y2="-13" :sag="0.4" :count="3" :r="0.6" />
          <Bunting :night="night" :x1="-12" :y1="-13" :x2="0" :y2="-11" :sag="0.6" :count="4" :r="0.6" :seed="2" />
          <Bunting :night="night" :x1="0" :y1="-11" :x2="12" :y2="-14" :sag="0.6" :count="4" :r="0.6" :seed="4" />
          <Bunting :night="night" :x1="12" :y1="-14" :x2="21" :y2="-9" :sag="0.4" :count="3" :r="0.6" :seed="1" />
        </template>
        <template v-if="festive?.carnaval">
          <Serpentine :night="night" :x1="-21" :y1="-9" :x2="-12" :y2="-13" :sag="0.4" :count="3" :r="0.6" />
          <Serpentine :night="night" :x1="-12" :y1="-13" :x2="0" :y2="-11" :sag="0.6" :count="4" :r="0.6" :seed="2" />
          <Serpentine :night="night" :x1="0" :y1="-11" :x2="12" :y2="-14" :sag="0.6" :count="4" :r="0.6" :seed="4" />
          <Serpentine :night="night" :x1="12" :y1="-14" :x2="21" :y2="-9" :sag="0.4" :count="3" :r="0.6" :seed="1" />
        </template>
        <g v-if="waiting || night > 0.5" class="lantern" :class="{ 'lantern-wait': waiting }" transform="translate(9 -10)">
          <circle r="7" :fill="`url(#dglow-${uid})`" :opacity="waiting ? 0.9 : 0.5" />
          <rect x="-1.2" y="-1.6" width="2.4" height="3.2" rx="0.5" :fill="waiting ? '#ffb02e' : '#ffd27a'" />
        </g>
      </g>
      <g v-if="fireLevel > 0" :transform="`translate(${fire.x} ${fire.y}) scale(${sx} 1)`">
        <circle cy="-3" :r="10 + fireLevel * 12" :fill="`url(#dglow-${uid})`" :opacity="night > 0.4 ? fireLevel : fireLevel * 0.35" class="fire-glow" />
        <path d="M-4 0 L4 -1.6 M-4 -1.6 L4 0" stroke="#4a2a14" stroke-width="1.3" stroke-linecap="round" />
        <g class="flames" :style="{ transform: `scale(${0.6 + fireLevel * 0.5})` }">
          <path class="flame" d="M-2.6 -1 Q-3 -5 0 -9 Q3 -5 2.6 -1 Z" fill="#ff8a1f" />
          <path class="flame f2" d="M-1.4 -1 Q-1.6 -4 0 -6.5 Q1.6 -4 1.4 -1 Z" fill="#ffd24a" />
        </g>
        <circle v-for="k in 3" :key="k" class="smoke" :cy="-10" :r="1.2 + k * 0.5" fill="#bdb3a6" :style="{ animationDelay: `-${k * 1.6}s` }" />
        <!-- Alguém em volta do fogo quando os agentes estão trabalhando -->
        <g v-if="working && night > 0.3" transform="translate(-11 0)" :fill="robe">
          <path d="M-3 0 Q-3.4 -6 -1 -8 L2 -8 Q3.4 -5 4 0 Z" />
          <circle cx="0.6" cy="-9.8" r="1.8" :fill="mixHex('#8a5a3a', '#2a1a10', dark * 0.5)" />
          <ellipse cx="0.4" cy="-11" rx="2.3" ry="1.3" :fill="turban" />
          <path d="M3.4 -0.4 Q4.4 -4.2 2 -6" fill="none" stroke="#ffb347" stroke-width="0.7" stroke-opacity="0.6" />
        </g>
      </g>
    </g>

    <!-- Caravana parada e abaixada na tempestade de areia -->
    <g v-if="part === 'mid' && desert.sandstorm" class="resting" :transform="`translate(330 ${ground(1, 330) + 1}) scale(${sx} 1)`" :fill="camelColor">
      <g v-for="(dx, i) in [0, 30, 60]" :key="i" :transform="`translate(${dx} 0)`">
        <path d="M-12 0 C-13 -4 -9 -6 -6 -6 C-4 -12 3 -12 5 -6 C8 -6 10 -4 11 0 Z" />
        <path d="M9 -3 C12 -4 13 -7 14 -9 L18 -8.6 C18 -7.6 17 -7.4 16 -7.4 C15 -4 13 -1 10 0 Z" />
      </g>
      <g transform="translate(-20 0)" :fill="robe">
        <path d="M-3.5 0 Q-3.5 -5 0 -6 Q3.5 -5 3.5 0 Z" />
        <ellipse cx="0" cy="-6.8" rx="2.6" ry="1.6" :fill="turban" />
      </g>
    </g>

    <!-- Pegadas da caravana, apagadas pelo vento -->
    <g v-if="part === 'mid' && prints" :key="`pr${prints.id}`" :ref="fadePrints" :clip-path="`url(#dprints-${uid})`">
      <path :d="footprintPath" fill="none" :stroke="mixHex(colors[1], '#1e120a', 0.35)" stroke-width="1.3" stroke-dasharray="1.6 4.2" stroke-linecap="round" />
    </g>

    <!-- Caravana -->
    <g v-if="part === 'mid' && caravan" :key="`cv${caravan.id}`" class="caravan">
      <g
        v-for="(m, i) in MEMBERS"
        :key="i"
        :ref="(el) => animate(el, caravan!.frames, caravan!.duration, !caravan!.toRight, { delay: memberDelay(m), done: i === MEMBERS.length - 1 ? () => caravanDone(caravan!.id) : undefined })"
      >
        <!-- Condutor -->
        <g v-if="m.kind === 'driver'" class="walker">
          <line class="leg" x1="-0.8" y1="-4.5" x2="-0.8" y2="0" :stroke="robe" stroke-width="1.3" stroke-linecap="round" />
          <line class="leg alt" x1="0.8" y1="-4.5" x2="0.8" y2="0" :stroke="robe" stroke-width="1.3" stroke-linecap="round" />
          <g class="bob">
            <path d="M-3.2 -3.6 L-2.4 -12 Q0 -13.6 2.4 -12 L3.2 -3.6 Z" :fill="robe" />
            <path d="M-1 -11 L-4.5 -8" :stroke="robe" stroke-width="1.2" stroke-linecap="round" />
            <circle cx="0.6" cy="-14.6" r="1.9" :fill="mixHex('#9a6a44', '#2a1a10', dark * 0.6)" />
            <path d="M-2.2 -15.4 Q0.4 -18 3 -15.6 Q0.6 -14.6 -2.2 -15.4 Z" :fill="turban" />
            <path d="M-2 -15 Q-3.6 -13 -3.2 -10.6" fill="none" :stroke="turban" stroke-width="1" />
            <template v-if="lantern">
              <path d="M1.4 -11 L4.6 -9.2" :stroke="robe" stroke-width="1.2" stroke-linecap="round" />
              <g transform="translate(5 -9)">
                <g class="swing">
                  <line x1="0" y1="0" x2="0" y2="2" stroke="#3a2a1a" stroke-width="0.4" />
                  <circle cy="3.4" r="8" :fill="`url(#dglow-${uid})`" opacity="0.8" />
                  <rect x="-1" y="2" width="2" height="2.8" rx="0.4" fill="#ffd27a" />
                </g>
              </g>
            </template>
          </g>
        </g>
        <!-- Camelo ou filhote -->
        <g v-else :transform="m.kind === 'calf' ? 'scale(0.62)' : undefined" class="walker">
          <path
            v-if="m.kind === 'camel'"
            :d="i === 1 ? `M21 -23.4 Q${(m.ahead + 16.5) / 2} -10 ${m.ahead - 4.5} -8` : `M21 -23.4 Q${(m.ahead + 9) / 2} -12 ${m.ahead - 12} -14`"
            fill="none"
            stroke="#3a2a1a"
            stroke-width="0.5"
            stroke-opacity="0.8"
          />
          <line class="leg alt" x1="-9" y1="-11" x2="-9" y2="0" :stroke="farLeg" stroke-width="2" stroke-linecap="round" />
          <line class="leg alt" x1="5.5" y1="-11" x2="5.5" y2="0" :stroke="farLeg" stroke-width="2" stroke-linecap="round" />
          <line class="leg" x1="-7" y1="-11" x2="-7" y2="0" :stroke="camelColor" stroke-width="2.1" stroke-linecap="round" />
          <line class="leg" x1="7.5" y1="-11" x2="7.5" y2="0" :stroke="camelColor" stroke-width="2.1" stroke-linecap="round" />
          <g class="bob" :fill="camelColor">
            <path d="M-11 -13 C-12 -17 -8 -18 -6 -18 C-4 -25 3 -25 5 -18 C7 -17 9 -16 10 -14 L11 -12 C7 -10 -7 -10 -11 -11 Z" />
            <g class="head">
              <path d="M8 -15 C12 -15 13 -18 14 -22 C14.5 -24 16 -25.5 18 -25 L21 -24.2 C21.8 -23.6 21.2 -22.6 20 -22.6 L17 -22.4 C16 -19 14 -13 10 -11.5 Z" />
              <path d="M16 -25.4 L16.5 -27 L17.4 -25.4 Z" />
            </g>
            <path d="M-11 -15 Q-13.5 -13 -12.8 -9" fill="none" :stroke="camelColor" stroke-width="1" />
            <template v-if="m.kind === 'camel'">
              <rect x="-7" y="-19.6" width="11" height="3" rx="1" :fill="fabric(m.bags)" />
              <rect x="-6" y="-17" width="3.2" height="5" rx="0.8" :fill="fabric('#8a6a46')" />
              <rect x="1" y="-17" width="3.2" height="5" rx="0.8" :fill="fabric('#8a6a46')" />
              <rect v-if="m.carpet" x="-5" y="-23.6" width="8" height="2.6" rx="1.3" :fill="fabric('#c25a3c')" />
            </template>
          </g>
        </g>
      </g>
    </g>

    <!-- Redemoinho de poeira -->
    <g
      v-if="part === 'mid' && devil"
      :key="`dv${devil.id}`"
      :ref="(el) => animate(el, devil!.frames, devil!.duration, false, { done: () => (devil = null) })"
      class="devil"
      :fill="devilColor"
    >
      <g :filter="`url(#dblur-${uid})`">
        <ellipse cy="-3" rx="22" ry="5" opacity="0.45" />
        <path class="funnel" d="M-3 0 Q-5 -30 -26 -66 Q0 -72 26 -66 Q5 -30 3 0 Z" :fill="`url(#dfunnel-${uid})`" />
      </g>
      <ellipse
        v-for="(r, i) in DEVIL_RINGS"
        :key="i"
        class="ring"
        :cy="r.y"
        :rx="r.rx"
        ry="2.2"
        fill="none"
        :stroke="devilColor"
        stroke-width="1"
        :opacity="0.55 - i * 0.05"
        :style="{ animationDelay: `-${r.delay}s` }"
      />
      <circle v-for="k in 6" :key="`g${k}`" class="debris" r="0.9" :cy="-8 - k * 8" :style="{ animationDelay: `-${k * 0.31}s` }" />
    </g>

    <!-- Flores do deserto depois da chuva -->
    <g v-if="desert.bloom && flowers.length" class="bloom" :opacity="1 - night * 0.6">
      <g v-for="(f, i) in flowers" :key="`fl${i}`" :transform="`translate(${f.x} ${f.y}) scale(${sx} 1)`">
        <path d="M0 0 L0 -3" :stroke="mixHex('#5f8a3e', colors[2], dark)" stroke-width="0.6" />
        <circle class="petal" cy="-3.4" :r="f.size" :fill="f.color" :style="{ animationDelay: `${f.delay}s` }" />
      </g>
    </g>

    <!-- Rocha com o lagarto -->
    <g v-if="part === 'front'">
      <g :transform="`translate(${rock.x} ${rock.y}) scale(${sx} 1)`">
        <path d="M-14 2 Q-13 -7 -4 -9 Q6 -10 12 -4 Q15 0 14 2 Z" :fill="rockColor" />
        <path d="M-4 -9 Q6 -10 12 -4" fill="none" :stroke="mixHex(rockColor, '#ffffff', 0.2 * (1 - dark))" stroke-width="0.8" />
        <path d="M18 2 Q19 -2 23 -2 Q27 -1 27 2 Z" :fill="rockColor" />
      </g>
      <g
        v-if="lizard"
        :key="`lz${lizard.id}`"
        :ref="(el) => animate(el, lizard!.frames, often ? 14 : 30, lizard!.flip, { done: () => (lizard = null), scale: 1.7 })"
        :fill="lizardColor"
      >
        <g class="pushups">
          <path d="M-9 -0.6 Q-4 -2.6 2 -2 Q5 -2.6 7 -1.6 Q5 -0.6 2 -0.6 Q-4 0 -9 -0.6 Z" />
          <path d="M-2 -1 L-3.4 0.6 M3 -1 L4.4 0.6" :stroke="lizardColor" stroke-width="0.7" />
        </g>
      </g>
    </g>

    <!-- Feneco -->
    <g
      v-if="part === 'front' && fennec"
      :key="`fx${fennec.id}`"
      :ref="(el) => animate(el, fennec!.frames, fennecSeconds(), fennec!.flip, { done: () => (fennec = null) })"
    >
      <g class="fox" :class="{ stopped: fennecStopped }" :fill="foxColor">
        <path class="fox-tail" d="M-6 -4.6 Q-11 -6 -12.5 -3 Q-11 -1.4 -6 -3.4 Z" />
        <path d="M-6.5 -3.6 Q-6.5 -7 -1 -7 L3.5 -6.6 Q5 -5 4.5 -3 L-5 -2.6 Z" />
        <path d="M-5 -3 L-5.5 0 M-3.6 -3 L-3.4 0 M2.4 -3.4 L2 0 M3.6 -3.4 L4 0" :stroke="foxColor" stroke-width="0.9" stroke-linecap="round" />
        <g class="fox-head">
          <path d="M3 -6.6 Q5 -9 7 -8.2 L9.6 -6.6 Q8 -5.4 5 -5 Z" />
          <path class="ear" d="M4 -8 L3 -13.6 L6 -8.6 Z" />
          <path class="ear" d="M5.6 -8.4 L6.6 -13.8 L7.4 -8 Z" />
          <circle v-if="night > 0.3" cx="7" cy="-7.2" r="0.55" fill="#ffd36a" />
        </g>
      </g>
    </g>

    <!-- Escaravelho e o rastro -->
    <template v-if="part === 'front' && beetle">
      <g :key="`bt${beetle.id}`" class="beetle-trail" :fill="mixHex(colors[2], '#000000', 0.35)">
        <circle v-for="(d, i) in beetle.dots" :key="i" :cx="d.x" :cy="d.y" r="0.5" :style="{ animationDelay: `${d.delay}s` }" />
      </g>
      <g :key="`b${beetle.id}`" :ref="(el) => animate(el, beetle!.frames, often ? 16 : BEETLE_SECONDS, beetle!.flip, { done: () => (beetle = null) })">
        <g class="beetle" fill="#1c140c">
          <ellipse cx="0" cy="-1.6" rx="2.6" ry="1.7" />
          <circle cx="2.6" cy="-1.4" r="0.9" />
          <path d="M-1.6 -0.4 L-2.4 0.4 M0 -0.2 L0 0.6 M1.4 -0.4 L2.2 0.4" stroke="#1c140c" stroke-width="0.4" />
        </g>
      </g>
    </template>

    <!-- Areia voando das cristas -->
    <g class="plumes" :opacity="plumeOpacity" :fill="sandLight">
      <g v-for="(p, i) in plumes" :key="`pl${i}`" :transform="`translate(${p.x} ${p.y})`">
        <ellipse
          v-for="(w, k) in p.wisps"
          :key="k"
          class="wisp"
          :cy="w.dy"
          :rx="w.rx"
          ry="1"
          :style="{ '--reach': `${plumeReach}px`, animationDuration: `${plumeSeconds}s`, animationDelay: `-${w.delay}s` }"
        />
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
.leg {
  transform-box: fill-box;
  transform-origin: 50% 0%;
  animation: stride 1.1s ease-in-out infinite;
}
.leg.alt {
  animation-delay: -0.55s;
}
@keyframes stride {
  0%,
  100% {
    transform: rotate(16deg);
  }
  50% {
    transform: rotate(-16deg);
  }
}
.bob {
  animation: bob 0.55s ease-in-out infinite;
}
@keyframes bob {
  50% {
    transform: translateY(-0.6px);
  }
}
.head {
  transform-box: fill-box;
  transform-origin: 0% 100%;
  animation: nod 1.1s ease-in-out infinite;
}
@keyframes nod {
  50% {
    transform: rotate(-4deg);
  }
}
.swing {
  animation: swing 1.1s ease-in-out infinite;
}
@keyframes swing {
  0%,
  100% {
    transform: rotate(12deg);
  }
  50% {
    transform: rotate(-12deg);
  }
}
.print-reveal {
  transform-box: fill-box;
  transform-origin: 0% 50%;
}
.print-reveal.left {
  transform-origin: 100% 50%;
}
.shimmer {
  animation: shimmer 2.6s ease-in-out infinite;
}
@keyframes shimmer {
  0%,
  100% {
    transform: scaleY(0.75);
    opacity: 0.75;
  }
  50% {
    transform: scaleY(1.25);
    opacity: 1;
  }
}
.mirage-line {
  animation: glide 1.8s ease-in-out infinite alternate;
  opacity: 0.45;
}
@keyframes glide {
  to {
    transform: translateX(14px);
    opacity: 0.1;
  }
}
.dune-mist ellipse {
  animation: mist-drift 36s ease-in-out infinite alternate;
}
@keyframes mist-drift {
  to {
    transform: translateX(70px);
  }
}
.palm {
  transform-box: fill-box;
  transform-origin: 50% 100%;
  animation: palm 4s ease-in-out infinite;
}
@keyframes palm {
  0%,
  100% {
    transform: rotate(calc(var(--sway) * -0.3));
  }
  50% {
    transform: rotate(calc(var(--sway) * 0.3));
  }
}
.crown {
  animation: crown 3s ease-in-out infinite;
}
@keyframes crown {
  50% {
    transform: rotate(6deg);
  }
}
.pond {
  transition: rx 6s ease, ry 6s ease;
}
.lantern-wait {
  animation: lantern-wait 1.4s ease-in-out infinite;
}
@keyframes lantern-wait {
  50% {
    opacity: 0.35;
  }
}
.fire-glow {
  animation: glow 1.6s ease-in-out infinite;
}
@keyframes glow {
  50% {
    transform: scale(0.88);
  }
}
.fire-glow {
  transform-box: fill-box;
  transform-origin: 50% 50%;
}
.flames,
.flame {
  transform-box: fill-box;
  transform-origin: 50% 100%;
}
.flame {
  animation: flame 0.5s ease-in-out infinite alternate;
}
.flame.f2 {
  animation-duration: 0.37s;
}
@keyframes flame {
  to {
    transform: scale(0.85, 1.2) skewX(6deg);
  }
}
.smoke {
  opacity: 0;
  animation: smoke 4.8s ease-out infinite;
}
@keyframes smoke {
  0% {
    transform: translate(0, 0);
    opacity: 0;
  }
  20% {
    opacity: 0.22;
  }
  100% {
    transform: translate(10px, -30px) scale(2.4);
    opacity: 0;
  }
}
.ring {
  animation: ring 0.9s ease-in-out infinite alternate;
}
.funnel {
  transform-box: fill-box;
  transform-origin: 50% 100%;
  animation: funnel 1.4s ease-in-out infinite alternate;
}
@keyframes funnel {
  from {
    transform: skewX(-6deg);
  }
  to {
    transform: skewX(6deg);
  }
}
@keyframes ring {
  from {
    transform: translateX(-3px);
  }
  to {
    transform: translateX(3px);
  }
}
.debris {
  animation: debris 1.2s linear infinite;
}
@keyframes debris {
  0% {
    transform: translate(-10px, 4px);
  }
  50% {
    transform: translate(10px, -4px);
  }
  100% {
    transform: translate(-10px, 4px);
  }
}
.petal {
  transform-box: fill-box;
  transform-origin: 50% 50%;
  animation: bloom 3s ease-out both;
}
@keyframes bloom {
  from {
    transform: scale(0);
  }
}
.pushups {
  animation: pushups 2.4s ease-in-out infinite;
}
@keyframes pushups {
  0%,
  60%,
  100% {
    transform: translateY(0);
  }
  70%,
  90% {
    transform: translateY(-1px);
  }
}
.fox {
  animation: bob 0.3s ease-in-out infinite;
}
.fox.stopped {
  animation: none;
}
.fox .ear {
  transform-box: fill-box;
  transform-origin: 50% 100%;
}
.fox.stopped .ear {
  animation: ears 1.6s ease-in-out infinite;
}
@keyframes ears {
  0%,
  100% {
    transform: scaleY(1.15);
  }
  50% {
    transform: scaleY(1.15) rotate(-8deg);
  }
}
.fox-tail {
  transform-box: fill-box;
  transform-origin: 100% 50%;
  animation: tail 0.6s ease-in-out infinite alternate;
}
@keyframes tail {
  to {
    transform: rotate(-12deg);
  }
}
.beetle-trail circle {
  opacity: 0;
  animation: trail 70s linear both;
}
@keyframes trail {
  0% {
    opacity: 0;
  }
  0.2% {
    opacity: 0.7;
  }
  100% {
    opacity: 0;
  }
}
.wisp {
  opacity: 0;
  animation: wisp linear infinite;
}
@keyframes wisp {
  0% {
    transform: translate(0, 0);
    opacity: 0;
  }
  15% {
    opacity: 1;
  }
  100% {
    transform: translate(var(--reach), 10px);
    opacity: 0;
  }
}
.paused *,
.paused {
  animation-play-state: paused !important;
}
@media (prefers-reduced-motion: reduce) {
  .dunes-life * {
    animation: none !important;
  }
}
:root.deskweb-reduce-motion .dunes-life * {
  animation: none !important;
}
</style>
