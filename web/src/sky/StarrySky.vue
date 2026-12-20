<script setup lang="ts">
// Céu estrelado de verdade (ver starfield.ts). As estrelas fracas e a Via Láctea vão num canvas, redesenhado
// só quando o céu é recalculado (a cada 10 s); as mais brilhantes piscam em <span> com animação na GPU, e os
// planetas brilham firmes. As linhas das constelações aparecem conforme a opção (padrão: no modo interação);
// no modo "de vez em quando" (`occasional`), uma constelação acende sozinha por alguns segundos e apaga devagar.
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import type { Location } from './astro'
import type { Arc } from './geometry'
import { currentFormat } from '../i18n/format'
import {
  constellationName,
  pickSpotlight,
  SPOTLIGHT_SECONDS,
  spotlightDelaySeconds,
  projectConstellations,
  projectMilkyWay,
  projectMilkyWaySpecks,
  projectPlanets,
  projectStars,
  starArc,
} from './starfield'

const props = defineProps<{
  time: Date
  location: Location
  arc: Arc
  width: number
  height: number
  /** Magnitude da estrela mais fraca visível (poluição luminosa, luar, crepúsculo). */
  limit: number
  /** 0–1. */
  milkyWay: number
  lines: boolean
  /** Modo "de vez em quando": acende uma constelação por vez, de tempos em tempos (ignorado com `lines`). */
  occasional?: boolean
  paused: boolean
}>()

/** Abaixo desta magnitude a estrela pisca (as ~20 mais brilhantes do céu). */
const TWINKLE_MAG = 1.6

const sky = computed(() => starArc(props.arc))
const stars = computed(() => projectStars(props.time, props.location, sky.value, props.limit))
const twinkles = computed(() => stars.value.filter((s) => s.mag < TWINKLE_MAG))
const planets = computed(() => projectPlanets(props.time, props.location, sky.value, props.limit))
const constellations = computed(() => (props.lines ? projectConstellations(props.time, props.location, sky.value) : []))
const milkyWay = computed(() =>
  props.milkyWay > 0.01
    ? { blobs: projectMilkyWay(props.time, props.location, sky.value), specks: projectMilkyWaySpecks(props.time, props.location, sky.value) }
    : null,
)

// ——— De vez em quando: uma constelação acende sozinha ———
/** Com menos estrelas que isto à vista (dia, crepúsculo, céu muito claro), espera a próxima chance. */
const SPOTLIGHT_MIN_STARS = 40
/** Primeira constelação logo depois de ligar o modo, para dar para ver que funciona. */
const FIRST_SPOTLIGHT_SECONDS = 30
const RETRY_SECONDS = 60

const spotlight = ref<string | null>(null)
let lastSpotlight: string | null = null
let spotlightTimer: ReturnType<typeof setTimeout> | undefined
const occasionalOn = computed(() => props.occasional === true && !props.lines)
const allShapes = computed(() => (occasionalOn.value ? projectConstellations(props.time, props.location, sky.value) : []))
const spotlightShapes = computed(() => (spotlight.value ? allShapes.value.filter((c) => c.id === spotlight.value) : []))

function scheduleSpotlight(seconds: number) {
  clearTimeout(spotlightTimer)
  spotlightTimer = setTimeout(spotlightTick, seconds * 1000)
}

function spotlightTick() {
  if (spotlight.value) {
    spotlight.value = null
    scheduleSpotlight(spotlightDelaySeconds())
    return
  }
  if (!occasionalOn.value) return
  const id = !props.paused && stars.value.length >= SPOTLIGHT_MIN_STARS ? pickSpotlight(allShapes.value, lastSpotlight, Math.random, { width: props.width, height: props.height }) : null
  if (!id) return scheduleSpotlight(RETRY_SECONDS)
  spotlight.value = id
  lastSpotlight = id
  scheduleSpotlight(SPOTLIGHT_SECONDS)
}

watch(
  occasionalOn,
  (on) => {
    clearTimeout(spotlightTimer)
    spotlight.value = null
    if (on) scheduleSpotlight(FIRST_SPOTLIGHT_SECONDS)
  },
  { immediate: true },
)
onBeforeUnmount(() => clearTimeout(spotlightTimer))

const canvas = ref<HTMLCanvasElement | null>(null)

function draw() {
  const el = canvas.value
  const ctx = el?.getContext('2d')
  if (!el || !ctx) return
  const dpr = window.devicePixelRatio || 1
  el.width = Math.round(props.width * dpr)
  el.height = Math.round(props.height * dpr)
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0)
  ctx.clearRect(0, 0, props.width, props.height)

  const mw = milkyWay.value
  if (mw) {
    ctx.globalCompositeOperation = 'lighter'
    for (const b of mw.blobs) {
      const a = 0.075 * b.glow * props.milkyWay * b.visible
      const g = ctx.createRadialGradient(b.x, b.y, 0, b.x, b.y, b.r)
      g.addColorStop(0, `rgba(190, 205, 255, ${a.toFixed(3)})`)
      g.addColorStop(0.5, `rgba(170, 185, 240, ${(a * 0.45).toFixed(3)})`)
      g.addColorStop(1, 'rgba(160, 175, 230, 0)')
      ctx.fillStyle = g
      ctx.beginPath()
      ctx.arc(b.x, b.y, b.r, 0, Math.PI * 2)
      ctx.fill()
    }
    for (const s of mw.specks) {
      ctx.fillStyle = `rgba(225, 232, 255, ${(s.a * props.milkyWay * 0.7).toFixed(3)})`
      ctx.fillRect(s.x, s.y, 1, 1)
    }
    ctx.globalCompositeOperation = 'source-over'
  }

  for (const s of stars.value) {
    if (s.mag < TWINKLE_MAG) continue
    ctx.globalAlpha = s.alpha
    ctx.fillStyle = s.color
    ctx.beginPath()
    ctx.arc(s.x, s.y, s.r, 0, Math.PI * 2)
    ctx.fill()
  }
  ctx.globalAlpha = 1
}

onMounted(draw)
watch([stars, milkyWay, () => props.width, () => props.height], draw, { flush: 'post' })

const language = computed(() => currentFormat.value.language)

function glow(color: string, r: number): string {
  return `0 0 ${(r * 2.2).toFixed(1)}px ${color}`
}
</script>

<template>
  <canvas ref="canvas" class="field" :style="{ width: `${width}px`, height: `${height}px` }" />

  <svg v-if="constellations.length" class="field lines" :width="width" :height="height" :viewBox="`0 0 ${width} ${height}`">
    <path v-for="(c, i) in constellations" :key="`${c.id}-${i}`" :d="c.path" />
    <template v-for="(c, i) in constellations" :key="`n-${c.id}-${i}`">
      <text v-if="c.label" :x="c.label.x" :y="c.label.y">{{ constellationName(c.name, language) }}</text>
    </template>
  </svg>
  <Transition name="spotlight">
    <svg v-if="spotlightShapes.length" :key="spotlight ?? ''" class="field lines spotlight" :width="width" :height="height" :viewBox="`0 0 ${width} ${height}`">
      <path v-for="(c, i) in spotlightShapes" :key="`s-${i}`" :d="c.path" />
      <template v-for="(c, i) in spotlightShapes" :key="`sn-${i}`">
        <text v-if="c.label" :x="c.label.x" :y="c.label.y">{{ constellationName(c.name, language) }}</text>
      </template>
    </svg>
  </Transition>

  <span
    v-for="(s, i) in twinkles"
    :key="`t-${i}`"
    class="star"
    :class="{ paused }"
    :style="{
      left: `${s.x - s.r}px`,
      top: `${s.y - s.r}px`,
      width: `${s.r * 2}px`,
      height: `${s.r * 2}px`,
      background: s.color,
      opacity: s.alpha,
      boxShadow: glow(s.color, s.r),
      animationDelay: `${((i * 0.73) % 4).toFixed(2)}s`,
    }"
  />

  <span
    v-for="p in planets"
    :key="p.id"
    class="planet"
    :style="{
      left: `${p.x - p.r}px`,
      top: `${p.y - p.r}px`,
      width: `${p.r * 2}px`,
      height: `${p.r * 2}px`,
      background: p.color,
      opacity: p.alpha,
      boxShadow: glow(p.color, p.r),
    }"
  />
</template>

<style scoped>
.field {
  position: absolute;
  inset: 0;
  pointer-events: none;
}
.lines path {
  fill: none;
  stroke: #c4d4ff;
  stroke-opacity: 0.28;
  stroke-width: 0.9;
  stroke-linejoin: round;
  stroke-linecap: round;
}
.spotlight path {
  stroke-opacity: 0.4;
}
.spotlight-enter-active,
.spotlight-leave-active {
  transition: opacity 3.5s ease-in-out;
}
.spotlight-enter-from,
.spotlight-leave-to {
  opacity: 0;
}
.lines text {
  fill: #d6e0ff;
  fill-opacity: 0.45;
  font-size: 10px;
  letter-spacing: 0.12em;
  text-transform: uppercase;
  text-anchor: middle;
}
.star,
.planet {
  position: absolute;
  border-radius: 50%;
  pointer-events: none;
}
.star {
  animation: twinkle 4s ease-in-out infinite;
}
.star.paused {
  animation: none;
}
/* Pisca no filtro de brilho, não na opacidade: a opacidade de cada estrela já é o brilho dela. */
@keyframes twinkle {
  0%,
  100% {
    filter: brightness(1);
  }
  50% {
    filter: brightness(0.55);
  }
}
@media (prefers-reduced-motion: reduce) {
  .star {
    animation: none;
  }
}
/* Movimento reduzido pedido pelo app (Ajustes › Energia). */
:global(:root.deskweb-reduce-motion) .star {
  animation: none;
}
</style>
