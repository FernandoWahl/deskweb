<script setup lang="ts">
// Vida e cenário do Campo (SVG 1440×340):
// `back`: catavento metálico (CPU + vento), cavalo correndo livre ao fundo e neblina suave ao amanhecer.
// `mid`:  casa de campo rústica (chaminé pela CPU, janelas pela hora, lampião da varanda pelos Agentes IA, clique
//         alterna as luzes), árvore solitária com balanço de corda e lampião, cerca de madeira rústica, flores e andorinhas.
// `front`: tufos de capim balançando, flores/espigas sazonais, lebre saltando, sementes de dente-de-leão e vaga-lumes (Rede).
import { computed, ref, watch } from 'vue'
import { gustLean } from './gust'
import type { RareEventTrigger } from './debug'
import {
  FIELD_HOUSE_SCALE,
  FIELD_HOUSE_X,
  groundY,
  makeFlowers,
  makeTufts,
  walkFrames,
  type CityAgentState,
  type Moments,
  type Season,
} from './life'
import { useRecurring, useSmoothAnimation } from './recurring'
import { mixHex } from './scene'
import MusicNotes from './MusicNotes.vue'
import type { Festive } from './holidays'
import XmasLights from './XmasLights.vue'
import Bunting from './Bunting.vue'
import EasterEggs from './EasterEggs.vue'
import EasterBunny from './EasterBunny.vue'
import Serpentine from './Serpentine.vue'
import Pumpkin from './Pumpkin.vue'
import Bonfire from './Bonfire.vue'
import XmasTree from './XmasTree.vue'
import XmasWreath from './XmasWreath.vue'

const props = defineProps<{
  part: 'back' | 'mid' | 'front'
  colors: readonly [string, string, string]
  night: number
  moments: Moments
  season: Season
  /** 0 a 1. */
  wind: number
  /** Rajada de vento (SkyScene): inclina as plantas por alguns segundos. */
  gust?: boolean
  snowy: boolean
  width: number
  paused: boolean
  often?: boolean
  /** CPU (0..100): acelera o catavento metálico ao fundo. */
  cpu?: number | null
  /** Rede (0..1): aumenta a frequência de andorinhas e a quantidade de sementes/vaga-lumes. */
  traffic?: number
  /** Agentes IA: 'working' acende o lampião na árvore em amarelo quente fixo; 'waiting' pulsa em âmbar. */
  agentState?: CityAgentState
  rareEvent?: RareEventTrigger | null
  /** Música tocando no Mac: notas saem da casa. */
  music?: boolean
  /** Datas comemorativas (enfeites de Natal na temporada, brilho dos fogos no Réveillon). */
  festive?: Festive
  /** Hora local (0 a 23): as janelas da casa apagam tarde da noite. */
  hour?: number
  /** Conta os cliques na casa (SkyScene): cada um avança as luzes (automático, todas acesas, apagadas). */
  houseSignal?: number
}>()

const sx = computed(() => 1440 / Math.max(1, props.width))
const uid = Math.random().toString(36).slice(2, 8)
const day = computed(() => props.moments.day)
const wintry = computed(() => props.snowy || props.season === 'winter')
const between = (min: number, max: number) => min + Math.random() * (max - min)

const cpuLoad = computed(() => Math.min(1, Math.max(0, (props.cpu ?? 25) / 100)))
const trafficLevel = computed(() => Math.min(1, Math.max(0, props.traffic ?? 0.25)))

// ——— Caminhantes / voadores ———
interface WalkFrame {
  x: number
  y: number
}
interface Walk {
  id: number
  frames: WalkFrame[]
  duration: number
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
  }))
  const anim = el.animate(frames, { duration: walk.duration * 1000, easing: 'linear', fill: 'forwards' })
  anim.onfinish = done
}

function fieldRoute(layer: 0 | 1 | 2, length: number, duration: number, margin = 80): Omit<Walk, 'id'> {
  const toRight = Math.random() < 0.5
  const start = between(margin, 1440 - margin - length)
  const [from, to] = toRight ? [start, start + length] : [start + length, start]
  return { frames: walkFrames('field', layer, from, to), duration, flip: !toRight }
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

// Cavalo correndo livre na crista ao fundo (evento raro, dia/crepúsculo)
const makeHorse = () => fieldRoute(0, 420, 26, 90)
const horse = useWalker(
  () => props.part === 'back' && (day.value || props.moments.dawn || props.moments.dusk),
  (first) => (first ? between(90, 220) : between(260, 560)),
  makeHorse,
)

// Desenho do cavalo, virado para a direita, com o chão em y = 0. O galope tem 4 quadros
// (alcance, apoio da frente, recolhido, impulso de trás); cada perna é [ombro ou quadril, joelho, casco].
// As pernas do lado de lá (`far`) saem mais escuras, para dar profundidade.
type Pt = readonly [number, number]
interface HorseFrame {
  near: readonly (readonly Pt[])[]
  far: readonly (readonly Pt[])[]
}
const HORSE_GAIT: readonly HorseFrame[] = [
  {
    near: [[[6.2, -9.6], [10.5, -5.2], [14, -2.2]], [[-7.6, -10.2], [-11.2, -5.6], [-14.6, -2.6]]],
    far: [[[5, -9.6], [8.4, -4.6], [10.8, -0.6]], [[-6.4, -10.2], [-9, -4.6], [-11.6, -0.6]]],
  },
  {
    near: [[[6.2, -9.6], [8.2, -4.6], [8.8, 0]], [[-7.6, -10.2], [-5.2, -5.6], [-6.4, -2]]],
    far: [[[5, -9.6], [6.4, -4.6], [5.4, 0]], [[-6.4, -10.2], [-9.4, -5], [-10, -0.2]]],
  },
  {
    near: [[[6.2, -9.6], [7.8, -5.4], [5.6, -3]], [[-7.6, -10.2], [-4.6, -6], [-2.6, -3.4]]],
    far: [[[5, -9.6], [3.6, -5.2], [5.2, -2.2]], [[-6.4, -10.2], [-3.6, -5.6], [-3, -2]]],
  },
  {
    near: [[[6.2, -9.6], [9.6, -6.6], [11.2, -3.6]], [[-7.6, -10.2], [-6.6, -4.6], [-4.6, 0]]],
    far: [[[5, -9.6], [8, -5], [7.6, -1.8]], [[-6.4, -10.2], [-8, -4.6], [-9, 0]]],
  },
]
// Coxa ou antebraço (grosso) e canela até o casco (fino), em traços separados.
const segment = (a: Pt | undefined, b: Pt | undefined) => (a && b ? `M${a[0]} ${a[1]} L${b[0]} ${b[1]}` : '')
const upperLegs = (legs: readonly (readonly Pt[])[]) => legs.map((l) => segment(l[0], l[1])).join(' ')
const lowerLegs = (legs: readonly (readonly Pt[])[]) => legs.map((l) => segment(l[1], l[2])).join(' ')
const horseFill = computed(() => mixHex(props.colors[1], '#3b2416', 0.65))
const horseDark = computed(() => mixHex(horseFill.value, '#120b06', 0.45))

// Andorinhas em voo rasante sobre o campo (dia/entardecer; mais frequentes com Rede alta)
const makeSwallows = (): Omit<Walk, 'id'> => {
  const toRight = Math.random() < 0.5
  const [from, to] = toRight ? [60, 1380] : [1380, 60]
  const y0 = between(118, 148)
  return {
    frames: [
      { x: from, y: y0 },
      { x: from + (to - from) * 0.3, y: y0 + 16 },
      { x: from + (to - from) * 0.65, y: y0 - 8 },
      { x: to, y: y0 + 6 },
    ],
    duration: 20,
    flip: !toRight,
  }
}
const swallows = useWalker(
  () => props.part === 'mid' && !wintry.value && (day.value || props.moments.dusk || props.moments.dawn),
  (first) => (first ? between(16, 45) : between(50, 120) * (1.35 - trafficLevel.value * 0.7)),
  makeSwallows,
)

// Lebre saltando entre o capim na frente
const makeHare = () => fieldRoute(2, 260, 14, 70)
const hare = useWalker(
  () => props.part === 'front' && (day.value || props.moments.dawn || props.moments.dusk),
  (first) => (first ? between(30, 85) : between(110, 240)),
  makeHare,
)

// Triggers manuais do menu de debug
const manualDandelion = ref(false)
const manualFireflies = ref(false)
let manualId = 9500
watch(
  () => props.rareEvent?.seq,
  () => {
    const kind = props.rareEvent?.kind
    if (!kind) return
    if (kind === 'horse' && props.part === 'back') horse.value = { ...makeHorse(), duration: 20, id: ++manualId }
    else if (kind === 'swallows' && props.part === 'mid') swallows.value = { ...makeSwallows(), duration: 16, id: ++manualId }
    else if (kind === 'hare' && props.part === 'front') hare.value = { ...makeHare(), duration: 11, id: ++manualId }
    else if (kind === 'dandelion' && props.part === 'front') {
      manualDandelion.value = true
      window.setTimeout(() => (manualDandelion.value = false), 30_000)
    } else if (kind === 'fireflies' && props.part === 'front') {
      manualFireflies.value = true
      window.setTimeout(() => (manualFireflies.value = false), 35_000)
    }
  },
)

// ——— Catavento metálico de campo (back, à esquerda) ———
const windpump = { x: 256, y: groundY('field', 0, 256)! + 2 }
const windpumpColor = computed(() => mixHex(props.colors[0], '#4e555e', 0.55 * (1 - props.night * 0.65)))
const windpumpEl = ref<SVGGElement | null>(null)
const windpumpRate = computed(() =>
  props.paused ? 0 : (0.35 + props.wind * 2.2) * (1 + cpuLoad.value * 2.2) * (props.gust ? 1.7 : 1) * (props.agentState === 'working' ? 1.35 : 1),
)
useSmoothAnimation(windpumpEl, [{ transform: 'rotate(0deg)' }, { transform: 'rotate(360deg)' }], 9_500, () => windpumpRate.value)
const windpumpBlades = Array.from({ length: 8 }, (_, i) => i * 45)

// ——— Árvore solitária no alto do campo (mid, à direita) + balanço + lampião ———
const tree = { x: 1090, y: groundY('field', 1, 1090)! + 4 }
const treeTrunk = computed(() => mixHex(props.colors[1], '#4d3525', 0.72 * (1 - props.night * 0.75)))
const treeCanopy = computed(() => {
  const base =
    props.season === 'spring'
      ? '#4e8f53'
      : props.season === 'summer'
        ? '#316a3d'
        : props.season === 'autumn'
          ? '#c7722c'
          : '#5a6b78'
  return mixHex(props.colors[1], base, 0.74 * (1 - props.night * 0.72))
})
const treeCanopyLight = computed(() => {
  const base =
    props.season === 'spring'
      ? '#6eb56c'
      : props.season === 'summer'
        ? '#45874d'
        : props.season === 'autumn'
          ? '#e09d38'
          : '#7d8f9e'
  return mixHex(props.colors[1], base, 0.72 * (1 - props.night * 0.72))
})
const treeBlossoms = [
  [-18, -42], [-6, -49], [10, -47], [20, -38], [-12, -33], [4, -36], [15, -31],
]
const swingAngle = computed(() => `${(2.5 + props.wind * 11).toFixed(1)}deg`)
const treeLampOn = computed(() => props.night > 0.22 || props.agentState === 'working' || props.agentState === 'waiting')
const treeLampColor = computed(() => (props.agentState === 'waiting' ? '#ffb340' : '#ffe294'))

// ——— Casa de campo rústica (mid, à esquerda, atrás da cerca) ———
const house = { x: FIELD_HOUSE_X, y: groundY('field', 1, FIELD_HOUSE_X)! + 4 }
const houseWood = computed(() => mixHex(props.colors[1], '#9a6a44', 0.74 * (1 - props.night * 0.78)))
const houseWoodDark = computed(() => mixHex(houseWood.value, '#2a1a10', 0.38))
const houseRoof = computed(() => mixHex(props.colors[1], '#5b3a2a', 0.74 * (1 - props.night * 0.75)))
const houseStone = computed(() => mixHex(props.colors[1], '#8d8780', 0.66 * (1 - props.night * 0.75)))
const houseShutter = computed(() => mixHex(props.colors[1], '#46613f', 0.66 * (1 - props.night * 0.75)))
const houseGlass = computed(() => mixHex(props.colors[1], '#c6dced', 0.55 * (1 - props.night * 0.8)))
const housePuffs = Array.from({ length: 4 }, (_, k) => ({ r: 1 + k * 0.5, delay: k * 1.35 }))
/** Floreiras nas janelas na primavera e no verão. */
const houseFlowers = computed(() => !wintry.value && (props.season === 'spring' || props.season === 'summer'))

/** Luzes da casa: o clique (modo interação) troca entre automático, todas acesas e apagadas. */
type HouseLights = 'auto' | 'on' | 'off'
const houseLights = ref<HouseLights>('auto')
watch(
  () => props.houseSignal,
  (count, before) => {
    if (count == null || count === before) return
    houseLights.value = houseLights.value === 'auto' ? 'on' : houseLights.value === 'on' ? 'off' : 'auto'
  },
)
/** Janela da sala, do quarto e do sótão: acendem uma a uma no anoitecer; tarde da noite só fica a da sala. */
const houseWindows = computed(() => {
  if (houseLights.value !== 'auto') return [0, 1, 2].map(() => houseLights.value === 'on')
  const h = props.hour ?? 20
  const late = h >= 23 || h < 5
  return [0.18, 0.32, 0.46].map((threshold, i) => props.night > threshold && !(late && i > 0) && !(i === 2 && h >= 22))
})
const houseLit = computed(() => houseWindows.value.some(Boolean))

/** Fumaça da chaminé: mais forte no inverno, à noite e com a CPU alta. */
const houseSmoke = computed(() => {
  if (props.cpu == null) return wintry.value || props.night > 0.45 ? 0.6 : 0.35
  const base = wintry.value ? 0.3 : props.night > 0.45 ? 0.22 : 0.12
  return Number(Math.min(0.92, base + cpuLoad.value * 0.7).toFixed(2))
})

/** Lampião da varanda: aceso à noite (se as luzes não foram apagadas); com agentes, acende e pulsa em âmbar quando esperam. */
const porchLampOn = computed(
  () => props.agentState === 'waiting' || props.agentState === 'working' || (props.night > 0.22 && houseLights.value !== 'off') || houseLights.value === 'on',
)
const porchLampColor = computed(() => (props.agentState === 'waiting' ? '#ffb340' : '#ffdf8e'))

// Cerca de madeira rústica cruzando toda a tela acompanhando a curva da camada do meio
const fencePosts = Array.from({ length: 40 }, (_, i) => {
  const x = -10 + i * 38
  const clamped = Math.max(0, Math.min(1440, x))
  return { x, y: groundY('field', 1, clamped)! + 3 }
})
const fenceColor = computed(() => mixHex(props.colors[1], '#5c412d', 0.68 * (1 - props.night * 0.72)))

// ——— Capim, flores, espigas douradas, dentes-de-leão e vaga-lumes ———
const tufts = makeTufts()
const flowers = computed(() => makeFlowers(props.season))
const midFlowers = computed(() => (wintry.value ? [] : flowers.value.filter((f) => f.y <= (groundY('field', 2, f.x) ?? 0))))
const frontFlowers = computed(() => (wintry.value ? [] : flowers.value.filter((f) => f.y > (groundY('field', 2, f.x) ?? 0))))
const grassColors = computed(() => {
  const accent =
    props.season === 'autumn' ? '#b38b3e' : wintry.value ? '#8c9fb0' : '#5e8842'
  return [
    mixHex(props.colors[2], props.colors[1], 0.45),
    mixHex(props.colors[2], accent, 0.38 * (1 - props.night * 0.75)),
  ]
})
const swayAngle = computed(() => 2 + props.wind * 9)
/** Inclinação na rajada (o balanço normal continua por dentro). */
const leanStyle = computed(() => ({ transform: `rotate(${props.gust ? gustLean(props.wind).toFixed(1) : 0}deg)` }))

// Sementes de dente-de-leão voando ao vento de dia
const ALL_SEEDS = Array.from({ length: 14 }, (_, i) => ({
  x: (i * 117 + 40) % 1360,
  y: 138 + ((i * 31) % 72),
  dur: 9 + (i % 5) * 2.1,
  delay: (i * 1.1) % 9,
}))
const dandelions = computed(() => {
  const active = manualDandelion.value || (day.value && !wintry.value && (props.wind > 0.1 || trafficLevel.value > 0.4))
  if (!active) return []
  const count = manualDandelion.value ? 14 : Math.round(4 + (props.wind * 0.5 + trafficLevel.value * 0.5) * 10)
  return ALL_SEEDS.slice(0, count)
})

// Vaga-lumes sobre o capim à noite (fora do inverno; escalam com Rede)
const ALL_FIREFLIES = Array.from({ length: 24 }, (_, i) => {
  const x = 48 + ((i * 173 + 31) % 1344)
  const y = 178 + ((i * 29) % 116)
  return { x, y, r: 0.95 + (i % 3) * 0.35, dur: 3.5 + (i % 4) * 0.85, delay: (i * 0.71) % 5 }
})
const fireflies = computed(() => {
  if (!manualFireflies.value && (props.night < 0.38 || wintry.value)) return []
  const base = props.season === 'summer' ? 10 : props.season === 'spring' ? 7 : 4
  const count = manualFireflies.value ? 24 : Math.min(24, Math.round(base + trafficLevel.value * 14))
  return ALL_FIREFLIES.slice(0, count)
})
</script>

<template>
  <!-- ========== BACK (catavento metálico + cavalo raro + neblina) ========== -->
  <template v-if="part === 'back'">
    <!-- Catavento metálico de campo (gira com vento + CPU) -->
    <g class="field-windpump" :transform="`translate(${windpump.x} ${windpump.y}) scale(${sx} 1)`">
      <g :stroke="windpumpColor" stroke-width="0.9" fill="none">
        <line x1="-5" y1="0" x2="-1.5" y2="-32" />
        <line x1="5" y1="0" x2="1.5" y2="-32" />
        <line x1="-3.8" y1="-10" x2="3.8" y2="-10" stroke-width="0.65" />
        <line x1="-2.7" y1="-20" x2="2.7" y2="-20" stroke-width="0.65" />
        <line x1="-4.4" y1="-3" x2="3.4" y2="-10" stroke-width="0.55" opacity="0.8" />
        <line x1="4.4" y1="-3" x2="-3.4" y2="-10" stroke-width="0.55" opacity="0.8" />
        <line x1="-3.4" y1="-10" x2="2.4" y2="-20" stroke-width="0.55" opacity="0.8" />
        <line x1="3.4" y1="-10" x2="-2.4" y2="-20" stroke-width="0.55" opacity="0.8" />
      </g>
      <!-- Leme traseiro -->
      <path d="M1 -32 L11 -34 L11 -29 L1 -31 Z" :fill="windpumpColor" opacity="0.85" />
      <!-- Roda de pás girando -->
      <g transform="translate(0 -32)">
        <g ref="windpumpEl" class="windpump-wheel">
          <circle r="9.5" fill="none" :stroke="windpumpColor" stroke-width="0.65" />
          <g v-for="deg in windpumpBlades" :key="deg" :transform="`rotate(${deg})`">
            <path d="M-0.9 -1.5 L-1.8 -9.2 L1.2 -9.2 L0.8 -1.5 Z" :fill="windpumpColor" />
          </g>
          <circle r="1.4" :fill="windpumpColor" />
        </g>
      </g>
    </g>

    <!-- Cavalo correndo livre na crista ao fundo -->
    <g v-if="horse" :key="horse.id" class="field-horse" :ref="(el) => play(el, horse!, () => (horse = null))" opacity="0">
      <g :transform="`scale(${sx * (horse.flip ? -1 : 1)} 1)`">
        <g class="horse-gallop" stroke-linecap="round" stroke-linejoin="round" fill="none">
          <!-- Pernas do lado de lá (atrás do corpo) -->
          <g v-for="(frame, i) in HORSE_GAIT" :key="`far-${i}`" :class="['horse-legs', `f${i}`]" :stroke="horseDark">
            <path :d="upperLegs(frame.far)" stroke-width="2" />
            <path :d="lowerLegs(frame.far)" stroke-width="1.1" />
          </g>
          <!-- Cauda ao vento -->
          <path class="horse-tail" d="M-10.2 -12.4 C-13 -13.4 -15.6 -11.8 -18.4 -13.2 M-10.4 -11.6 C-13 -11.4 -15.2 -9.6 -17.6 -10.4" :stroke="horseDark" stroke-width="1.5" />
          <!-- Corpo, pescoço arqueado e cabeça -->
          <path
            :fill="horseFill"
            d="M-10 -12.5 C-8 -14.6 -5 -14.4 -2 -13.6 C1 -13 4 -13.2 6.5 -14.8 C8.5 -16.5 10 -19.5 11.5 -21.6 C12.3 -22.6 13.6 -22.4 14.2 -21.4 L17.8 -17.2 C18.4 -16.3 17.6 -15.2 16.6 -15.5 L14.2 -16.2 C13 -16.4 12.3 -15.6 11.8 -14.6 C11.2 -13 10.2 -11 9.4 -9.6 C8.8 -8.4 7.8 -7.6 6.6 -7.4 L4 -7.2 C1 -7.2 -2.5 -7.4 -4.5 -7.8 C-6 -7.4 -7.6 -6.6 -9 -7.2 C-10.6 -8 -11.3 -10.2 -10 -12.5 Z"
          />
          <!-- Orelha e crina -->
          <path :fill="horseFill" d="M12.6 -22.2 L13 -24.6 L13.9 -22.2 Z" />
          <path class="horse-mane" d="M6.8 -14.6 C8.5 -16.4 10 -19.3 11.5 -21.7 M12.8 -22 L13.8 -20.6" :stroke="horseDark" stroke-width="1.5" />
          <!-- Pernas do lado de cá -->
          <g v-for="(frame, i) in HORSE_GAIT" :key="`near-${i}`" :class="['horse-legs', `f${i}`]" :stroke="horseFill">
            <path :d="upperLegs(frame.near)" stroke-width="2.3" />
            <path :d="lowerLegs(frame.near)" stroke-width="1.25" />
          </g>
        </g>
      </g>
    </g>

    <!-- Neblina leve ao amanhecer -->
    <g v-if="moments.dawn" class="mist">
      <defs>
        <radialGradient :id="`fdimist-${uid}`">
          <stop offset="0" stop-color="#ffffff" stop-opacity="0.55" />
          <stop offset="1" stop-color="#ffffff" stop-opacity="0" />
        </radialGradient>
      </defs>
      <ellipse v-for="mx in [260, 720, 1180]" :key="mx" :cx="mx" cy="160" rx="240" ry="14" :fill="`url(#fdimist-${uid})`" />
    </g>
  </template>

  <!-- ========== MID (cerca rústica, árvore solitária + balanço + lampião, flores e andorinhas) ========== -->
  <template v-else-if="part === 'mid'">
    <!-- Casa de campo rústica: toras, base de pedra, chaminé, varanda e floreiras (atrás da cerca) -->
    <g class="field-house" :transform="`translate(${house.x} ${house.y}) scale(${sx * FIELD_HOUSE_SCALE} ${FIELD_HOUSE_SCALE})`">
      <defs>
        <radialGradient :id="`fhouse-glow-${uid}`">
          <stop offset="0" stop-color="#ffcf7a" stop-opacity="0.55" />
          <stop offset="1" stop-color="#ffcf7a" stop-opacity="0" />
        </radialGradient>
        <radialGradient :id="`fhouse-porch-${uid}`">
          <stop offset="0" :stop-color="porchLampColor" stop-opacity="0.75" />
          <stop offset="0.55" :stop-color="porchLampColor" stop-opacity="0.2" />
          <stop offset="1" :stop-color="porchLampColor" stop-opacity="0" />
        </radialGradient>
      </defs>

      <!-- Sombra de dia e luz das janelas no chão à noite -->
      <ellipse v-if="night < 0.6" cx="2" cy="0.6" rx="23" ry="2.4" fill="#0b1020" :opacity="0.18 * (1 - night)" />
      <ellipse v-if="houseLit && night > 0.25" cx="-6" cy="1.2" rx="20" ry="3.6" :fill="`url(#fhouse-glow-${uid})`" :opacity="Math.min(1, night * 1.3)" />

      <!-- Fumaça da chaminé (CPU) -->
      <g :opacity="houseSmoke" transform="translate(-9.3 -25)">
        <circle
          v-for="(p, k) in housePuffs"
          :key="k"
          class="steam-puff"
          :r="(p.r * (0.85 + cpuLoad * 0.45)).toFixed(2)"
          :fill="night > 0.5 ? '#a2acc2' : '#eef2f7'"
          :style="{ '--dx': `${(5 + wind * 16).toFixed(1)}px`, animationDelay: `-${p.delay}s` }"
        />
      </g>
      <!-- Chaminé de pedra -->
      <rect x="-11" y="-24.6" width="3.4" height="10" :fill="houseStone" />
      <rect x="-11.4" y="-25.4" width="4.2" height="1.1" :fill="houseWoodDark" />

      <!-- Lenha empilhada -->
      <g transform="translate(-19.2 -1.2)" :fill="houseWood">
        <circle v-for="([lx, ly], i) in [[0, 0], [1.9, 0], [3.8, 0], [0.95, -1.6], [2.85, -1.6], [1.9, -3.2]]" :key="i" :cx="lx" :cy="ly" r="0.95" :stroke="houseWoodDark" stroke-width="0.25" />
      </g>

      <!-- Paredes de toras e base de pedra -->
      <rect x="-14" y="-12" width="24" height="12" :fill="houseWood" />
      <line v-for="ly in [-9.6, -7.2, -4.8, -2.4]" :key="ly" x1="-14" :y1="ly" x2="10" :y2="ly" :stroke="houseWoodDark" stroke-width="0.35" opacity="0.55" />
      <rect x="-14.6" y="-1.8" width="25.2" height="1.8" :fill="houseStone" />

      <!-- Varanda: piso, coluna e telhadinho -->
      <rect x="10" y="-1.4" width="10.4" height="1.4" :fill="houseWoodDark" />
      <line x1="19.6" y1="-8.7" x2="19.6" y2="-1.4" :stroke="houseWoodDark" stroke-width="0.9" />
      <line x1="15" y1="-9.4" x2="15" y2="-1.4" :stroke="houseWoodDark" stroke-width="0.6" opacity="0.8" />
      <path d="M9.4 -10.8 L20.8 -8.7 L20.8 -7.8 L9.4 -9.8 Z" :fill="houseRoof" />
      <path v-if="wintry" d="M9.4 -10.8 L20.8 -8.7 L20.8 -8.2 L9.4 -10.2 Z" fill="#f3f7ff" :opacity="0.9 * (1 - night * 0.4)" />

      <!-- Telhado em duas águas, com neve no inverno -->
      <path d="M-17.2 -11.2 L-2 -22.6 L13.2 -11.2 Z" :fill="houseRoof" />
      <path d="M-17.2 -11.2 L13.2 -11.2" :stroke="houseWoodDark" stroke-width="0.6" />
      <path v-if="wintry" d="M-17.2 -11.2 L-2 -22.6 L13.2 -11.2 L11.2 -11.2 L-2 -20.9 L-15.2 -11.2 Z" fill="#f3f7ff" :opacity="0.92 * (1 - night * 0.4)" />
      <!-- Janelinha redonda do sótão -->
      <circle cx="-2" cy="-15.6" r="1.7" :fill="houseWindows[2] ? '#ffd98a' : houseGlass" :stroke="houseWoodDark" stroke-width="0.4" />

      <!-- Janelas com venezianas (sala e quarto) -->
      <g v-for="(wx, i) in [-11.6, -5]" :key="wx">
        <rect :x="wx - 1.3" y="-8.8" width="1.1" height="4.2" :fill="houseShutter" />
        <rect :x="wx + 4.6" y="-8.8" width="1.1" height="4.2" :fill="houseShutter" />
        <rect :x="wx" y="-8.8" width="4.4" height="4.2" :fill="houseWindows[i] ? '#ffe194' : houseGlass" :opacity="houseWindows[i] ? 0.96 : 0.8" />
        <line :x1="wx + 2.2" y1="-8.8" :x2="wx + 2.2" y2="-4.6" :stroke="houseWoodDark" stroke-width="0.4" />
        <line :x1="wx" y1="-6.7" :x2="wx + 4.4" y2="-6.7" :stroke="houseWoodDark" stroke-width="0.4" />
        <rect :x="wx - 0.3" y="-4.6" width="5" height="1" :fill="houseWoodDark" />
        <g v-if="houseFlowers" :opacity="1 - night * 0.6">
          <circle v-for="fx in [0.6, 1.8, 3, 4.2]" :key="fx" :cx="wx + fx" cy="-4.9" r="0.55" :fill="fx === 1.8 || fx === 4.2 ? '#f08aa5' : '#ffd166'" />
        </g>
      </g>

      <!-- Porta de tábuas -->
      <rect x="4" y="-7.8" width="4" height="7.8" :fill="houseWoodDark" />
      <line x1="6" y1="-7.8" x2="6" y2="0" :stroke="houseWood" stroke-width="0.25" opacity="0.5" />
      <circle cx="7.2" cy="-3.8" r="0.3" fill="#d9b25a" />

      <!-- Lampião da varanda (Agentes IA) -->
      <line x1="12.4" y1="-10.3" x2="12.4" y2="-8.6" :stroke="houseWoodDark" stroke-width="0.35" />
      <g v-if="porchLampOn" class="porch-lamp" :class="agentState || 'idle'">
        <circle cx="12.4" cy="-7.8" r="6.5" :fill="`url(#fhouse-porch-${uid})`" />
        <circle cx="12.4" cy="-7.8" r="0.95" :fill="porchLampColor" />
      </g>
      <circle v-else cx="12.4" cy="-7.8" r="0.75" :fill="houseWoodDark" />
      <!-- Música tocando no Mac: notas saindo pela janelinha do sótão -->
      <MusicNotes v-if="music" :night="night" :x="-2" :y="-17.6" :seed="1" />
      <!-- Natal: árvore na janela da sala, luzinhas no telhado e na varanda, guirlanda na porta -->
      <template v-if="festive?.christmas">
        <XmasTree :x="-9.4" :y="-4.7" :h="3.6" :night="night" />
        <XmasLights :night="night" :x1="-17.2" :y1="-11.2" :x2="-2" :y2="-22.6" :sag="0.3" :count="7" :r="0.5" />
        <XmasLights :night="night" :x1="-2" :y1="-22.6" :x2="13.2" :y2="-11.2" :sag="0.3" :count="7" :r="0.5" :seed="3" />
        <XmasLights :night="night" :x1="9.4" :y1="-9.8" :x2="20.8" :y2="-7.8" :sag="0.6" :count="5" :r="0.45" :seed="1" />
        <XmasWreath :x="6" :y="-5.6" :r="1.1" />
      </template>
      <template v-if="festive?.halloween">
        <Pumpkin :x="-15" :y="0" :s="0.9" :night="night" />
        <Pumpkin :x="4" :y="0" :s="0.8" :night="night" />
        <Pumpkin :x="17" :y="0" :s="0.7" :night="night" />
      </template>
      <template v-if="festive?.easter">
        <EasterEggs :x="-15" :y="0" :s="0.9" :night="night" :seed="0" />
        <EasterEggs :x="4" :y="0" :s="0.8" :night="night" :seed="1" />
        <EasterEggs :x="17" :y="0" :s="0.7" :night="night" :seed="2" />
        <EasterBunny :x="-30" :y="0" :s="1.1" :range="8" :night="night" :paused="paused" />
      </template>
      <template v-if="festive?.junina">
        <Bunting :night="night" :x1="-17.2" :y1="-11.2" :x2="-2" :y2="-22.6" :sag="0.3" :count="6" :r="0.5" />
        <Bunting :night="night" :x1="-2" :y1="-22.6" :x2="13.2" :y2="-11.2" :sag="0.3" :count="6" :r="0.5" :seed="3" />
        <Bunting :night="night" :x1="9.4" :y1="-9.8" :x2="20.8" :y2="-7.8" :sag="0.6" :count="4" :r="0.45" :seed="1" />
        <Bonfire :x="31" :y="0" :s="0.9" :night="night" :paused="paused" />
      </template>
      <template v-if="festive?.carnaval">
        <Serpentine :night="night" :x1="-17.2" :y1="-11.2" :x2="-2" :y2="-22.6" :sag="0.3" :count="6" :r="0.5" />
        <Serpentine :night="night" :x1="-2" :y1="-22.6" :x2="13.2" :y2="-11.2" :sag="0.3" :count="6" :r="0.5" :seed="3" />
        <Serpentine :night="night" :x1="9.4" :y1="-9.8" :x2="20.8" :y2="-7.8" :sag="0.6" :count="4" :r="0.45" :seed="1" />
      </template>
    </g>

    <!-- Cerca de madeira rústica acompanhando o terreno -->
    <g class="field-fence" :stroke="fenceColor" stroke-linecap="round" fill="none">
      <polyline :points="fencePosts.map((p) => `${p.x},${p.y - 6.5}`).join(' ')" stroke-width="0.9" />
      <polyline :points="fencePosts.map((p) => `${p.x},${p.y - 3}`).join(' ')" stroke-width="0.8" />
      <line v-for="p in fencePosts" :key="p.x" :x1="p.x" :y1="p.y - 9" :x2="p.x" :y2="p.y + 1" :stroke-width="1.3 * sx" />
    </g>

    <!-- Árvore solitária no topo do campo com balanço de corda e lampião -->
    <g class="field-tree" :transform="`translate(${tree.x} ${tree.y}) scale(${sx * 1.15} 1.15)`">
      <defs>
        <radialGradient :id="`tlamp-${uid}`">
          <stop offset="0" :stop-color="treeLampColor" stop-opacity="0.78" />
          <stop offset="0.55" :stop-color="treeLampColor" stop-opacity="0.22" />
          <stop offset="1" :stop-color="treeLampColor" stop-opacity="0" />
        </radialGradient>
      </defs>

      <!-- Sombra suave sob a árvore de dia -->
      <ellipse v-if="night < 0.6" cx="2" cy="1" rx="28" ry="3.2" fill="#0b1020" :opacity="0.2 * (1 - night)" />

      <!-- Tronco e galhos principais -->
      <path d="M-3.5 0 Q-2.2 -14 -2 -26 L-16 -34 M2 -24 L18 -31 M-2 -26 L2 -38" fill="none" :stroke="treeTrunk" stroke-width="2.4" stroke-linecap="round" />
      <path d="M-4.2 1 Q-2 -12 -1.8 -25 L2.2 -25 Q2.5 -12 4.6 1 Z" :fill="treeTrunk" />

      <!-- Balanço de corda pendurado no galho direito -->
      <g transform="translate(13 -29)">
        <g class="tree-swing" :style="{ '--a': swingAngle }">
          <line x1="-2.2" y1="0" x2="-2.2" y2="20" :stroke="treeTrunk" stroke-width="0.55" />
          <line x1="2.2" y1="0" x2="2.2" y2="20" :stroke="treeTrunk" stroke-width="0.55" />
          <rect x="-4" y="19.5" width="8" height="1.5" rx="0.5" :fill="treeTrunk" />
        </g>
      </g>

      <!-- Lampião pendurado no galho esquerdo (sinaliza Agentes IA) -->
      <g transform="translate(-13 -31)">
        <line x1="0" y1="0" x2="0" y2="5" :stroke="treeTrunk" stroke-width="0.55" />
        <g v-if="treeLampOn" class="tree-lamp" :class="agentState || 'idle'">
          <circle cx="0" cy="6.5" r="16" :fill="`url(#tlamp-${uid})`" />
          <circle cx="0" cy="6.5" r="1.7" :fill="treeLampColor" />
        </g>
        <circle v-else cx="0" cy="6.5" r="1.2" :fill="treeTrunk" />
      </g>

      <!-- Copa da árvore (muda com a estação) -->
      <template v-if="wintry && !snowy">
        <!-- Inverno seco: galhos finos e copa bem rala -->
        <path d="M-16 -34 L-23 -40 M-12 -33 L-16 -43 M18 -31 L24 -38 M12 -29 L16 -40 M0 -36 L-6 -47 M2 -36 L8 -46" fill="none" :stroke="treeTrunk" stroke-width="1" stroke-linecap="round" />
      </template>
      <template v-else>
        <g :fill="treeCanopy">
          <circle cx="-16" cy="-36" r="13" />
          <circle cx="16" cy="-34" r="12.5" />
          <circle cx="0" cy="-42" r="15.5" />
          <circle cx="-9" cy="-46" r="11" />
          <circle cx="10" cy="-44" r="10.5" />
        </g>
        <g :fill="treeCanopyLight" opacity="0.82">
          <circle cx="-11" cy="-42" r="8" />
          <circle cx="8" cy="-44" r="8.5" />
          <circle cx="0" cy="-50" r="8.5" />
        </g>
        <!-- Flores na primavera -->
        <g v-if="season === 'spring'" :opacity="0.92 * (1 - night * 0.55)">
          <circle v-for="([bx, by], bi) in treeBlossoms" :key="bi" :cx="bx" :cy="by" r="1.6" :fill="bi % 2 === 0 ? '#f7b2cb' : '#ffe382'" />
        </g>
        <!-- Neve acumulada na copa no inverno nevado -->
        <g v-if="snowy" fill="#f1f6ff" :opacity="0.88 * (1 - night * 0.42)">
          <path d="M-24 -42 Q-14 -55 -4 -48 Q2 -60 12 -49 Q22 -52 25 -40 Q14 -45 6 -44 Q-4 -48 -14 -43 Z" />
        </g>
      </template>
      <!-- Natal: fios de luzinhas atravessando a copa -->
      <template v-if="festive?.christmas">
        <XmasLights :night="night" :x1="-26" :y1="-36" :x2="26" :y2="-34" :sag="2.6" :count="12" :r="0.75" />
        <XmasLights :night="night" :x1="-18" :y1="-48" :x2="18" :y2="-47" :sag="2" :count="9" :r="0.75" :seed="2" />
      </template>
      <template v-if="festive?.junina">
        <Bunting :night="night" :x1="-26" :y1="-36" :x2="26" :y2="-34" :sag="2.6" :count="10" :r="0.75" />
        <Bunting :night="night" :x1="-18" :y1="-48" :x2="18" :y2="-47" :sag="2" :count="7" :r="0.75" :seed="2" />
      </template>
      <template v-if="festive?.carnaval">
        <Serpentine :night="night" :x1="-26" :y1="-36" :x2="26" :y2="-34" :sag="2.6" :count="10" :r="0.75" />
        <Serpentine :night="night" :x1="-18" :y1="-48" :x2="18" :y2="-47" :sag="2" :count="7" :r="0.75" :seed="2" />
      </template>
    </g>

    <!-- Flores do plano médio -->
    <g v-if="midFlowers.length" :opacity="1 - night * 0.7">
      <circle v-for="(f, i) in midFlowers" :key="i" :cx="f.x" :cy="f.y" :r="f.r" :fill="f.color" :transform="`translate(${f.x} 0) scale(${sx} 1) translate(${-f.x} 0)`" />
    </g>

    <!-- Andorinhas em voo rasante -->
    <g v-if="swallows" :key="swallows.id" class="field-swallows" :ref="(el) => play(el, swallows!, () => (swallows = null))" opacity="0">
      <g :transform="`scale(${sx * (swallows.flip ? -1 : 1)} 1)`" fill="none" stroke="#1e2430" stroke-width="1.2" stroke-linecap="round">
        <g v-for="([dx, dy], i) in [[0, 0], [-14, -6], [-24, 5]]" :key="i" :transform="`translate(${dx} ${dy})`">
          <path class="swallow-flap" :style="{ animationDelay: `-${i * 0.14}s` }" d="M-4.5 -1 Q-2 -3.8 0 0 Q2 -3.8 4.5 -1" />
        </g>
      </g>
    </g>
  </template>

  <!-- ========== FRONT (capim, flores, lebre, sementes de dente-de-leão e vaga-lumes) ========== -->
  <template v-else>
    <!-- Tufos de capim balançando ao vento -->
    <g v-for="(t, i) in tufts" :key="i" :transform="`translate(${t.x} ${t.y}) scale(${sx} 1)`" :fill="t.shade > 0.5 ? grassColors[0] : grassColors[1]">
      <g class="lean" :style="leanStyle">
      <g
        class="sway"
        :style="{
          '--a': `${swayAngle}deg`,
          animationDuration: `${t.sway}s`,
          animationDelay: `-${t.delay}s`,
        }"
      >
        <path
          v-for="(b, k) in t.blades"
          :key="k"
          :d="`M${b.lean * 0.3 - 1.3} 0 Q${b.lean * 0.4} ${-b.h * 0.6} ${b.lean} ${-b.h} Q${b.lean * 0.4 + 0.6} ${-b.h * 0.5} ${b.lean * 0.3 + 1.3} 0 Z`"
        />
      </g>
      </g>
    </g>

    <!-- Flores da frente -->
    <g v-if="frontFlowers.length" :opacity="1 - night * 0.7">
      <circle v-for="(f, i) in frontFlowers" :key="i" :cx="f.x" :cy="f.y" :r="f.r" :fill="f.color" :transform="`translate(${f.x} 0) scale(${sx} 1) translate(${-f.x} 0)`" />
    </g>

    <!-- Lebre saltando no capim -->
    <g v-if="hare" :key="hare.id" class="field-hare" :ref="(el) => play(el, hare!, () => (hare = null))" opacity="0">
      <g :transform="`translate(0 4) scale(${sx * 0.85 * (hare.flip ? -1 : 1)} 0.85)`">
        <g class="hare-hop" :fill="mixHex(colors[2], '#9b7550', 0.75 * (1 - night * 0.65))">
          <ellipse cx="0" cy="-2.4" rx="3.2" ry="1.9" />
          <circle cx="3" cy="-3.8" r="1.25" />
          <path d="M2.8 -4.6 L2.4 -8 L3.2 -8 L3.6 -4.8 Z" />
          <circle cx="-3.2" cy="-2.6" r="0.75" fill="#f4f1ea" />
        </g>
      </g>
    </g>

    <!-- Sementes de dente-de-leão voando ao vento -->
    <g v-if="dandelions.length" class="field-dandelions" :opacity="0.72 * (1 - night * 0.7)">
      <g
        v-for="(s, i) in dandelions"
        :key="`dn-${i}`"
        :transform="`translate(${s.x} ${s.y}) scale(${sx} 1)`"
      >
        <g class="seed-float" :style="{ animationDuration: `${s.dur}s`, animationDelay: `-${s.delay}s` }">
          <line x1="0" y1="0" x2="0" y2="3.2" stroke="#f5f3ea" stroke-width="0.45" />
          <circle cx="0" cy="0" r="1.4" fill="none" stroke="#ffffff" stroke-width="0.45" stroke-dasharray="1 0.8" />
        </g>
      </g>
    </g>

    <!-- Vaga-lumes sobre o campo à noite (escalam com Rede) -->
    <g v-if="fireflies.length" class="field-fireflies">
      <g v-for="(ff, i) in fireflies" :key="`ff-${i}`" :transform="`translate(${ff.x} ${ff.y}) scale(${sx} 1)`">
        <circle
          class="ff-dot"
          cx="0"
          cy="0"
          :r="ff.r"
          fill="#e7ff8c"
          :style="{ animationDuration: `${ff.dur}s`, animationDelay: `-${ff.delay}s` }"
        />
      </g>
    </g>
  </template>
</template>

<style scoped>
/* Rajada: inclina a planta inteira para o lado do vento e volta devagar. */
.lean {
  transform-box: fill-box;
  transform-origin: 50% 100%;
  transition: transform 2.2s ease-in-out;
}
.tree-swing {
  transform-box: fill-box;
  transform-origin: top center;
  animation: swing-move 4.2s ease-in-out infinite alternate;
}
@keyframes swing-move {
  from {
    transform: rotate(calc(var(--a) * -1));
  }
  to {
    transform: rotate(var(--a));
  }
}
.tree-lamp.waiting,
.porch-lamp.waiting {
  animation: field-pulse 1.15s ease-in-out infinite;
}
.steam-puff {
  opacity: 0;
  animation: field-steam 5.4s ease-out infinite;
}
@keyframes field-steam {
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
@keyframes field-pulse {
  50% {
    opacity: 0.28;
  }
}
/* Galope: os 4 quadros de pernas se revezam a cada 0,1 s; o corpo sobe no quadro recolhido. */
.horse-gallop {
  animation: horse-bob 0.4s linear infinite;
}
@keyframes horse-bob {
  0% {
    transform: translateY(-0.6px) rotate(-1deg);
  }
  25% {
    transform: translateY(0) rotate(0.6deg);
  }
  50% {
    transform: translateY(-1.6px) rotate(0deg);
  }
  75% {
    transform: translateY(-0.4px) rotate(-1.4deg);
  }
  100% {
    transform: translateY(-0.6px) rotate(-1deg);
  }
}
/* Sem animação (movimento reduzido) fica só o primeiro quadro. */
.horse-legs {
  visibility: hidden;
  animation: horse-frame 0.4s steps(1, end) infinite;
}
.horse-legs.f0 {
  visibility: visible;
}
.horse-legs.f1 {
  animation-delay: -0.3s;
}
.horse-legs.f2 {
  animation-delay: -0.2s;
}
.horse-legs.f3 {
  animation-delay: -0.1s;
}
@keyframes horse-frame {
  0% {
    visibility: visible;
  }
  25%,
  100% {
    visibility: hidden;
  }
}
.horse-tail {
  transform-box: fill-box;
  transform-origin: 100% 0%;
  animation: horse-tail 0.4s ease-in-out infinite alternate;
}
@keyframes horse-tail {
  to {
    transform: rotate(-8deg);
  }
}
.swallow-flap {
  transform-box: fill-box;
  transform-origin: center;
  animation: sw-flap 0.55s ease-in-out infinite alternate;
}
@keyframes sw-flap {
  from {
    transform: scaleY(0.65);
  }
  to {
    transform: scaleY(1.25);
  }
}
.sway {
  animation: field-sway ease-in-out infinite alternate;
}
@keyframes field-sway {
  from {
    transform: rotate(calc(var(--a) * -0.4));
  }
  to {
    transform: rotate(var(--a));
  }
}
.hare-hop {
  animation: fhare-hop 0.52s ease-out infinite;
}
@keyframes fhare-hop {
  0%,
  100% {
    transform: translateY(0);
  }
  45% {
    transform: translateY(-3.2px);
  }
}
.seed-float {
  animation: seed-drift 10s ease-in-out infinite;
}
@keyframes seed-drift {
  0% {
    transform: translate(0, 0);
    opacity: 0;
  }
  15%,
  85% {
    opacity: 0.9;
  }
  100% {
    transform: translate(90px, -24px);
    opacity: 0;
  }
}
.ff-dot {
  animation: fff-glow 4s ease-in-out infinite;
}
@keyframes fff-glow {
  0%,
  100% {
    opacity: 0.1;
    transform: translate(0, 0);
  }
  50% {
    opacity: 0.95;
    transform: translate(4px, -6px);
  }
}
@media (prefers-reduced-motion: reduce) {
  .windpump-wheel,
  .tree-swing,
  .tree-lamp,
  .porch-lamp,
  .steam-puff,
  .horse-gallop,
  .horse-legs,
  .horse-tail,
  .swallow-flap,
  .sway,
  .hare-hop,
  .seed-float,
  .ff-dot {
    animation: none;
  }
}
:root.deskweb-reduce-motion .windpump-wheel,
:root.deskweb-reduce-motion .tree-swing,
:root.deskweb-reduce-motion .tree-lamp,
:root.deskweb-reduce-motion .porch-lamp,
:root.deskweb-reduce-motion .steam-puff,
:root.deskweb-reduce-motion .horse-gallop,
:root.deskweb-reduce-motion .horse-legs,
:root.deskweb-reduce-motion .horse-tail,
:root.deskweb-reduce-motion .swallow-flap,
:root.deskweb-reduce-motion .sway,
:root.deskweb-reduce-motion .hare-hop,
:root.deskweb-reduce-motion .seed-float,
:root.deskweb-reduce-motion .ff-dot {
  animation: none;
}
</style>
