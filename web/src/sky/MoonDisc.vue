<script setup lang="ts">
import { computed } from 'vue'
import { mixHex } from './scene'

const props = defineProps<{
  size: number
  illumination: number
  phaseAngle: number
  /** Não muda mais o desenho (a cena segue a convenção do nascente à esquerda); fica por compatibilidade. */
  latitude?: number
  shadow: string
  glow?: boolean
  /** 0–1: quanto aparece o lado escuro (de dia ele some no azul do céu, como na lua de verdade). Padrão 1. */
  darkSide?: number
  /**
   * Direção do sol vista da lua, em graus na tela (0 = luz da direita, 90 = de baixo), como em
   * `sceneLimbAngle` (no skypath). Sem ela, a luz vem da direita (crescente) ou da esquerda (minguante).
   */
  tilt?: number | null
  /** 0–1: lua baixa no horizonte, mais alaranjada. */
  warm?: number
}>()

const uid = Math.random().toString(36).slice(2, 8)
const R = 47

const angle = computed(() => ((props.phaseAngle % 360) + 360) % 360)
const tilted = computed(() => props.tilt != null)
const litRight = computed(() => {
  // Com `tilt`, a face é desenhada iluminada à direita e a máscara gira até o sol.
  if (tilted.value) return true
  // Convenção da cena (nascente à esquerda, espelhada no hemisfério sul): o sol da tarde fica à
  // direita, então a crescente acende à direita em qualquer latitude.
  return angle.value < 180
})
/** Direção da luz solar no disco (+1 = luz vem da direita, -1 = luz vem da esquerda). */
const lightDir = computed(() => (litRight.value ? 1 : -1))
/** Vetor da luz no disco (para o relevo das crateras e o gradiente das bacias). */
const light = computed(() => {
  if (!tilted.value) return { x: lightDir.value, y: 0 }
  const r = ((props.tilt as number) * Math.PI) / 180
  return { x: Math.cos(r), y: Math.sin(r) }
})
const maskTurn = computed(() => (tilted.value ? `rotate(${(props.tilt as number).toFixed(1)} 50 50)` : undefined))
const pct = (v: number) => `${(50 + 50 * v).toFixed(1)}%`
/** Cores da face: alaranjam perto do horizonte. */
const WARM_TO = ['#f7cf9c', '#ebb27c', '#c78b5a']
const faceColors = computed(() =>
  ['#fbf9f2', '#ece6d6', '#c9c0ab'].map((c, i) => (props.warm ? mixHex(c, WARM_TO[i] ?? c, props.warm * 0.75) : c)),
)

/** Caminho SVG exato da região iluminada da lua (terminador elíptico astronômico). */
const litPath = computed(() => {
  const a = angle.value
  if (a < 1.5 || a > 358.5) return ''
  if (Math.abs(a - 180) < 1.5) {
    return `M50 ${50 - R} A${R} ${R} 0 1 1 50 ${50 + R} A${R} ${R} 0 1 1 50 ${50 - R} Z`
  }

  const cosA = Math.cos((a * Math.PI) / 180)
  const rx = Math.abs(cosA) * R
  const gibbous = cosA < 0

  const top = 50 - R
  const bottom = 50 + R
  const outerSweep = litRight.value ? 1 : 0

  if (rx < 0.25) {
    return `M50 ${top} A${R} ${R} 0 0 ${outerSweep} 50 ${bottom} L50 ${top} Z`
  }

  const innerSweep = litRight.value ? (gibbous ? 1 : 0) : gibbous ? 0 : 1
  return `M50 ${top} A${R} ${R} 0 0 ${outerSweep} 50 ${bottom} A${rx.toFixed(2)} ${R} 0 0 ${innerSweep} 50 ${top} Z`
})

const isLarge = computed(() => props.size >= 28)
const glowFilter = computed(() => {
  if (!props.glow) return undefined
  const strength = Math.max(0.08, props.illumination)
  const blur = Math.round(10 + strength * 16)
  const alpha = (0.12 + strength * 0.34).toFixed(2)
  const w = props.warm ?? 0
  const rgb = `${Math.round(241 + 4 * w)}, ${Math.round(236 - 46 * w)}, ${Math.round(220 - 90 * w)}`
  return `drop-shadow(0 0 ${blur}px rgba(${rgb}, ${alpha}))`
})

/** Mares lunares orgânicos (Oceanus Procellarum, Imbrium, Serenitatis, Tranquillitatis, Crisium). */
const MARIA = [
  { cx: 36, cy: 34, rx: 14, ry: 11, rot: -20, op: 0.22 },
  { cx: 28, cy: 50, rx: 9.5, ry: 13, rot: -8, op: 0.19 },
  { cx: 56, cy: 36, rx: 10.5, ry: 9, rot: 14, op: 0.21 },
  { cx: 64, cy: 50, rx: 10, ry: 8.5, rot: -12, op: 0.2 },
  { cx: 74, cy: 40, rx: 5.2, ry: 4.4, rot: 10, op: 0.24 },
  { cx: 44, cy: 56, rx: 10.5, ry: 7.5, rot: 22, op: 0.14 },
  { cx: 53, cy: 23, rx: 8.5, ry: 4.8, rot: 6, op: 0.16 },
  { cx: 67, cy: 61, rx: 6.5, ry: 5, rot: -16, op: 0.17 },
]

/** Crateras com relevo (bacia sombreada + aro iluminado) inspiradas em Tycho, Copernicus, Kepler, Plato e terras altas. */
const CRATERS = [
  { cx: 47, cy: 76, r: 4.2, depth: 0.44, rays: true }, // Tycho
  { cx: 38, cy: 45, r: 3.6, depth: 0.38, rays: true }, // Copernicus
  { cx: 27, cy: 47, r: 2.3, depth: 0.34, rays: false }, // Kepler
  { cx: 44, cy: 21, r: 2.8, depth: 0.4, rays: false }, // Plato (fundo escuro)
  { cx: 40, cy: 84, r: 3.2, depth: 0.3, rays: false }, // Clavius
  { cx: 58, cy: 72, r: 2.5, depth: 0.28, rays: false },
  { cx: 64, cy: 68, r: 1.9, depth: 0.26, rays: false },
  { cx: 33, cy: 67, r: 2.2, depth: 0.28, rays: false },
  { cx: 54, cy: 58, r: 2.0, depth: 0.25, rays: false },
  { cx: 69, cy: 31, r: 2.1, depth: 0.26, rays: false },
  { cx: 29, cy: 29, r: 1.8, depth: 0.26, rays: false },
  { cx: 52, cy: 47, r: 1.6, depth: 0.24, rays: false },
  { cx: 22, cy: 60, r: 1.7, depth: 0.26, rays: false },
  { cx: 74, cy: 55, r: 1.8, depth: 0.25, rays: false },
  { cx: 49, cy: 33, r: 1.4, depth: 0.24, rays: false },
  { cx: 61, cy: 25, r: 1.5, depth: 0.24, rays: false },
]
</script>

<template>
  <svg
    class="moon-svg"
    aria-hidden="true"
    :width="size"
    :height="size"
    viewBox="0 0 100 100"
    :style="{ filter: glowFilter }"
  >
    <defs>
      <clipPath :id="`mclip-${uid}`">
        <circle cx="50" cy="50" :r="R" />
      </clipPath>

      <!-- Gradiente esférico suave da face iluminada -->
      <radialGradient :id="`mlit-${uid}`" cx="44%" cy="40%" r="62%">
        <stop offset="0%" :stop-color="faceColors[0]" />
        <stop offset="68%" :stop-color="faceColors[1]" />
        <stop offset="100%" :stop-color="faceColors[2]" />
      </radialGradient>

      <!-- Gradiente interno de bacia de cratera (sombra no lado da luz, brilho na parede oposta) -->
      <linearGradient
        :id="`mcrater-${uid}`"
        :x1="pct(light.x)"
        :y1="pct(light.y - 0.5)"
        :x2="pct(-light.x)"
        :y2="pct(0.5 - light.y)"
      >
        <stop offset="0%" stop-color="#7c7361" stop-opacity="0.72" />
        <stop offset="52%" stop-color="#b5ac98" stop-opacity="0.32" />
        <stop offset="100%" stop-color="#fffdf5" stop-opacity="0.52" />
      </linearGradient>

      <!-- Luz cinérea (earthshine) sutil na face escura, sem cara de tapume opaco -->
      <radialGradient :id="`mdark-${uid}`" cx="50%" cy="50%" r="55%">
        <stop offset="0%" stop-color="#b8c9e8" :stop-opacity="isLarge ? 0.14 : 0.2" />
        <stop offset="82%" stop-color="#8da6d4" :stop-opacity="isLarge ? 0.08 : 0.14" />
        <stop offset="100%" stop-color="#6c87b8" :stop-opacity="isLarge ? 0.18 : 0.24" />
      </radialGradient>

      <filter v-if="isLarge" :id="`msoft-${uid}`" x="-15%" y="-15%" width="130%" height="130%">
        <feGaussianBlur stdDeviation="2.1" />
      </filter>

      <filter v-if="isLarge" :id="`mmaria-${uid}`" x="-15%" y="-15%" width="130%" height="130%">
        <feGaussianBlur stdDeviation="1.6" />
      </filter>

      <mask :id="`mmask-${uid}`">
        <rect x="0" y="0" width="100" height="100" fill="#000" />
        <path
          v-if="litPath"
          :d="litPath"
          :transform="maskTurn"
          fill="#fff"
          :filter="isLarge ? `url(#msoft-${uid})` : undefined"
        />
      </mask>
    </defs>

    <g :clip-path="`url(#mclip-${uid})`">
      <!-- Fundo escuro muito sutil (mistura com o céu) + luz cinérea da Terra -->
      <g :opacity="darkSide ?? 1">
      <circle cx="50" cy="50" :r="R" :fill="shadow" :fill-opacity="isLarge ? 0.42 : 0.72" />
      <circle cx="50" cy="50" :r="R" :fill="`url(#mdark-${uid})`" />

      <!-- Mares lunares discretos visíveis de leve mesmo na parte escura (earthshine) -->
      <g v-if="isLarge" :filter="`url(#mmaria-${uid})`" opacity="0.32">
        <ellipse
          v-for="(m, i) in MARIA"
          :key="`dm-${i}`"
          :cx="m.cx"
          :cy="m.cy"
          :rx="m.rx"
          :ry="m.ry"
          :transform="`rotate(${m.rot} ${m.cx} ${m.cy})`"
          fill="#1b2640"
          :opacity="m.op"
        />
      </g>
      </g>

      <!-- Face iluminada mascarada com terminador elíptico suave -->
      <g v-if="litPath" :mask="`url(#mmask-${uid})`">
        <circle cx="50" cy="50" :r="R" :fill="`url(#mlit-${uid})`" />

        <template v-if="isLarge">
          <!-- Mares lunares suaves com textura esfumaçada -->
          <g :filter="`url(#mmaria-${uid})`">
            <ellipse
              v-for="(m, i) in MARIA"
              :key="`lm-${i}`"
              :cx="m.cx"
              :cy="m.cy"
              :rx="m.rx"
              :ry="m.ry"
              :transform="`rotate(${m.rot} ${m.cx} ${m.cy})`"
              fill="#8f8673"
              :opacity="m.op"
            />
          </g>

          <!-- Raios claros (ejecta) sutis saindo de Tycho e Copernicus -->
          <g stroke="#fffdf5" stroke-linecap="round" opacity="0.22">
            <g v-for="(c, i) in CRATERS.filter((cr) => cr.rays)" :key="`ray-${i}`">
              <line :x1="c.cx" :y1="c.cy" :x2="c.cx - 12" :y2="c.cy - 14" stroke-width="0.7" />
              <line :x1="c.cx" :y1="c.cy" :x2="c.cx + 15" :y2="c.cy - 10" stroke-width="0.6" />
              <line :x1="c.cx" :y1="c.cy" :x2="c.cx + 10" :y2="c.cy + 13" stroke-width="0.55" />
              <line :x1="c.cx" :y1="c.cy" :x2="c.cx - 14" :y2="c.cy + 6" stroke-width="0.5" />
            </g>
          </g>

          <!-- Crateras com relevo 3D: aro externo iluminado + sombra interna côncava + fundo -->
          <g v-for="(c, i) in CRATERS" :key="`cr-${i}`" :opacity="c.depth + 0.35">
            <!-- Aro iluminado sutil -->
            <circle
              :cx="c.cx + light.x * 0.45"
              :cy="c.cy - 0.3 + light.y * 0.45"
              :r="c.r + 0.45"
              fill="none"
              stroke="#fffdf7"
              stroke-opacity="0.55"
              stroke-width="0.65"
            />
            <!-- Sombra externa do aro no lado oposto à luz -->
            <circle
              :cx="c.cx - light.x * 0.45"
              :cy="c.cy + 0.35 - light.y * 0.45"
              :r="c.r + 0.3"
              fill="none"
              stroke="#766e5e"
              :stroke-opacity="c.depth * 0.85"
              stroke-width="0.65"
            />
            <!-- Bacia côncava com gradiente direcional -->
            <circle :cx="c.cx" :cy="c.cy" :r="c.r" :fill="`url(#mcrater-${uid})`" />
            <!-- Pequeno pico central nas crateras maiores (Tycho / Copernicus) -->
            <circle v-if="c.r >= 3.5" :cx="c.cx + light.x * 0.3" :cy="c.cy + light.y * 0.3" r="0.65" fill="#fffdf5" opacity="0.45" />
          </g>
        </template>
      </g>

      <!-- Borda interna sutil para sugerir a esfera inteira mesmo na Lua Nova/Crescente -->
      <circle cx="50" cy="50" :r="R - 0.5" fill="none" stroke="#dbe6ff" :stroke-opacity="isLarge ? 0.14 : 0.22" stroke-width="1" />
    </g>
  </svg>
</template>

<style scoped>
.moon-svg {
  display: inline-block;
  flex-shrink: 0;
  overflow: visible;
}
</style>
