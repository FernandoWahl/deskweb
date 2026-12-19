<script setup lang="ts">
// Vida e cenário do Glaciar (SVG 1440×340):
// `back`:  facetas de luz e sombra nos picos de gelo, neve soprada dos cumes (vento), brilho verde da aurora
//          na neve e a coruja-das-neves cruzando à noite.
// `mid`:   a língua do glaciar descendo pelo vale, com faixas de fluxo e fendas azuis, os seracs na ponta
//          e blocos de gelo que se soltam de vez em quando.
// `front`: o mar com plataformas de gelo flutuando, a faixa de gelo costeiro, a base de pesquisa (janelas pela CPU, farol pelos
//          Agentes, ondas de rádio pela Rede), o urso-polar e a raposa-do-ártico.
import { computed, ref, watch } from 'vue'
import type { RareEventTrigger } from './debug'
import { GLACIER_BASE_X, GLACIER_POINTS, GLACIER_TONGUE, mountainShadePath, silhouettes, smoothLine, waveBand, type Point } from './landscapes'
import { groundY, walkFrames, type CityAgentState, type Moments, type Season } from './life'
import { useRecurring } from './recurring'
import { mixHex } from './scene'
import MusicNotes from './MusicNotes.vue'
import type { Festive } from './holidays'
import XmasLights from './XmasLights.vue'
import Bunting from './Bunting.vue'
import EasterEggs from './EasterEggs.vue'
import Serpentine from './Serpentine.vue'
import Pumpkin from './Pumpkin.vue'
import XmasWreath from './XmasWreath.vue'
import { seeded } from './geometry'

const props = defineProps<{
  part: 'back' | 'mid' | 'front'
  colors: readonly [string, string, string]
  night: number
  moments: Moments
  season: Season
  /** 0 a 1. */
  wind: number
  snowy: boolean
  width: number
  paused: boolean
  often?: boolean
  /** CPU (0..100): mais janelas acesas na base. */
  cpu?: number | null
  /** Rede (0..1): ondas de rádio na antena da base. */
  traffic?: number
  /** Agentes IA: 'working' deixa o farol da base aceso; 'waiting' pisca em âmbar. */
  agentState?: CityAgentState
  /** Aurora no céu agora (0 a 1): a neve dos picos fica esverdeada. */
  aurora?: number
  rareEvent?: RareEventTrigger | null
  /** Música tocando no Mac: notas saem da casa. */
  music?: boolean
  /** Datas comemorativas (enfeites de Natal na temporada, brilho dos fogos no Réveillon). */
  festive?: Festive
}>()

const sx = computed(() => 1440 / Math.max(1, props.width))
const uid = Math.random().toString(36).slice(2, 8)
const between = (min: number, max: number) => min + Math.random() * (max - min)
const lit = computed(() => 1 - props.night * 0.75)
const cpuLoad = computed(() => Math.min(1, Math.max(0, (props.cpu ?? 25) / 100)))
const trafficLevel = computed(() => Math.min(1, Math.max(0, props.traffic ?? 0.25)))
const daylight = computed(() => props.moments.day || props.moments.dawn || props.moments.dusk)

// ——— Picos (fundo) ———
const BACK = GLACIER_POINTS[0]!
const backLayer = silhouettes('glacier')![0]

/** Face iluminada de cada pico (luz da esquerda): do vale à esquerda sobe pela crista até o pico. */
function litFacets(points: readonly Point[], bottom: number): string {
  const r1 = (n: number) => Math.round(n * 10) / 10
  let d = ''
  for (let i = 1; i < points.length - 1; i++) {
    const [px, py] = points[i]!
    if (!(py < points[i - 1]![1] && py < points[i + 1]![1])) continue
    let j = i - 1
    while (j > 0 && points[j - 1]![1] > points[j]![1]) j--
    const [vx, vy] = points[j]!
    if (vy - py < 10) continue
    const ridge = points.slice(j, i + 1).map(([x, y]) => `${x} ${y}`)
    d += `M${ridge.join(' L')} L${r1(px - (px - vx) * 0.3)} ${bottom} L${r1(vx + (px - vx) * 0.15)} ${bottom} Z `
  }
  return d.trim()
}
const shadeD = mountainShadePath(BACK, 160)
const litD = litFacets(BACK, 160)
const shadeOpacity = computed(() => 0.16 + 0.16 * props.night)
const sheenOpacity = computed(() => 0.32 * lit.value)

/** Os três cumes mais altos soltam neve com o vento. */
const PLUMES = [...BACK]
  .map(([x, y], i) => ({ x, y, i }))
  .filter(({ i }) => i > 0 && i < BACK.length - 1 && BACK[i]![1] < BACK[i - 1]![1] && BACK[i]![1] < BACK[i + 1]![1])
  .sort((a, b) => a.y - b.y)
  .slice(0, 3)
const plumeOpacity = computed(() => (0.2 + props.wind * 0.6) * (1 - props.night * 0.55))

// ——— Língua do glaciar (meio) e parede de gelo (frente) ———
const T = GLACIER_TONGUE
/** x da borda (esquerda ou direita) da língua na altura y, por interpolação linear. */
function edgeX(edge: readonly (readonly [number, number])[], y: number): number {
  for (let k = 0; k < edge.length - 1; k++) {
    const [x1, y1] = edge[k]!
    const [x2, y2] = edge[k + 1]!
    if (y >= y1 && y <= y2) return x1 + ((y - y1) / (y2 - y1)) * (x2 - x1)
  }
  return y < edge[0]![1] ? edge[0]![0] : edge[edge.length - 1]![0]
}
/** Bordas em curva suave, da ponta no vale até a frente. */
const tongueD = `${smoothLine(T.left)} ${smoothLine([...T.right].reverse()).replace(/^M/, 'L')} Z`
/** Faixas de fluxo (ogivas): arcos curvados para baixo, de borda a borda. */
const OGIVES = Array.from({ length: 7 }, (_, k) => {
  const y = 96 + k * 14
  const l = edgeX(T.left, y) + 6
  const r = edgeX(T.right, y) - 6
  const sag = 5 + k * 2.2
  return `M${Math.round(l)} ${y} Q${Math.round((l + r) / 2 - 10)} ${Math.round(y + sag)} ${Math.round(r)} ${y}`
})
/** Fendas: nas margens, inclinadas para baixo; perto da ponta, transversais. */
const CREVASSES = (() => {
  const rand = seeded(5150)
  const out: string[] = []
  for (let k = 0; k < 18; k++) {
    const y = 104 + rand() * 84
    const l = edgeX(T.left, y)
    const r = edgeX(T.right, y)
    const margin = rand() < 0.6
    const left = rand() < 0.5
    const x = margin ? (left ? l + 4 + rand() * 18 : r - 4 - rand() * 18) : l + (r - l) * (0.2 + rand() * 0.6)
    const len = 4 + rand() * (margin ? 6 : 10)
    out.push(
      margin
        ? `M${Math.round(x)} ${Math.round(y)} l${left ? Math.round(len) : -Math.round(len)} ${Math.round(len * 0.7)}`
        : `M${Math.round(x)} ${Math.round(y)} l${Math.round(len)} ${Math.round(len * 0.15)}`,
    )
  }
  return out.join(' ')
})()
/** Parede de gelo na ponta (sobre o gelo da frente) e os seracs no alto dela. */
const CLIFF = (() => {
  const rand = seeded(919)
  const from = T.left[T.left.length - 1]![0] + 4
  const to = T.right[T.right.length - 1]![0] - 4
  const top: [number, number][] = []
  const seracs: { x: number; y: number; w: number; h: number; tilt: number }[] = []
  for (let x = from; x <= to; x += 10 + rand() * 14) {
    const base = groundY('glacier', 2, x) ?? 194
    const y = base - 12 - rand() * 9
    top.push([Math.round(x), Math.round(y)])
    if (rand() < 0.55) seracs.push({ x: Math.round(x), y: Math.round(y + 1), w: Math.round(11 + rand() * 8), h: Math.round(4 + rand() * 5), tilt: Math.round((rand() * 2 - 1) * 4) })
  }
  top.push([to, Math.round((groundY('glacier', 2, to) ?? 194) - 6)])
  const baseL = Math.round((groundY('glacier', 2, from) ?? 194) + 2)
  const baseR = Math.round((groundY('glacier', 2, to) ?? 194) + 2)
  const d = `M${from} ${baseL} L${top.map(([x, y]) => `${x} ${y}`).join(' L')} L${to} ${baseR} Z`
  const streaks = top
    .filter((_, k) => k % 2 === 0)
    .map(([x, y]) => `M${x + 3} ${y + 3} L${x + 1} ${Math.round((groundY('glacier', 2, x) ?? 194) - 1)}`)
    .join(' ')
  return { d, seracs, streaks, top: smoothLine(top) }
})()
const MID = GLACIER_POINTS[1]!
const midRim = `M${MID.map(([x, y]) => `${x} ${y}`).join(' L')}`
const midShadeD = mountainShadePath(MID, 200)
const midLitD = litFacets(MID, 200)
/** O gelo pega a cor do céu: mais da paisagem à noite e com a luz quente do amanhecer e do pôr do sol. */
const tint = computed(() => props.night * 0.6 + (props.moments.dawn || props.moments.dusk ? 0.22 : 0))
const ice = computed(() => ({
  top: mixHex('#f4f9ff', props.colors[0], 0.2 + tint.value),
  body: mixHex('#a9d3f0', props.colors[1], 0.25 + tint.value * 0.92),
  deep: mixHex('#4f8fc4', props.colors[1], 0.3 + tint.value * 0.85),
  crack: mixHex('#1d4f7d', props.colors[2], 0.2 + tint.value * 0.85),
}))

// ——— Base de pesquisa (frente) ———
const baseY = Math.round(groundY('glacier', 2, GLACIER_BASE_X) ?? 192)
/** Janelas acesas: à noite sempre ao menos uma; com a CPU alta, todas. */
const litWindows = computed(() => {
  const dark = props.night > 0.45 || props.moments.dusk
  if (!dark) return 0
  return Math.max(1, Math.round(1 + cpuLoad.value * 3))
})
const beaconClass = computed(() => (props.agentState === 'waiting' ? 'waiting' : props.agentState === 'working' ? 'working' : 'idle'))
const radioWaves = computed(() => trafficLevel.value > 0.3)
const radioPeriod = computed(() => 2.8 - trafficLevel.value * 1.8)

/** Ondulação do mar: faixas onduladas com o dobro da largura, que deslizam sem emenda (o vento acelera). */
const SWELLS = [
  { d: waveBand(206, 1.6, 180), speed: 70, opacity: 0.05 },
  { d: waveBand(224, 2.2, 240), speed: 95, opacity: 0.04 },
  { d: waveBand(258, 2.8, 360), speed: 120, opacity: 0.035 },
] as const
const swellRate = computed(() => 1.4 - props.wind * 0.7)

/** Ondulações leves no mar escuro. */
const RIPPLES = (() => {
  const rand = seeded(311)
  const out: string[] = []
  for (let k = 0; k < 30; k++) {
    const x = Math.round(rand() * 1400)
    const y = Math.round((groundY('glacier', 2, x) ?? 194) + 14 + rand() * 46)
    const len = Math.round(14 + rand() * 34)
    out.push(`M${x} ${y} q${Math.round(len / 2)} -1.6 ${len} 0`)
  }
  return out.join(' ')
})()

/** Faixa de gelo costeiro: o alto da camada da frente, com a borda de baixo irregular (ali começa o mar). */
const SHORE = (() => {
  const rand = seeded(1201)
  const bottom: string[] = []
  for (let x = 1440; x >= 0; x -= 18) {
    const y = (groundY('glacier', 2, x) ?? 194) + 7 + rand() * 5
    bottom.push(`${x} ${Math.round(y * 10) / 10}`)
  }
  return `${smoothLine(GLACIER_POINTS[2]!)} L${bottom.join(' L')} Z`
})()

/** Icebergs que se soltaram do glaciar, perto da parede de gelo. */
const BERGS = [
  { x: 640, y: 208, d: 'M-11 0 L-7 -9 L-2 -14 L3 -10 L8 -12 L12 0 Z', face: 'M3 -10 L8 -12 L12 0 L4 0 Z' },
  { x: 1046, y: 210, d: 'M-8 0 L-4 -8 L2 -10 L8 0 Z', face: 'M2 -10 L8 0 L3 0 Z' },
] as const

/** Plataformas de gelo flutuando no mar: tampo branco, borda azul e a parte submersa clarinha. */
interface Floe {
  x: number
  y: number
  top: string
  side: string
  under: string
  bob: number
  delay: number
  /** Mais apagadas embaixo, onde fica o texto da faixa de informações. */
  opacity: number
}
const FLOATS: Floe[] = (() => {
  const rand = seeded(77)
  // Longe dos textos da faixa de informações (à esquerda e à direita, entre y ≈ 205 e 255):
  // no centro, na frente do glaciar, e algumas lá embaixo, abaixo dos textos.
  const spots: [number, number, number][] = [
    [585, 222, 64], [712, 238, 38], [835, 214, 80], [968, 230, 48], [1092, 218, 56], [760, 262, 30],
    [655, 284, 26], [1020, 278, 34], [210, 300, 44], [1290, 306, 40],
  ]
  return spots.map(([x, y, w]) => {
    const h = 2 + rand() * 1.8
    const pts = [[-w / 2, 0], [-w / 2 + 4 + rand() * 6, -h * 0.4], [-w * 0.1, -h * 0.55], [w * 0.25, -h * 0.35], [w / 2 - 3, -h * 0.45], [w / 2, 0]]
    const r = (n: number) => Math.round(n * 10) / 10
    const top = `M${pts.map(([a, b]) => `${r(a!)} ${r(b!)}`).join(' L')} L${r(w / 2 - 2)} ${r(h * 0.3)} L${r(-w / 2 + 2)} ${r(h * 0.3)} Z`
    const side = `M${r(-w / 2 + 2)} ${r(h * 0.3)} L${r(w / 2 - 2)} ${r(h * 0.3)} L${r(w / 2 - 4)} ${r(h * 0.3 + h)} L${r(-w / 2 + 4)} ${r(h * 0.3 + h)} Z`
    const under = `M${r(-w / 2 + 4)} ${r(h * 1.3)} L${r(w / 2 - 4)} ${r(h * 1.3)} L${r(w / 2 - 9)} ${r(h * 1.3 + 4 + w * 0.06)} L${r(-w / 2 + 9)} ${r(h * 1.3 + 4 + w * 0.06)} Z`
    return { x, y, top, side, under, bob: 3.5 + rand() * 3, delay: -rand() * 6, opacity: y > 250 ? 0.55 : 0.95 }
  })
})()

// ——— Caminhantes ———
interface Walk {
  id: number
  frames: { x: number; y: number }[]
  duration: number
  flip: boolean
}
const played = new WeakSet<Element>()
function play(el: unknown, walk: Walk, done: () => void) {
  if (!(el instanceof Element) || played.has(el) || typeof el.animate !== 'function') return
  played.add(el)
  const last = walk.frames.length - 1
  const frames = walk.frames.map((p, i) => ({ transform: `translate(${p.x}px, ${p.y}px)`, opacity: i === 0 || i === last ? 0 : 1 }))
  const anim = el.animate(frames, { duration: walk.duration * 1000, easing: 'linear', fill: 'forwards' })
  anim.onfinish = done
}
function route(layer: 1 | 2, length: number, duration: number, avoid?: [number, number]): Omit<Walk, 'id'> {
  const toRight = Math.random() < 0.5
  let start = between(60, 1380 - length)
  if (avoid && start < avoid[1] && start + length > avoid[0]) start = toRight ? 40 : 1400 - length
  const [from, to] = toRight ? [start, start + length] : [start + length, start]
  return { frames: walkFrames('glacier', layer, from, to), duration, flip: !toRight }
}
function useWalker(active: () => boolean, delay: (first: boolean) => number, make: () => Omit<Walk, 'id'>) {
  const walk = ref<Walk | null>(null)
  let id = 0
  useRecurring(
    () => active() && !props.paused,
    (first) => (props.often ? between(3, 6) : delay(first)),
    () => {
      if (!walk.value) walk.value = { ...make(), id: ++id }
    },
  )
  return walk
}

const makeBear = () => route(2, 520, 46, [GLACIER_BASE_X - 60, GLACIER_BASE_X + 60])
const bear = useWalker(
  () => props.part === 'front' && daylight.value,
  (first) => (first ? between(120, 300) : between(420, 900)),
  makeBear,
)
const makeFox = () => route(2, 360, 18)
const fox = useWalker(
  () => props.part === 'front' && (props.moments.dawn || props.moments.dusk || props.night > 0.5),
  (first) => (first ? between(60, 160) : between(200, 480)),
  makeFox,
)
const makeOwl = (): Omit<Walk, 'id'> => {
  const toRight = Math.random() < 0.5
  // Voa acima dos picos, contra o céu (a coruja branca some contra a neve).
  const y = between(4, 18)
  const [from, to] = toRight ? [-30, 1470] : [1470, -30]
  return {
    frames: [
      { x: from, y },
      { x: from + (to - from) * 0.35, y: y - 14 },
      { x: from + (to - from) * 0.7, y: y + 6 },
      { x: to, y: y - 6 },
    ],
    duration: 24,
    flip: !toRight,
  }
}
const owl = useWalker(
  () => props.part === 'back' && (props.moments.dusk || props.night > 0.5),
  (first) => (first ? between(90, 240) : between(300, 700)),
  makeOwl,
)

// ——— Gelo caindo da ponta do glaciar ———
const calving = ref<{ id: number; x: number; y: number } | null>(null)
let calvingId = 0
function calve() {
  if (calving.value) return
  const serac = CLIFF.seracs[Math.floor(Math.random() * CLIFF.seracs.length)]!
  calving.value = { id: ++calvingId, x: serac.x, y: serac.y - serac.h / 2 }
  window.setTimeout(() => (calving.value = null), 4200)
}
useRecurring(
  () => props.part === 'front' && daylight.value && !props.paused,
  (first) => (props.often ? between(4, 8) : first ? between(60, 200) : between(240, 600)),
  calve,
)

// Gatilhos manuais do menu de debug
let manualId = 9700
watch(
  () => props.rareEvent?.seq,
  () => {
    const kind = props.rareEvent?.kind
    if (kind === 'polarbear' && props.part === 'front') bear.value = { ...makeBear(), duration: 30, id: ++manualId }
    else if (kind === 'arcticfox' && props.part === 'front') fox.value = { ...makeFox(), duration: 12, id: ++manualId }
    else if (kind === 'snowowl' && props.part === 'back') owl.value = { ...makeOwl(), duration: 16, id: ++manualId }
    else if (kind === 'calving' && props.part === 'front') {
      calving.value = null
      calve()
    }
  },
)

const furColor = computed(() => mixHex('#f3efe2', props.colors[2], 0.15 + props.night * 0.55))
const furShade = computed(() => mixHex(furColor.value, '#7c8a99', 0.45))
const hutColor = computed(() => mixHex('#d9542b', props.colors[2], 0.2 + props.night * 0.45))
const hutShade = computed(() => mixHex(hutColor.value, '#2a1410', 0.35))
const metal = computed(() => mixHex('#9aa6b2', props.colors[2], 0.3 + props.night * 0.4))
const snowLine = computed(() => mixHex('#f4f8fc', props.colors[2], 0.35 + props.night * 0.45))
</script>

<template>
  <!-- ========== BACK (facetas, neve soprada, aurora na neve, coruja) ========== -->
  <template v-if="part === 'back'">
    <path class="glacier-sheen" :d="litD" fill="#ffffff" :opacity="sheenOpacity" />
    <path class="glacier-shade" :d="shadeD" fill="#0b1a33" :opacity="shadeOpacity" />
    <path v-if="(aurora ?? 0) > 0" class="aurora-snow" :d="backLayer" fill="#3df29c" :opacity="(aurora ?? 0) * 0.16" />
    <defs>
      <radialGradient :id="`plume-${uid}`">
        <stop offset="0" stop-color="#ffffff" stop-opacity="0.85" />
        <stop offset="1" stop-color="#ffffff" stop-opacity="0" />
      </radialGradient>
    </defs>
    <g class="plumes" :opacity="plumeOpacity">
      <g v-for="(p, i) in PLUMES" :key="i" :transform="`translate(${p.x} ${p.y + 2})`">
        <ellipse
          class="plume"
          :class="{ paused }"
          cx="14"
          cy="0"
          rx="22"
          ry="4.5"
          :fill="`url(#plume-${uid})`"
          :style="{ animationDuration: `${7 - wind * 3 + i}s`, animationDelay: `${-i * 2.3}s` }"
        />
      </g>
    </g>
    <!-- Coruja-das-neves cruzando o céu baixo -->
    <g v-if="owl" :key="owl.id" class="glacier-owl" :ref="(el) => play(el, owl!, () => (owl = null))" opacity="0">
      <g :transform="`scale(${sx * (owl.flip ? -1 : 1)} 1)`" :fill="furColor" :stroke="furShade" stroke-width="0.4">
        <ellipse cx="0" cy="0" rx="4.2" ry="2.6" />
        <circle cx="3.6" cy="-1.4" r="1.9" />
        <path class="owl-wing" d="M-1 -1 Q-4 -8 -9 -6 Q-5 -3 -1 1 Z M1 -1 Q4 -8 8 -7 Q4 -3 1 1 Z" />
      </g>
    </g>
  </template>

  <!-- ========== MID (língua do glaciar com ogivas e fendas) ========== -->
  <template v-else-if="part === 'mid'">
    <defs>
      <linearGradient :id="`tongue-${uid}`" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" :stop-color="ice.top" stop-opacity="0" />
        <stop offset="0.16" :stop-color="ice.top" />
        <stop offset="0.6" :stop-color="ice.body" />
        <stop offset="1" :stop-color="ice.deep" />
      </linearGradient>
    </defs>
    <path class="ridge-sheen" :d="midLitD" fill="#ffffff" :opacity="sheenOpacity * 0.75" />
    <path class="ridge-shade" :d="midShadeD" fill="#0b1a33" :opacity="shadeOpacity * 1.1" />
    <path :d="midRim" fill="none" :stroke="ice.top" stroke-width="1.4" stroke-linejoin="round" :opacity="0.55 * lit" />
    <path class="glacier-tongue" :d="tongueD" :fill="`url(#tongue-${uid})`" />
    <g fill="none" stroke-linecap="round">
      <path v-for="(d, i) in OGIVES" :key="i" :d="d" :stroke="ice.top" stroke-width="1.1" :opacity="0.5 * lit" />
      <path class="crevasses" :d="CREVASSES" :stroke="ice.crack" stroke-width="0.9" opacity="0.5" />
    </g>
  </template>

  <!-- ========== FRONT (gelo marinho, base de pesquisa, urso-polar, raposa) ========== -->
  <template v-else>
    <!-- Mar: ondulações e plataformas de gelo flutuando -->
    <g class="swells">
      <path
        v-for="(w, i) in SWELLS"
        :key="i"
        class="swell"
        :class="{ paused }"
        :d="w.d"
        :fill="ice.body"
        :opacity="w.opacity * (0.5 + lit * 0.5)"
        :style="{ animationDuration: `${w.speed * swellRate}s` }"
      />
    </g>
    <path
      class="ripples"
      :class="{ paused }"
      :d="RIPPLES"
      fill="none"
      :stroke="snowLine"
      stroke-width="0.8"
      stroke-linecap="round"
      :opacity="0.22 * lit + 0.06"
      :style="{ animationDuration: `${9 * swellRate}s` }"
    />
    <g class="floats">
      <g v-for="(f, i) in FLOATS" :key="i" :transform="`translate(${f.x} ${f.y}) scale(${sx} 1)`" :opacity="f.opacity">
        <g class="float-drift" :class="{ paused }" :style="{ animationDuration: `${f.bob * 7}s`, animationDelay: `${f.delay * 5}s` }">
        <g class="float-bob" :class="{ paused }" :style="{ animationDuration: `${f.bob}s`, animationDelay: `${f.delay}s` }">
          <path :d="f.under" :fill="ice.body" opacity="0.22" />
          <path :d="f.side" :fill="ice.deep" />
          <path :d="f.top" :fill="ice.top" />
        </g>
        </g>
      </g>
    </g>

    <g v-for="(b, i) in BERGS" :key="`berg-${i}`" :transform="`translate(${b.x} ${b.y}) scale(${sx} 1)`">
      <g class="float-drift" :class="{ paused }" :style="{ animationDuration: `${48 + i * 14}s`, animationDelay: `${-i * 9}s` }">
      <g class="float-bob" :class="{ paused }" :style="{ animationDuration: `${5 + i}s` }">
        <path :d="b.d" :fill="ice.top" />
        <path :d="b.face" :fill="ice.deep" />
        <path d="M-9 1 L9 1 L5 6 L-5 6 Z" :fill="ice.body" opacity="0.22" />
      </g>
      </g>
    </g>

    <!-- Faixa de gelo costeiro (onde ficam a base, o urso e a raposa) -->
    <path class="shore-ice" :d="SHORE" :fill="ice.top" :opacity="0.92" />

    <!-- Parede de gelo na ponta do glaciar, com seracs no alto -->
    <g class="glacier-cliff">
      <path :d="CLIFF.d" :fill="ice.deep" />
      <path :d="CLIFF.streaks" fill="none" :stroke="ice.crack" stroke-width="1" stroke-linecap="round" opacity="0.6" />
      <path :d="CLIFF.top" fill="none" :stroke="ice.top" stroke-width="1.6" stroke-linecap="round" :opacity="0.8 * lit + 0.1" />
      <g v-for="(s, i) in CLIFF.seracs" :key="i" :transform="`translate(${s.x} ${s.y}) rotate(${s.tilt})`">
        <path :d="`M${-s.w / 2} 0 L${-s.w / 2 + 1} ${-s.h} L${s.w / 6} ${-s.h - 2.5} L${s.w / 2} ${-s.h + 2} L${s.w / 2} 0 Z`" :fill="ice.body" />
        <path :d="`M${s.w / 6} ${-s.h - 2.5} L${s.w / 2} ${-s.h + 2} L${s.w / 2} 0 L${s.w / 6} 0 Z`" :fill="ice.deep" />
        <path :d="`M${-s.w / 2 + 1} ${-s.h} L${s.w / 6} ${-s.h - 2.5}`" :stroke="ice.top" stroke-width="1.2" stroke-linecap="round" />
      </g>
    </g>
    <g v-if="calving" :key="calving.id" class="calving" :transform="`translate(${calving.x} ${calving.y})`">
      <g class="calving-block">
        <path d="M-4 0 L-3 -7 L3 -8 L5 -2 L3 2 Z" :fill="ice.body" />
        <path d="M3 -8 L5 -2 L3 2 L1 -1 Z" :fill="ice.deep" />
      </g>
      <g class="calving-puff" :fill="ice.top">
        <circle cx="-5" cy="18" r="5" />
        <circle cx="4" cy="16" r="7" />
        <circle cx="12" cy="19" r="4" />
      </g>
    </g>

    <!-- Base de pesquisa: alojamento laranja de teto curvo, antena com farol e rádio -->
    <g class="glacier-base" :transform="`translate(${GLACIER_BASE_X} ${baseY}) scale(${sx} 1)`">
      <!-- Monte de neve onde a base se apoia, com a sombra dela -->
      <path d="M-40 4 Q-36 -3 -20 -2.6 L22 -2.6 Q38 -3 42 4 Z" :fill="ice.top" />
      <ellipse cx="2" cy="-1.4" rx="24" ry="1.6" :fill="hutShade" opacity="0.35" />
      <!-- Tambores de combustível -->
      <rect x="-30" y="-5" width="3.6" height="5" rx="0.6" :fill="metal" />
      <rect x="-25.6" y="-5" width="3.6" height="5" rx="0.6" :fill="metal" />
      <!-- Alojamento -->
      <path d="M-18 0 L-18 -9 Q-18 -17 -6 -17 L10 -17 Q20 -17 20 -9 L20 0 Z" :fill="hutColor" />
      <path d="M-18 -9 Q-18 -17 -6 -17 L10 -17 Q20 -17 20 -9 Z" :fill="snowLine" opacity="0.55" />
      <path d="M12 0 L12 -8 L18 -8 L18 0 Z" :fill="hutShade" />
      <rect
        v-for="k in 3"
        :key="k"
        class="base-window"
        :x="-14 + (k - 1) * 8"
        y="-8"
        width="4.6"
        height="3.4"
        rx="0.6"
        :fill="k <= litWindows ? '#ffd58a' : hutShade"
        :data-lit="k <= litWindows ? '1' : '0'"
      />
      <MusicNotes v-if="music" :night="night" :x="2" :y="-17" :scale="1.7" :dir="-1" :seed="6" />
      <!-- Natal: luzinhas no teto curvo do alojamento e guirlanda na porta -->
      <template v-if="festive?.christmas">
        <XmasLights :night="night" :x1="-18" :y1="-9" :x2="-7" :y2="-16.8" :sag="-0.6" :count="5" :r="0.55" />
        <XmasLights :night="night" :x1="-7" :y1="-17" :x2="10" :y2="-17" :sag="0.5" :count="7" :r="0.55" :seed="2" />
        <XmasLights :night="night" :x1="10" :y1="-16.8" :x2="20" :y2="-9" :sag="-0.6" :count="5" :r="0.55" :seed="4" />
        <XmasWreath :x="15" :y="-5" :r="1.2" />
      </template>
      <template v-if="festive?.halloween">
        <Pumpkin :x="-14" :y="0" :s="0.9" :night="night" />
        <Pumpkin :x="-10.5" :y="0" :s="0.7" :night="night" />
      </template>
      <template v-if="festive?.easter">
        <EasterEggs :x="-14" :y="0" :s="0.9" :night="night" :seed="0" />
        <EasterEggs :x="-10.5" :y="0" :s="0.7" :night="night" :seed="1" />
      </template>
      <template v-if="festive?.junina">
        <Bunting :night="night" :x1="-18" :y1="-9" :x2="-7" :y2="-16.8" :sag="-0.6" :count="4" :r="0.55" />
        <Bunting :night="night" :x1="-7" :y1="-17" :x2="10" :y2="-17" :sag="0.5" :count="6" :r="0.55" :seed="2" />
        <Bunting :night="night" :x1="10" :y1="-16.8" :x2="20" :y2="-9" :sag="-0.6" :count="4" :r="0.55" :seed="4" />
      </template>
      <template v-if="festive?.carnaval">
        <Serpentine :night="night" :x1="-18" :y1="-9" :x2="-7" :y2="-16.8" :sag="-0.6" :count="4" :r="0.55" />
        <Serpentine :night="night" :x1="-7" :y1="-17" :x2="10" :y2="-17" :sag="0.5" :count="6" :r="0.55" :seed="2" />
        <Serpentine :night="night" :x1="10" :y1="-16.8" :x2="20" :y2="-9" :sag="-0.6" :count="4" :r="0.55" :seed="4" />
      </template>
      <!-- Antena com farol (Agentes) e ondas de rádio (Rede) -->
      <path d="M26 0 L28 -34 L30 0 M26.8 -12 L29.2 -12 M27.4 -24 L28.6 -24" :stroke="metal" stroke-width="0.9" fill="none" />
      <circle class="base-beacon" :class="[beaconClass, { paused }]" cx="28" cy="-35" r="1.8" />
      <g
        v-if="radioWaves"
        class="radio"
        :class="{ paused }"
        :style="{ animationDuration: `${radioPeriod}s` }"
        fill="none"
        :stroke="snowLine"
        stroke-width="0.8"
        stroke-linecap="round"
      >
        <path d="M32 -38 Q35 -35 32 -32" />
        <path d="M34.5 -40.5 Q39.5 -35 34.5 -29.5" opacity="0.7" />
        <path d="M24 -38 Q21 -35 24 -32" />
        <path d="M21.5 -40.5 Q16.5 -35 21.5 -29.5" opacity="0.7" />
      </g>
      <!-- Bandeira -->
      <path d="M-22 0 L-22 -20" :stroke="metal" stroke-width="0.7" />
      <path class="flag" :class="{ paused }" d="M-22 -20 L-15 -18.5 L-22 -16.5 Z" fill="#e8453c" />
    </g>

    <!-- Urso-polar andando devagar pelo gelo -->
    <g v-if="bear" :key="bear.id" class="polar-bear" :ref="(el) => play(el, bear!, () => (bear = null))" opacity="0">
      <g :transform="`scale(${sx * (bear.flip ? -1 : 1)} 1)`">
        <g class="bear-walk">
          <path class="legs-a" d="M-7 -5 L-7.5 0 M5 -5 L5.5 0" :stroke="furShade" stroke-width="2.4" stroke-linecap="round" />
          <path class="legs-b" d="M-5 -5 L-4 0 M7 -5 L7.6 0" :stroke="furShade" stroke-width="2.4" stroke-linecap="round" />
          <path
            d="M-10 -6 C-10 -10 -7 -11.5 -2 -11.5 C3 -11.5 6 -10.5 8 -9 L11 -9.5 C13 -9.6 14.4 -8.6 14.6 -7.4 L14 -6.4 L10 -6 C9 -4.6 7 -4 4 -4 L-7 -4 C-9 -4 -10 -4.8 -10 -6 Z"
            :fill="furColor"
          />
          <circle cx="11.2" cy="-10.2" r="0.9" :fill="furColor" />
          <circle cx="14.4" cy="-7.4" r="0.55" fill="#1b1e24" />
        </g>
      </g>
    </g>

    <!-- Raposa-do-ártico trotando -->
    <g v-if="fox" :key="fox.id" class="arctic-fox" :ref="(el) => play(el, fox!, () => (fox = null))" opacity="0">
      <g :transform="`scale(${sx * (fox.flip ? -1 : 1)} 1)`" :fill="furColor">
        <g class="fox-trot">
          <path d="M-4 -3.4 L-5 0 M3 -3.4 L4 0" :stroke="furShade" stroke-width="1" stroke-linecap="round" />
          <path d="M-5 -4 C-5 -6 -2 -6.6 1 -6.4 L4 -6.6 L5.4 -8.6 L6 -7 L7.8 -6.2 L5.6 -5.2 C5 -3.8 3 -3.2 0 -3.2 L-4 -3.2 Z" />
          <path d="M-5 -4.6 C-8 -5 -10 -3.6 -11 -5.6 C-9.4 -7 -7 -6.6 -5 -5.6 Z" />
        </g>
      </g>
    </g>
  </template>
</template>

<style scoped>
.aurora-snow {
  mix-blend-mode: screen;
  transition: opacity 8s ease;
}
.plume {
  animation: plume-blow 6s ease-in-out infinite;
  transform-box: fill-box;
  transform-origin: 0% 50%;
}
@keyframes plume-blow {
  0% {
    opacity: 0;
    transform: translateX(-6px) scaleX(0.4);
  }
  30% {
    opacity: 1;
  }
  100% {
    opacity: 0;
    transform: translateX(26px) scaleX(1.5);
  }
}
.owl-wing {
  transform-box: fill-box;
  transform-origin: 50% 100%;
  animation: owl-flap 0.6s ease-in-out infinite alternate;
}
@keyframes owl-flap {
  to {
    transform: scaleY(0.35);
  }
}
.calving-block {
  animation: calve-fall 2.2s cubic-bezier(0.5, 0, 0.9, 0.6) forwards;
}
@keyframes calve-fall {
  0% {
    transform: translate(0, 0) rotate(0);
  }
  20% {
    transform: translate(1px, 1px) rotate(6deg);
  }
  100% {
    transform: translate(6px, 20px) rotate(40deg);
    opacity: 0.2;
  }
}
.calving-puff {
  opacity: 0;
  transform-box: fill-box;
  transform-origin: 50% 100%;
  animation: calve-puff 3s ease-out 1.7s forwards;
}
@keyframes calve-puff {
  0% {
    opacity: 0;
    transform: scale(0.3);
  }
  25% {
    opacity: 0.85;
  }
  100% {
    opacity: 0;
    transform: scale(1.6) translateY(-5px);
  }
}
.base-beacon {
  fill: #ff4a3a;
  animation: beacon-blink 2.4s steps(1, end) infinite;
}
.base-beacon.working {
  fill: #ffd27a;
  animation: none;
}
.base-beacon.waiting {
  fill: #ffae3a;
  animation: beacon-pulse 1.1s ease-in-out infinite;
}
@keyframes beacon-blink {
  0%,
  70% {
    opacity: 0.25;
  }
  71%,
  100% {
    opacity: 1;
  }
}
@keyframes beacon-pulse {
  50% {
    opacity: 0.3;
  }
}
.radio {
  animation: radio-pulse 2s ease-out infinite;
}
@keyframes radio-pulse {
  0% {
    opacity: 0;
  }
  30% {
    opacity: 0.9;
  }
  100% {
    opacity: 0;
  }
}
.flag {
  transform-box: fill-box;
  transform-origin: 0% 50%;
  animation: flag-wave 1.4s ease-in-out infinite alternate;
}
@keyframes flag-wave {
  to {
    transform: scaleX(0.82) skewY(4deg);
  }
}
.bear-walk {
  animation: bear-sway 1.1s ease-in-out infinite alternate;
}
@keyframes bear-sway {
  to {
    transform: translateY(-0.6px);
  }
}
.legs-a {
  animation: legs 1.1s steps(1, end) infinite;
}
.legs-b {
  animation: legs 1.1s steps(1, end) -0.55s infinite;
}
@keyframes legs {
  0% {
    visibility: visible;
  }
  50%,
  100% {
    visibility: hidden;
  }
}
.fox-trot {
  animation: fox-bob 0.3s ease-in-out infinite alternate;
}
@keyframes fox-bob {
  to {
    transform: translateY(-1px);
  }
}
.float-bob {
  animation: float-bob 4s ease-in-out infinite alternate;
}
@keyframes float-bob {
  from {
    transform: translateY(-0.6px) rotate(-1.2deg);
  }
  to {
    transform: translateY(0.8px) rotate(1deg);
  }
}
.float-drift {
  animation: float-drift 30s ease-in-out infinite alternate;
}
@keyframes float-drift {
  from {
    transform: translateX(-7px);
  }
  to {
    transform: translateX(7px);
  }
}
.swell {
  animation: swell-slide 80s linear infinite;
}
@keyframes swell-slide {
  to {
    transform: translateX(-1440px);
  }
}
.ripples {
  animation: ripple-shimmer 9s ease-in-out infinite alternate;
}
/* Só desliza: animar stroke-opacity redesenhava a paisagem inteira a cada quadro (~7 pontos de CPU). */
@keyframes ripple-shimmer {
  0% {
    transform: translateX(0);
  }
  100% {
    transform: translateX(-14px);
  }
}
.paused,
.paused * {
  animation-play-state: paused;
}
@media (prefers-reduced-motion: reduce) {
  .plume,
  .owl-wing,
  .base-beacon,
  .radio,
  .flag,
  .bear-walk,
  .legs-a,
  .legs-b,
  .fox-trot,
  .float-bob,
  .float-drift,
  .swell,
  .ripples {
    animation: none;
  }
}
:root.deskweb-reduce-motion .plume,
:root.deskweb-reduce-motion .owl-wing,
:root.deskweb-reduce-motion .base-beacon,
:root.deskweb-reduce-motion .radio,
:root.deskweb-reduce-motion .flag,
:root.deskweb-reduce-motion .bear-walk,
:root.deskweb-reduce-motion .legs-a,
:root.deskweb-reduce-motion .legs-b,
:root.deskweb-reduce-motion .fox-trot,
:root.deskweb-reduce-motion .float-bob,
:root.deskweb-reduce-motion .float-drift,
:root.deskweb-reduce-motion .swell,
:root.deskweb-reduce-motion .ripples {
  animation: none;
}
</style>
