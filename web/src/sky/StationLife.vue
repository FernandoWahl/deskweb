<script setup lang="ts">
// Estação Central — mapa urbano ferroviário em 3 níveis de trilhos (SVG 1440×340):
// `back`:  janelas dos prédios (CPU), viaduto alto de alta velocidade e Trem-Bala (Shinkansen).
// `mid`:   Grande Estação Central arqueada com relógio, semáforos, Metrô que para na plataforma,
//          Trem de Natal iluminado e Trem de Manutenção.
// `front`: linha térrea com dormentes, Torre de Controle, árvores sazonais, Trem de Carga colorido,
//          Maria-Fumaça histórica e Passagem de Nível com cancelas que abaixam e sinaleiro piscando!
import { computed, ref, watch } from 'vue'
import type { RareEventTrigger } from './debug'
import {
  STATION_BULLET_Y,
  STATION_CROSSING_X,
  STATION_FREIGHT_Y,
  STATION_HUB_X,
  STATION_METRO_Y,
  makeStation,
} from './landscapes'
import { litByCpu, type CityAgentState, type Moments, type Season } from './life'
import { useRecurring } from './recurring'
import { mixHex } from './scene'
import MusicNotes from './MusicNotes.vue'
import type { Festive } from './holidays'
import XmasLights from './XmasLights.vue'
import Bunting from './Bunting.vue'
import Serpentine from './Serpentine.vue'
import XmasWreath from './XmasWreath.vue'
import { musicSpots } from './music'

const props = defineProps<{
  part: 'back' | 'mid' | 'front'
  colors: readonly [string, string, string]
  night: number
  moments: Moments
  season: Season
  wind: number
  snowy: boolean
  width: number
  paused: boolean
  often?: boolean
  cpu?: number | null
  traffic?: number
  agentState?: CityAgentState
  rareEvent?: RareEventTrigger | null
  /** Música tocando no Mac: notas saem da casa. */
  music?: boolean
  /** Datas comemorativas (enfeites de Natal na temporada, brilho dos fogos no Réveillon). */
  festive?: Festive
  bulletSignal?: number
  metroSignal?: number
  freightSignal?: number
}>()

const sx = computed(() => 1440 / Math.max(1, props.width))
const uid = Math.random().toString(36).slice(2, 8)
const dark = computed(() => Math.min(1, props.night * 1.4))
const wintry = computed(() => props.snowy || props.season === 'winter')
const between = (min: number, max: number) => min + Math.random() * (max - min)

const cpuLoad = computed(() => Math.min(1, Math.max(0, (props.cpu ?? 35) / 100)))
const trafficLevel = computed(() => Math.min(1, Math.max(0, props.traffic ?? 0.3)))

// ——— Animação de trens via Web Animations API ———
interface RailFrame {
  x: number
  y: number
  offset?: number
  easing?: string
}
interface RailRun {
  id: number
  kind: 'bullet' | 'metro' | 'christmas' | 'maint' | 'freight' | 'steam'
  frames: RailFrame[]
  duration: number
  flip: boolean
}

const played = new WeakSet<Element>()
function play(el: unknown, run: RailRun, done: () => void) {
  if (!(el instanceof Element) || played.has(el)) return
  played.add(el)
  const last = run.frames.length - 1
  const frames = run.frames.map((p, i) => ({
    transform: `translate(${p.x}px, ${p.y}px)`,
    opacity: i === 0 || i === last ? 0 : 1,
    offset: p.offset ?? i / last,
    ...(p.easing ? { easing: p.easing } : {}),
  }))
  const anim = el.animate(frames, { duration: run.duration * 1000, easing: 'linear', fill: 'forwards' })
  anim.onfinish = done
}

function straightRun(kind: RailRun['kind'], y: number, duration: number, pad = 260, forceDir?: 1 | -1): Omit<RailRun, 'id'> {
  const toRight = forceDir ? forceDir === 1 : Math.random() < 0.5
  const [from, to] = toRight ? [-pad, 1440 + pad] : [1440 + pad, -pad]
  return {
    kind,
    frames: [
      { x: from, y, offset: 0 },
      { x: from + (toRight ? 20 : -20), y, offset: 0.02 },
      { x: to - (toRight ? 20 : -20), y, offset: 0.98 },
      { x: to, y, offset: 1 },
    ],
    duration,
    flip: !toRight,
  }
}

function metroStopRun(kind: 'metro' | 'christmas', carsCount: number): Omit<RailRun, 'id'> {
  const toRight = Math.random() < 0.5
  const dir = toRight ? 1 : -1
  const pad = 340
  const [from, to] = toRight ? [-pad, 1440 + pad] : [1440 + pad, -pad]
  const rear = -(carsCount - 1) * 26
  const centerOffset = -(rear + 24) / 2
  const stopX = STATION_HUB_X + dir * centerOffset * sx.value
  const brakeDist = 190
  const span = Math.abs(to - from)
  const hold = 0.16
  const move = 0.96 - hold
  const fracBefore = Math.abs(stopX - from) / span
  const tArrive = 0.02 + move * fracBefore
  const tApproach = Math.max(0.05, tArrive - (move * (brakeDist * 1.4)) / span)
  const tDepart = tArrive + hold
  const tCruise = Math.min(0.95, tDepart + (move * (brakeDist * 1.4)) / span)

  return {
    kind,
    frames: [
      { x: from, y: STATION_METRO_Y, offset: 0 },
      { x: from + dir * 20, y: STATION_METRO_Y, offset: 0.02, easing: 'linear' },
      { x: stopX - dir * brakeDist, y: STATION_METRO_Y, offset: Number(tApproach.toFixed(4)), easing: 'cubic-bezier(0.15, 0.6, 0.35, 1)' },
      { x: stopX, y: STATION_METRO_Y, offset: Number(tArrive.toFixed(4)), easing: 'linear' },
      { x: stopX, y: STATION_METRO_Y, offset: Number(tDepart.toFixed(4)), easing: 'cubic-bezier(0.55, 0, 0.85, 0.45)' },
      { x: stopX + dir * brakeDist, y: STATION_METRO_Y, offset: Number(tCruise.toFixed(4)), easing: 'linear' },
      { x: to - dir * 20, y: STATION_METRO_Y, offset: 0.98 },
      { x: to, y: STATION_METRO_Y, offset: 1 },
    ],
    duration: props.agentState === 'working' ? 21 : 26,
    flip: !toRight,
  }
}

// ——— Nível 1 (back): Prédios + Viaduto Alto + Trem-Bala ———
const stationData = makeStation()
const backWindows = computed(() =>
  stationData.windows.filter((w) => (props.cpu == null ? w.lit : litByCpu(w.rank, props.cpu)) || w.period > 0),
)
const windowsOpacity = computed(() => Math.min(1, props.night * 1.6))
/** Prédios do fundo de onde saem notas quando toca música. */
const musicWindows = musicSpots(stationData.windows, 3)

const bullet = ref<RailRun | null>(null)
let runId = 0
const bulletCars = [0, -28, -56, -84, -112, -140, -168, -196, -224]
const spawnBullet = () => {
  if (!bullet.value) bullet.value = { ...straightRun('bullet', STATION_BULLET_Y, 9.5, 340), id: ++runId }
}
useRecurring(
  () => props.part === 'back' && !props.paused,
  (first) => {
    if (props.often) return between(4, 8)
    const cpuFactor = 1.3 - cpuLoad.value * 0.72
    return (first ? between(5, 12) : between(18, 42)) * cpuFactor
  },
  spawnBullet,
)

// ——— Nível 2 (mid): Estação Central + Metrô / Natal / Manutenção ———
const expressMetro = computed(() => props.agentState === 'working')
const metroCars = computed(() =>
  expressMetro.value ? [0, -26, -52, -78, -104, -130, -156, -182] : [0, -26, -52, -78, -104, -130],
)
const metro = ref<RailRun | null>(null)
const spawnMetro = (kind: 'metro' | 'christmas' | 'maint' = 'metro') => {
  if (kind === 'maint') {
    metro.value = { ...straightRun('maint', STATION_METRO_Y, 20, 260), id: ++runId }
  } else {
    metro.value = { ...metroStopRun(kind, metroCars.value.length), id: ++runId }
  }
}
useRecurring(
  () => props.part === 'mid' && !props.paused,
  (first) => {
    if (props.often) return between(4, 8)
    const boost = expressMetro.value ? 0.55 : 1.3 - trafficLevel.value * 0.6
    return (first ? between(4, 10) : between(18, 40)) * boost
  },
  () => {
    if (!metro.value) {
      // No inverno ou na temporada de Natal (no Brasil é verão), à noite: chance do Trem de Natal iluminado passar!
      const xmas = (wintry.value || props.festive?.christmas === true) && props.night > 0.45 && Math.random() < (props.festive?.christmas ? 0.45 : 0.25)
      spawnMetro(xmas ? 'christmas' : 'metro')
    }
  },
)

// ——— Nível 3 (front): Linha Térrea + Trem de Carga / Maria-Fumaça + Passagem de Nível ———
const freight = ref<RailRun | null>(null)
const steamCars = [-60, -94, -128, -162, -196, -230]
const spawnFreight = (kind: 'freight' | 'steam' = 'freight') => {
  const dur = kind === 'steam' ? 34 : 36
  const pad = kind === 'steam' ? 440 : 480
  freight.value = { ...straightRun(kind, STATION_FREIGHT_Y, dur, pad), id: ++runId }
}
useRecurring(
  () => props.part === 'front' && !props.paused,
  (first) => {
    if (props.often) return between(5, 10)
    const factor = 1.35 - trafficLevel.value * 0.65
    return (first ? between(8, 20) : between(26, 56)) * factor
  },
  () => {
    if (!freight.value) {
      spawnFreight(Math.random() < 0.14 ? 'steam' : 'freight')
    }
  },
)
const crossingActive = computed(() => freight.value !== null)

// Cliques interativos e triggers manuais do menu de debug
watch(
  () => props.bulletSignal,
  (sig, prev) => {
    if (props.part === 'back' && sig && sig !== prev && !props.paused) spawnBullet()
  },
)
watch(
  () => props.metroSignal,
  (sig, prev) => {
    if (props.part === 'mid' && sig && sig !== prev && !props.paused && !metro.value) spawnMetro('metro')
  },
)
watch(
  () => props.freightSignal,
  (sig, prev) => {
    if (props.part === 'front' && sig && sig !== prev && !props.paused && !freight.value) spawnFreight('freight')
  },
)
watch(
  () => props.rareEvent?.seq,
  () => {
    const kind = props.rareEvent?.kind
    if (!kind) return
    if (kind === 'bullet' && props.part === 'back') bullet.value = { ...straightRun('bullet', STATION_BULLET_Y, 9.5, 340), id: ++runId }
    else if (kind === 'metro' && props.part === 'mid') spawnMetro('metro')
    else if (kind === 'christmastrain' && props.part === 'mid') spawnMetro('christmas')
    else if (kind === 'mainttrain' && props.part === 'mid') spawnMetro('maint')
    else if (kind === 'freight' && props.part === 'front') spawnFreight('freight')
    else if (kind === 'steamloco' && props.part === 'front') spawnFreight('steam')
  },
)

// ——— Cores e geometria da arquitetura ferroviária ———
const viaductColor = computed(() => mixHex(props.colors[1], props.colors[0], 0.45))
const stationSteel = computed(() => mixHex(props.colors[1], '#39465c', 0.45 * (1 - props.night * 0.55)))
const stationGlass = computed(() =>
  props.night > 0.25 ? '#ffe39a' : mixHex(props.colors[0], '#b8d7f0', 0.55),
)
const signalColor = computed(() => {
  if (props.agentState === 'waiting') return '#ffb340'
  if (metro.value) return '#ff5959'
  return '#42d989'
})
const stationBoardColor = computed(() => {
  if (props.agentState === 'waiting') return '#ffb340'
  if (props.agentState === 'working') return '#ffe294'
  return props.night > 0.2 ? '#a8d8ff' : '#cbdcf0'
})

const bulletPillars = Array.from({ length: 18 }, (_, i) => 40 + i * 80)
const metroPillars = Array.from({ length: 22 }, (_, i) => 32 + i * 66)
const sleepers = Array.from({ length: 90 }, (_, i) => i * 16)

// Vagões variados do trem de carga (10 vagões coloridos que escurecem sutilmente à noite)
const freightCars = computed(() => {
  const dim = props.night * 0.5
  const c = (hex: string) => mixHex(hex, props.colors[2], dim)
  return [
    { kind: 'container' as const, x: -34, color: c('#d94b3d') },
    { kind: 'container' as const, x: -66, color: c('#e5b43c') },
    { kind: 'container' as const, x: -98, color: c('#2f94a8') },
    { kind: 'tanker' as const, x: -130, color: c('#aeb8c4') },
    { kind: 'container' as const, x: -162, color: c('#4b9c5e') },
    { kind: 'logs' as const, x: -194, color: c('#8c5b37') },
    { kind: 'tanker' as const, x: -226, color: c('#6e7b8a') },
    { kind: 'container' as const, x: -258, color: c('#e07b39') },
    { kind: 'container' as const, x: -290, color: c('#3d6fc9') },
    { kind: 'caboose' as const, x: -322, color: c('#c23b32') },
  ]
})

// Árvores sazonais perto da estação e da torre de controle
const trees = [110, 148, 345, 410, 1215, 1265, 1340].map((x, i) => ({ x, scale: 0.9 + (i % 3) * 0.14, variant: i % 3 }))
const AUTUMN_PALETTE = ['#d17b36', '#b85335', '#dba03c']
function treeColor(variant: number): string {
  const base =
    props.season === 'spring'
      ? '#5da866'
      : props.season === 'summer'
        ? '#458a53'
        : props.season === 'autumn'
          ? AUTUMN_PALETTE[variant % 3]!
          : '#607080'
  return mixHex(props.colors[2], base, 0.62 * (1 - props.night * 0.62))
}
const controlTowerColor = computed(() => mixHex(props.colors[2], '#5a4a42', 0.58 * (1 - props.night * 0.7)))
</script>

<template>
  <!-- ========== BACK (Janelas dos prédios + Viaduto Alto + Trem-Bala) ========== -->
  <template v-if="part === 'back'">
    <!-- Música tocando no Mac: notas saindo da janela mais alta de alguns prédios -->
    <template v-if="music">
      <MusicNotes v-for="(spot, i) in musicWindows" :key="`mn-${i}`" :night="night" :x="spot.x" :y="spot.y" :sx="sx" :scale="1.6" :dir="i % 2 ? -1 : 1" :seed="i + 8" />
    </template>
    <!-- Janelas acesas dos prédios de fundo (reagem à CPU) -->
    <g v-if="windowsOpacity > 0" class="station-back-windows" :opacity="windowsOpacity * 0.65">
      <rect
        v-for="(w, i) in backWindows"
        :key="i"
        :x="w.x"
        :y="w.y"
        :width="w.width"
        :height="w.height"
        :fill="w.tone === 'warm' ? '#ffd98a' : w.tone === 'soft' ? '#fff3d4' : '#cfe3ff'"
        fill-opacity="0.82"
      />
    </g>

    <!-- Viaduto alto de alta velocidade -->
    <g class="bullet-viaduct">
      <rect v-for="px in bulletPillars" :key="px" :x="px - 1.3 * sx" :y="STATION_BULLET_Y + 2" :width="2.6 * sx" height="62" :fill="viaductColor" opacity="0.85" />
      <rect x="0" :y="STATION_BULLET_Y" width="1440" height="3" :fill="viaductColor" />
      <line x1="0" :y1="STATION_BULLET_Y - 12" x2="1440" :y2="STATION_BULLET_Y - 12" :stroke="viaductColor" stroke-width="0.45" opacity="0.55" />
      <line v-for="px in bulletPillars.filter((_, i) => i % 2 === 0)" :key="`cp-${px}`" :x1="px" :y1="STATION_BULLET_Y" :x2="px" :y2="STATION_BULLET_Y - 13" :stroke="viaductColor" stroke-width="0.65" opacity="0.7" />
    </g>

    <!-- Trem-Bala (Shinkansen) passando em alta velocidade -->
    <g v-if="bullet" :key="bullet.id" class="bullet-train" :ref="(el) => play(el, bullet!, () => (bullet = null))" opacity="0">
      <g :transform="`scale(${sx * (bullet.flip ? -1 : 1)} 1)`">
        <!-- Farol frontal -->
        <path v-if="night > 0.25" d="M27 -2.4 L68 -5.5 L68 0.5 Z" fill="#fff7d6" :fill-opacity="dark * 0.45" />
        <!-- 9 vagões aerodinâmicos -->
        <g v-for="(dx, k) in bulletCars" :key="k" :transform="`translate(${dx} -0.5)`">
          <path v-if="k === 0" d="M0 0 L0 -5.6 L16 -5.6 Q24 -5.6 28 -1.2 L28 0 Z" :fill="mixHex('#f0f4fa', colors[1], night * 0.35)" />
          <path v-else-if="k === bulletCars.length - 1" d="M27 0 L27 -5.6 L11 -5.6 Q3 -5.6 -1 -1.2 L-1 0 Z" :fill="mixHex('#f0f4fa', colors[1], night * 0.35)" />
          <rect v-else x="0" y="-5.6" width="27" height="5.6" rx="0.8" :fill="mixHex('#f0f4fa', colors[1], night * 0.35)" />
          <!-- Faixa azul clássica do Shinkansen -->
          <rect x="1" y="-2.2" :width="k === 0 ? 23 : 25" height="1" fill="#2c7be5" :opacity="1 - night * 0.25" />
          <!-- Janelinhas iluminadas -->
          <rect
            v-for="wx in [3, 8, 13, 18]"
            :key="wx"
            :x="wx"
            y="-4.5"
            width="3.2"
            height="1.6"
            rx="0.3"
            :fill="night > 0.22 ? '#ffe59e' : '#3a5478'"
          />
        </g>
      </g>
    </g>
  </template>

  <!-- ========== MID (Grande Estação Central + Metrô / Natal / Manutenção) ========== -->
  <template v-else-if="part === 'mid'">
    <!-- Viaduto e trilhos da linha do metrô -->
    <g class="metro-viaduct">
      <rect v-for="px in metroPillars" :key="px" :x="px - 1.2 * sx" :y="STATION_METRO_Y + 2" :width="2.4 * sx" height="22" :fill="stationSteel" opacity="0.85" />
      <rect x="0" :y="STATION_METRO_Y" width="1440" height="2.8" :fill="stationSteel" />
      <rect x="0" :y="STATION_METRO_Y" width="1440" height="0.7" fill="#ffffff" :fill-opacity="0.12 * (1 - night * 0.5)" />
    </g>

    <!-- Grande Estação Central (plano traseiro: hall de vidro iluminado, relógio, passageiros e semáforos) -->
    <g class="central-station-back" :transform="`translate(${STATION_HUB_X} ${STATION_METRO_Y}) scale(${sx} 1)`">
      <defs>
        <linearGradient :id="`st-hall-${uid}`" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stop-color="#ffe7a3" stop-opacity="0.58" />
          <stop offset="1" stop-color="#ffe7a3" stop-opacity="0.12" />
        </linearGradient>
      </defs>

      <!-- Cobertura arqueada de vidro traseira -->
      <path d="M-128 0 L-128 -26 Q0 -52 128 -26 L128 0 Z" :fill="stationGlass" :fill-opacity="night > 0.25 ? 0.28 + dark * 0.22 : 0.26" />
      <path v-if="night > 0.2" d="M-124 0 L-124 -24 Q0 -48 124 -24 L124 0 Z" :fill="`url(#st-hall-${uid})`" :opacity="Math.min(1, (night - 0.2) * 1.5)" />

      <!-- Treliças verticais do hall de vidro -->
      <g :stroke="stationSteel" stroke-width="0.75" opacity="0.7">
        <line v-for="gx in [-96, -64, -32, 0, 32, 64, 96]" :key="gx" :x1="gx" y1="0" :x2="gx" :y2="-36 + Math.abs(gx) * 0.08" />
      </g>

      <!-- Plataforma e passageiros esperando o metrô -->
      <rect x="-126" y="-2" width="252" height="3.2" rx="0.6" :fill="stationSteel" />
      <g :fill="night > 0.45 ? colors[2] : mixHex(colors[2], '#111827', 0.5)" opacity="0.88">
        <g v-for="px in [-86, -54, -22, 18, 48, 82]" :key="px" :transform="`translate(${px} -2)`">
          <rect x="-0.85" y="-4.4" width="1.7" height="4.4" rx="0.4" />
          <circle cy="-5.4" r="0.9" />
        </g>
      </g>

      <!-- Semáforos ferroviários nas duas pontas da estação -->
      <g v-for="sxPos in [-138, 138]" :key="sxPos" :transform="`translate(${sxPos} 0)`">
        <rect x="-0.8" y="-17" width="1.6" height="17" :fill="stationSteel" />
        <rect x="-2.4" y="-21" width="4.8" height="8" rx="1.2" :fill="colors[2]" />
        <circle
          class="rail-signal"
          :class="agentState || 'idle'"
          cx="0"
          cy="-17"
          r="1.5"
          :fill="signalColor"
        />
      </g>
    </g>

    <!-- Metrô Urbano / Trem de Natal / Trem de Manutenção -->
    <g v-if="metro" :key="metro.id" class="metro-train" :class="`kind-${metro.kind}`" :ref="(el) => play(el, metro!, () => (metro = null))" opacity="0">
      <g :transform="`scale(${sx * (metro.flip ? -1 : 1)} 1)`">
        <!-- Farol frontal -->
        <path v-if="night > 0.25" d="M24 -3.8 L56 -7 L56 -0.6 Z" fill="#fff6d4" :fill-opacity="dark * 0.55" />

        <!-- Trem de manutenção amarelo com giroflex e 3 vagões de serviço -->
        <template v-if="metro.kind === 'maint'">
          <rect x="-86" y="-4.6" width="26" height="4.2" rx="0.5" fill="#d19c22" />
          <rect x="-57" y="-5.4" width="26" height="5" rx="0.5" fill="#c7921e" />
          <rect x="-52" y="-8.4" width="12" height="3.2" rx="0.5" fill="#e6b635" />
          <rect x="-28" y="-5" width="26" height="4.6" rx="0.6" fill="#d9a426" />
          <rect x="0" y="-7.5" width="22" height="7" rx="1" fill="#eab52e" />
          <rect x="13" y="-6.2" width="6.5" height="3" rx="0.4" :fill="night > 0.25 ? '#fff2b2' : '#2a3b4f'" />
          <circle class="maint-beacon" cx="10" cy="-8.6" r="1.6" fill="#ff7b24" />
        </template>

        <!-- Metrô ou Trem de Natal iluminado -->
        <template v-else>
          <g v-for="(dx, k) in metroCars" :key="k" :transform="`translate(${dx} -0.5)`">
            <rect v-if="k > 0" x="23.5" y="-6" width="2.8" height="5" :fill="colors[2]" />
            <path
              v-if="k === 0"
              d="M0 0 L0 -7.2 L20 -7.2 Q23.8 -7.2 24.8 -2.8 L24.8 0 Z"
              :fill="metro.kind === 'christmas' ? '#b82929' : mixHex('#dce6f5', colors[2], night * 0.42)"
            />
            <rect
              v-else
              x="0"
              y="-7.2"
              width="23.8"
              height="7.2"
              rx="1"
              :fill="metro.kind === 'christmas' ? '#b82929' : mixHex('#dce6f5', colors[2], night * 0.42)"
            />
            <!-- Faixa colorida do metrô (vermelha/laranja ou dourada no expresso) -->
            <rect
              x="1"
              y="-2.4"
              width="21.8"
              height="1.2"
              :fill="metro.kind === 'christmas' ? '#f5d24c' : expressMetro ? '#ff9f38' : '#e04f3e'"
            />
            <!-- Janelas iluminadas -->
            <rect
              v-for="wx in [2.5, 7.6, 12.7, 17.8]"
              :key="wx"
              :x="wx"
              y="-5.8"
              width="3.6"
              height="2.4"
              rx="0.4"
              :fill="night > 0.22 || metro.kind === 'christmas' ? '#ffe39a' : '#324863'"
            />
            <!-- Luzinhas coloridas de Natal no teto -->
            <g v-if="metro.kind === 'christmas'" class="xmas-lights">
              <circle v-for="(lx, li) in [3, 8, 13, 18, 22]" :key="li" :cx="lx" cy="-7.6" r="0.9" :fill="['#ff4d4d', '#ffe04d', '#4ce08a', '#5cb8ff', '#ff70c8'][li]" />
            </g>
          </g>
        </template>
      </g>
    </g>

    <!-- Grande Estação Central (plano frontal: arco de aço, relógio na fachada, neve no inverno e letreiro) -->
    <g class="central-station-front" :transform="`translate(${STATION_HUB_X} ${STATION_METRO_Y}) scale(${sx} 1)`">
      <!-- Arcos frontais de sustentação -->
      <path d="M-130 -25 Q0 -52 130 -25" fill="none" :stroke="stationSteel" stroke-width="3.2" />
      <path v-if="wintry" d="M-128 -26.5 Q0 -53.5 128 -26.5" fill="none" stroke="#f0f6ff" stroke-width="1.8" :opacity="0.9 * (1 - night * 0.4)" />
      <!-- Colunas frontais -->
      <rect v-for="cx in [-126, -64, 64, 126]" :key="cx" :x="cx - 1.1" y="-27" width="2.2" height="27" :fill="stationSteel" />
      <!-- Frontão central com relógio da estação -->
      <path d="M-22 -34 Q0 -48 22 -34 L18 -26 L-18 -26 Z" :fill="stationSteel" />
      <circle cx="0" cy="-35" r="5.2" :fill="night > 0.22 ? '#fff4cf' : '#edf2fa'" :stroke="colors[2]" stroke-width="0.9" />
      <!-- Natal: guirlanda em volta do relógio e luzinhas pelo arco de aço -->
      <template v-if="festive?.christmas">
        <XmasWreath :x="0" :y="-35" :r="6.6" />
        <XmasLights :night="night" :x1="-130" :y1="-23" :x2="130" :y2="-23" :sag="-13.5" :count="28" :r="1" />
      </template>
      <template v-if="festive?.junina">
        <Bunting :night="night" :x1="-130" :y1="-23" :x2="130" :y2="-23" :sag="-13.5" :count="22" :r="1" />
      </template>
      <template v-if="festive?.carnaval">
        <Bunting :night="night" :x1="-130" :y1="-23" :x2="130" :y2="-23" :sag="-13.5" :count="22" :r="1" :seed="2" />
        <Serpentine :night="night" :x1="-130" :y1="-19" :x2="130" :y2="-19" :sag="-13.5" :count="16" :r="1" />
      </template>
      <line x1="0" y1="-35" x2="0" y2="-38.2" stroke="#1e2430" stroke-width="0.8" stroke-linecap="round" />
      <line x1="0" y1="-35" x2="2.6" y2="-34" stroke="#1e2430" stroke-width="0.7" stroke-linecap="round" />
      <!-- Letreiro luminoso da estação -->
      <rect x="-15" y="-27.5" width="30" height="2.6" rx="0.6" :fill="colors[2]" />
      <rect
        class="station-board"
        :class="agentState || 'idle'"
        x="-12.5"
        y="-26.7"
        width="25"
        height="1.1"
        rx="0.4"
        :fill="stationBoardColor"
      />
    </g>
  </template>

  <!-- ========== FRONT (Linha Térrea + Torre de Controle + Árvores + Trem de Carga / Maria-Fumaça + Passagem de Nível) ========== -->
  <template v-else>
    <!-- Torre de Controle Ferroviária (à esquerda) -->
    <g class="control-tower" :transform="`translate(242 224) scale(${sx} 1)`">
      <rect x="-11" y="-22" width="22" height="22" :fill="controlTowerColor" />
      <rect x="-14" y="-34" width="28" height="12" rx="1" :fill="mixHex(controlTowerColor, '#2d2622', 0.25)" />
      <!-- Janela panorâmica do operador -->
      <rect x="-11.5" y="-31.5" width="23" height="5.5" rx="0.5" :fill="night > 0.22 || agentState === 'working' ? '#ffe39a' : '#8fb5d4'" :opacity="night > 0.22 ? 0.95 : 0.7" />
      <line x1="-4" y1="-31.5" x2="-4" y2="-26" :stroke="controlTowerColor" stroke-width="0.7" />
      <line x1="4" y1="-31.5" x2="4" y2="-26" :stroke="controlTowerColor" stroke-width="0.7" />
      <!-- Telhado + neve + antena -->
      <path d="M-16 -34 L0 -40 L16 -34 Z" :fill="colors[2]" />
      <path v-if="wintry" d="M-15.5 -34.2 L0 -40 L15.5 -34.2 L13 -34.2 L0 -38.6 L-13 -34.2 Z" fill="#f0f6ff" :opacity="0.9 * (1 - night * 0.4)" />
      <line x1="0" y1="-40" x2="0" y2="-48" :stroke="colors[2]" stroke-width="0.8" />
      <circle cx="0" cy="-48.5" r="1.2" :fill="agentState === 'waiting' ? '#ffb340' : '#ff5e5e'" />
    </g>

    <!-- Árvores sazonais perto dos trilhos -->
    <g v-for="(tr, ti) in trees" :key="`str-${ti}`" class="station-tree" :transform="`translate(${tr.x} 222) scale(${sx * tr.scale} ${tr.scale})`">
      <rect x="-1" y="-9" width="2" height="9" :fill="mixHex(colors[2], '#3b2b20', 0.45)" />
      <circle cx="0" cy="-14" r="6.5" :fill="treeColor(tr.variant)" />
      <circle cx="-4" cy="-12" r="4.5" :fill="treeColor((tr.variant + 1) % 3)" />
      <circle cx="4.2" cy="-12" r="4.4" :fill="treeColor((tr.variant + 2) % 3)" />
      <path v-if="wintry" d="M-6.5 -15 Q0 -21.5 6.5 -15 Q0 -16.8 -6.5 -15 Z" fill="#f0f6ff" :opacity="0.88 * (1 - night * 0.4)" />
    </g>

    <!-- Lastro, dormentes e trilhos da linha térrea -->
    <g class="ground-track">
      <rect x="0" :y="STATION_FREIGHT_Y - 1" width="1440" height="7" :fill="mixHex(colors[2], '#2b2420', 0.5)" />
      <rect v-for="sl in sleepers" :key="sl" :x="sl" :y="STATION_FREIGHT_Y" :width="5 * sx" height="5" :fill="mixHex(colors[2], '#4a3525', 0.55)" opacity="0.8" />
      <rect x="0" :y="STATION_FREIGHT_Y - 0.5" width="1440" height="1.3" fill="#c8d4e3" :fill-opacity="0.38 * (1 - night * 0.4)" />
      <rect x="0" :y="STATION_FREIGHT_Y + 3.2" width="1440" height="1.3" fill="#c8d4e3" :fill-opacity="0.32 * (1 - night * 0.4)" />
    </g>

    <!-- Trem de Carga colorido OU Maria-Fumaça histórica -->
    <g v-if="freight" :key="freight.id" class="freight-train" :class="`kind-${freight.kind}`" :ref="(el) => play(el, freight!, () => (freight = null))" opacity="0">
      <g :transform="`scale(${sx * (freight.flip ? -1 : 1)} 1)`">
        <!-- Farol frontal -->
        <path v-if="night > 0.22" d="M29 -6.5 L78 -11 L78 -1.5 Z" fill="#fff4cc" :fill-opacity="dark * 0.55" />

        <!-- Maria-Fumaça histórica com vapor -->
        <template v-if="freight.kind === 'steam'">
          <!-- Nuvens de vapor saindo da chaminé -->
          <g transform="translate(22 -16)">
            <circle
              v-for="k in 5"
              :key="k"
              class="steam-cloud"
              :r="2.4 + k * 1.1"
              fill="#eef3fa"
              :style="{ animationDelay: `-${k * 0.55}s` }"
            />
          </g>
          <!-- Locomotiva a vapor -->
          <rect x="0" y="-12.5" width="26" height="8.5" rx="1.5" fill="#1e222a" />
          <rect x="-4" y="-15.5" width="11" height="11.5" rx="1" fill="#232833" />
          <rect x="-2" y="-13.5" width="5.5" height="4" rx="0.5" fill="#ffe294" />
          <rect x="20" y="-16.5" width="3.5" height="5" fill="#181c22" />
          <path d="M26 -4 L31 -1 L26 -1 Z" fill="#b84232" />
          <circle v-for="wx in [2, 9, 16, 22]" :key="wx" :cx="wx" cy="-2.2" r="2.2" fill="#b84232" stroke="#e0c26b" stroke-width="0.6" />
          <!-- Tender + 6 vagões vintage de madeira -->
          <rect x="-26" y="-10" width="19" height="6.5" rx="0.8" fill="#262a33" />
          <g v-for="(dx, vi) in steamCars" :key="vi" :transform="`translate(${dx} 0)`">
            <rect x="0" y="-13" width="30" height="9.5" rx="1" :fill="mixHex('#7d4628', colors[2], night * 0.45)" />
            <rect x="-1" y="-14.2" width="32" height="1.8" rx="0.6" fill="#2b2623" />
            <rect v-for="wx in [3, 9.5, 16, 22.5]" :key="wx" :x="wx" y="-10.8" width="4.2" height="3.8" rx="0.4" fill="#ffe39a" />
            <circle cx="6" cy="-2" r="1.8" fill="#1f232a" />
            <circle cx="24" cy="-2" r="1.8" fill="#1f232a" />
          </g>
        </template>

        <!-- Trem de Carga moderno colorido -->
        <template v-else>
          <!-- Locomotiva diesel colorida -->
          <rect x="-2" y="-13.5" width="30" height="10" rx="1.4" :fill="mixHex('#d94536', colors[2], night * 0.4)" />
          <rect x="-2" y="-6.2" width="30" height="2" :fill="mixHex('#f2c037', colors[2], night * 0.35)" />
          <rect x="17" y="-11.5" width="8" height="4" rx="0.6" :fill="night > 0.22 ? '#ffe49e' : '#304760'" />
          <circle cx="4" cy="-2" r="2" fill="#1c2028" />
          <circle cx="11" cy="-2" r="2" fill="#1c2028" />
          <circle cx="22" cy="-2" r="2" fill="#1c2028" />

          <!-- Vagões variados -->
          <g v-for="(car, ci) in freightCars" :key="ci" :transform="`translate(${car.x} 0)`">
            <!-- Engate e base do vagão -->
            <rect x="28" y="-4.6" width="4.5" height="1.4" fill="#1b1f26" />
            <rect x="0" y="-4.8" width="28.5" height="2.2" fill="#232833" />
            <circle cx="5.5" cy="-1.8" r="1.8" fill="#1a1e26" />
            <circle cx="23" cy="-1.8" r="1.8" fill="#1a1e26" />

            <!-- Contêiner colorido -->
            <template v-if="car.kind === 'container'">
              <rect x="1" y="-13.5" width="26.5" height="8.8" rx="0.6" :fill="car.color" />
              <line v-for="rx in [6, 11, 16, 21]" :key="rx" :x1="rx" y1="-13" :x2="rx" y2="-5.2" stroke="#000000" stroke-opacity="0.18" stroke-width="0.7" />
            </template>
            <!-- Vagão-tanque -->
            <template v-else-if="car.kind === 'tanker'">
              <rect x="1.5" y="-12.5" width="25.5" height="7.6" rx="3.8" :fill="car.color" />
              <rect x="11" y="-14" width="6.5" height="1.8" rx="0.4" :fill="car.color" />
            </template>
            <!-- Vagão de toras de madeira -->
            <template v-else-if="car.kind === 'logs'">
              <rect x="2" y="-11.5" width="24.5" height="2.1" rx="1" :fill="car.color" />
              <rect x="2" y="-9.2" width="24.5" height="2.1" rx="1" :fill="mixHex(car.color, '#4a2e18', 0.25)" />
              <rect x="2" y="-6.9" width="24.5" height="2.1" rx="1" :fill="car.color" />
              <rect v-for="px in [4, 14, 24]" :key="px" :x="px" y="-12.2" width="1.2" height="7.5" fill="#262b35" />
            </template>
            <!-- Caboose vermelho clássico -->
            <template v-else>
              <rect x="2" y="-12.5" width="24.5" height="7.8" rx="0.8" :fill="car.color" />
              <rect x="8" y="-15.5" width="12.5" height="3.4" rx="0.6" :fill="car.color" />
              <rect x="11" y="-14.5" width="6.5" height="2" rx="0.3" :fill="night > 0.22 ? '#ffe39a' : '#304760'" />
              <rect x="5" y="-10" width="4" height="2.6" rx="0.3" :fill="night > 0.22 ? '#ffe39a' : '#304760'" />
              <rect x="19" y="-10" width="4" height="2.6" rx="0.3" :fill="night > 0.22 ? '#ffe39a' : '#304760'" />
            </template>
          </g>
        </template>
      </g>
    </g>

    <!-- Passagem de Nível animada (cancelas abaixam e luzes vermelhas piscam quando o trem passa!) -->
    <g class="level-crossing" :class="{ active: crossingActive }" :transform="`translate(${STATION_CROSSING_X} ${STATION_FREIGHT_Y + 6}) scale(${sx} 1)`">
      <!-- Base e poste do sinaleiro -->
      <rect x="-20" y="-26" width="2" height="26" fill="#cfd6e0" />
      <!-- Cruz de Santo André -->
      <g transform="translate(-19 -22)" stroke="#f2f5fa" stroke-width="2" stroke-linecap="round">
        <line x1="-5" y1="-3.5" x2="5" y2="3.5" />
        <line x1="-5" y1="3.5" x2="5" y2="-3.5" />
      </g>
      <!-- Luzes vermelhas do sinaleiro -->
      <rect x="-24" y="-17.5" width="10" height="4" rx="1.5" fill="#1e222b" />
      <circle class="crossing-light left" cx="-21.5" cy="-15.5" r="1.5" :fill="crossingActive ? '#ff3b3b' : '#5e2323'" />
      <circle class="crossing-light right" cx="-16.5" cy="-15.5" r="1.5" :fill="crossingActive ? '#ff3b3b' : '#5e2323'" />

      <!-- Cancela articulada vermelho e branco -->
      <rect x="-13" y="-11" width="4.5" height="11" rx="0.8" fill="#d94536" />
      <g class="crossing-gate" :class="{ lowered: crossingActive }" transform="translate(-10.5 -9.5)">
        <g class="gate-arm">
          <rect x="0" y="-1.3" width="38" height="2.6" rx="1" fill="#f4f6fa" />
          <rect v-for="gx in [4, 14, 24, 33]" :key="gx" :x="gx" y="-1.3" width="4.5" height="2.6" fill="#e03e32" />
        </g>
      </g>

      <!-- Carro parado esperando na passagem de nível quando a cancela abaixa -->
      <g v-if="crossingActive" class="waiting-car" transform="translate(38 2)">
        <rect x="-10" y="-6" width="20" height="5.5" rx="1.5" :fill="mixHex('#3f7de0', colors[2], night * 0.45)" />
        <path d="M-6 -6 L-3 -10 L5 -10 L8 -6 Z" :fill="mixHex('#3f7de0', colors[2], night * 0.45)" />
        <circle cx="-5.5" cy="-0.5" r="2" fill="#1b1f27" />
        <circle cx="5.5" cy="-0.5" r="2" fill="#1b1f27" />
        <circle v-if="night > 0.25" cx="-10.2" cy="-3.5" r="1.3" fill="#fff4c4" />
      </g>
    </g>
  </template>
</template>

<style scoped>
.rail-signal.waiting,
.station-board.waiting {
  animation: st-pulse 1.1s ease-in-out infinite;
}
@keyframes st-pulse {
  50% {
    opacity: 0.28;
  }
}
.maint-beacon {
  animation: maint-flash 0.7s ease-in-out infinite;
}
@keyframes maint-flash {
  50% {
    opacity: 0.2;
  }
}
.xmas-lights {
  animation: xmas-twinkle 0.9s ease-in-out infinite alternate;
}
@keyframes xmas-twinkle {
  from {
    opacity: 0.65;
  }
  to {
    opacity: 1;
  }
}
.steam-cloud {
  opacity: 0;
  animation: loco-steam 2.6s ease-out infinite;
}
@keyframes loco-steam {
  0% {
    transform: translate(0, 0) scale(0.5);
    opacity: 0.85;
  }
  100% {
    transform: translate(-34px, -24px) scale(2);
    opacity: 0;
  }
}
.gate-arm {
  transform-box: fill-box;
  transform-origin: left center;
  transform: rotate(-76deg);
  transition: transform 0.75s cubic-bezier(0.25, 0.8, 0.35, 1);
}
.crossing-gate.lowered .gate-arm {
  transform: rotate(0deg);
}
.level-crossing.active .crossing-light.left {
  animation: crossing-blink 0.7s steps(2, start) infinite;
}
.level-crossing.active .crossing-light.right {
  animation: crossing-blink 0.7s steps(2, start) infinite 0.35s;
}
@keyframes crossing-blink {
  0% {
    opacity: 1;
  }
  100% {
    opacity: 0.15;
  }
}
@media (prefers-reduced-motion: reduce) {
  .rail-signal,
  .station-board,
  .maint-beacon,
  .xmas-lights,
  .steam-cloud,
  .crossing-light {
    animation: none;
  }
}
:root.deskweb-reduce-motion .rail-signal,
:root.deskweb-reduce-motion .station-board,
:root.deskweb-reduce-motion .maint-beacon,
:root.deskweb-reduce-motion .xmas-lights,
:root.deskweb-reduce-motion .steam-cloud,
:root.deskweb-reduce-motion .crossing-light {
  animation: none;
}
</style>
