<script setup lang="ts">
import { computed, ref } from 'vue'
import { litByCpu } from './life'
import {
  BOX,
  LAKE_SHORE,
  MOUNTAIN_PATHS,
  SEA_HORIZON,
  WINDOW_SIZE,
  makeCity,
  makeFireflies,
  silhouettes,
  smoothLine,
  waveBand,
  type Landscape,
} from './landscapes'
import SkyPlane from './SkyPlane.vue'

export interface Reflection {
  /** Posição horizontal do sol ou da lua, de 0 a 1. */
  x: number
  color: string
  /** 0 a 1. */
  strength: number
}

const props = defineProps<{
  landscape: Landscape
  colors: readonly [string, string, string]
  /** 0 de dia, 1 com a noite fechada (janelas acesas, vagalumes, avião). */
  night: number
  reflection: Reflection | null
  paused: boolean
  width: number
  height: number
  often?: boolean
  /** Uso da CPU (%): na cidade, mais uso, mais janelas acesas. Null segue o sorteio fixo. */
  cpu?: number | null
  /** Quantos vagalumes no campo (muda com a estação). */
  fireflyCount?: number
  /** Chão coberto: neve (clima) ou geada. */
  cover?: 'snow' | 'frost' | null
}>()

defineSlots<{ back?: () => unknown; mid?: () => unknown; front?: () => unknown }>()

const layers = computed(() => silhouettes(props.landscape))
const city = computed(() => (props.landscape === 'city' ? makeCity() : null))
/** Só as janelas que acendem: as sempre apagadas nem são desenhadas. */
const cityWindows = computed(() => {
  const cpu = props.cpu
  return city.value?.windows.filter((w) => (cpu == null ? w.lit : litByCpu(w.rank, cpu)) || w.period > 0) ?? []
})
const allFireflies = makeFireflies(40)
// Reativo: trocar a paisagem nos Ajustes vale sem recarregar.
const fireflies = computed(() => (props.landscape === 'field' ? allFireflies.slice(0, props.fireflyCount ?? 22) : []))

// Ondinhas ao clicar na água do lago (modo interação, ou no navegador).
const ripples = ref<{ id: number; x: number; y: number }[]>([])
let rippleCount = 0
function touchWater(event: MouseEvent) {
  if (props.landscape !== 'lake') return
  const box = (event.currentTarget as SVGSVGElement).getBoundingClientRect()
  const x = ((event.clientX - box.left) / box.width) * BOX.width
  const y = ((event.clientY - box.top) / box.height) * BOX.height
  if (y < LAKE_SHORE + 4) return
  ripples.value = [...ripples.value.slice(-5), { id: ++rippleCount, x, y }]
}
const dropRipple = (id: number) => (ripples.value = ripples.value.filter((r) => r.id !== id))
const sx = computed(() => BOX.width / Math.max(1, props.width))

// Mar: um cabo à esquerda no horizonte e duas faixas de ondas.
const seaCape = `${smoothLine([[0, 112], [110, 100], [240, 124], [360, 146], [430, 150]])} L1440 150 L1440 340 L0 340 Z`
const waveMid = waveBand(196, 4, 180)
const waveFront = waveBand(232, 6, 240)

// Lago: as duas camadas de trás das montanhas param na margem.
const lakeHills = MOUNTAIN_PATHS.slice(0, 2).map((d) => `${d} L1440 ${LAKE_SHORE} L0 ${LAKE_SHORE} Z`)

const water = computed(() => (props.landscape === 'sea' ? SEA_HORIZON : props.landscape === 'lake' ? LAKE_SHORE : null))

/** Rastro de luz do sol/lua na água: traços que alargam e somem perto de quem olha. */
const glints = computed(() => {
  const r = props.reflection
  if (!r || water.value === null || r.strength <= 0) return []
  const cx = r.x * BOX.width
  return Array.from({ length: 9 }, (_, k) => {
    const w = 24 + k * 16
    return {
      x: cx - w / 2,
      y: water.value! + 5 + k * k * 1.9 + k * 4,
      w,
      opacity: r.strength * (1 - k / 11),
      delay: (k * 0.37) % 2.2,
    }
  })
})

const windowsOpacity = computed(() => Math.min(1, props.night * 1.6))
const id = Math.random().toString(36).slice(2, 8) // ids únicos de gradiente/recorte
</script>

<template>
  <svg
    class="land"
    :class="{ paused, touchable: landscape === 'lake' }"
    aria-hidden="true"
    :viewBox="`0 0 ${BOX.width} ${BOX.height}`"
    preserveAspectRatio="none"
    @click="touchWater"
  >
    <defs>
      <linearGradient :id="`water-${id}`" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" :stop-color="colors[0]" />
        <stop offset="1" :stop-color="colors[2]" />
      </linearGradient>
      <linearGradient :id="`lake-water-${id}`" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" :stop-color="colors[1]" />
        <stop offset="1" :stop-color="colors[2]" />
      </linearGradient>
      <linearGradient :id="`cover-${id}`" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" stop-color="#f6f9ff" :stop-opacity="cover === 'snow' ? 0.8 : 0.55" />
        <stop :offset="cover === 'snow' ? 0.22 : 0.2" stop-color="#f6f9ff" :stop-opacity="cover === 'snow' ? 0.3 : 0.18" />
        <stop offset="1" stop-color="#f6f9ff" stop-opacity="0" />
      </linearGradient>
      <clipPath :id="`lake-${id}`">
        <rect x="0" :y="LAKE_SHORE" :width="BOX.width" :height="BOX.height - LAKE_SHORE" />
      </clipPath>
    </defs>

    <!-- Silhuetas: montanhas, colinas, dunas, campo, cidade, floresta -->
    <template v-if="layers">
      <path :d="layers[0]" :fill="colors[0]" />
      <path v-if="cover" :d="layers[0]" :fill="`url(#cover-${id})`" :opacity="1 - night * 0.5" />
      <slot name="back" />
      <path :d="layers[1]" :fill="colors[1]" />
      <path v-if="cover" :d="layers[1]" :fill="`url(#cover-${id})`" :opacity="1 - night * 0.5" />
      <slot name="mid" />
      <g v-if="city" :opacity="windowsOpacity">
        <rect
          v-for="(w, i) in cityWindows"
          :key="i"
          class="window"
          :class="{ blink: w.period > 0 }"
          :x="w.x"
          :y="w.y"
          :width="WINDOW_SIZE.width"
          :height="WINDOW_SIZE.height"
          :style="w.period ? { animationDuration: `${w.period}s`, animationDelay: `-${w.delay}s` } : undefined"
        />
      </g>
      <path :d="layers[2]" :fill="colors[2]" />
      <path v-if="cover" :d="layers[2]" :fill="`url(#cover-${id})`" :opacity="1 - night * 0.5" />
      <slot name="front" />
    </template>

    <!-- Mar -->
    <template v-else-if="landscape === 'sea'">
      <path :d="seaCape" :fill="colors[0]" />
      <rect x="0" :y="SEA_HORIZON" :width="BOX.width" :height="BOX.height - SEA_HORIZON" :fill="`url(#water-${id})`" />
      <rect
        v-for="(g, i) in glints"
        :key="i"
        class="glint"
        :x="g.x"
        :y="g.y"
        :width="g.w"
        height="2"
        rx="1"
        :fill="reflection!.color"
        :style="{ '--o': g.opacity, animationDelay: `-${g.delay}s` }"
      />
      <slot name="back" />
      <g class="waves slow"><path :d="waveMid" :fill="colors[1]" fill-opacity="0.92" /></g>
      <slot name="mid" />
      <g class="waves"><path :d="waveFront" :fill="colors[2]" /></g>
      <slot name="front" />
    </template>

    <!-- Lago -->
    <template v-else-if="landscape === 'lake'">
      <path :d="lakeHills[0]" :fill="colors[0]" />
      <path :d="lakeHills[1]" :fill="colors[1]" />
      <path v-if="cover" :d="lakeHills[0]" :fill="`url(#cover-${id})`" :opacity="1 - night * 0.5" />
      <slot name="back" />
      <rect x="0" :y="LAKE_SHORE" :width="BOX.width" :height="BOX.height - LAKE_SHORE" :fill="`url(#lake-water-${id})`" />
      <g :clip-path="`url(#lake-${id})`" opacity="0.35">
        <g class="shimmer">
          <g :transform="`translate(0 ${LAKE_SHORE * 2}) scale(1 -1)`">
            <path :d="lakeHills[0]" :fill="colors[0]" />
            <path :d="lakeHills[1]" :fill="colors[1]" />
          </g>
        </g>
      </g>
      <rect
        v-for="(g, i) in glints"
        :key="i"
        class="glint"
        :x="g.x"
        :y="g.y"
        :width="g.w"
        height="2"
        rx="1"
        :fill="reflection!.color"
        :style="{ '--o': g.opacity * 0.8, animationDelay: `-${g.delay}s` }"
      />
      <rect x="0" :y="LAKE_SHORE" :width="BOX.width" height="1.5" fill="#ffffff" fill-opacity="0.08" />
      <slot name="mid" />
      <g v-for="r in ripples" :key="r.id" :transform="`translate(${r.x} ${r.y}) scale(${sx} 1)`">
        <ellipse v-for="k in 3" :key="k" class="ripple" :style="{ animationDelay: `${(k - 1) * 0.35}s` }" rx="16" ry="3.5" fill="none" stroke="#ffffff" stroke-width="1" @animationend="k === 3 && dropRipple(r.id)" />
      </g>
      <slot name="front" />
    </template>
  </svg>

  <div v-if="fireflies.length && night > 0.3" class="fireflies" :class="{ paused }" :style="{ opacity: night }" aria-hidden="true">
    <span
      v-for="(f, i) in fireflies"
      :key="i"
      class="firefly"
      :style="{
        left: `${f.left}%`,
        bottom: `${f.bottom}px`,
        animationDuration: `${f.drift}s, ${f.pulse}s`,
        animationDelay: `-${f.delay}s, -${f.delay}s`,
      }"
    />
  </div>

  <SkyPlane
    v-if="landscape === 'city'"
    :active="night > 0.9"
    :paused="paused"
    :width="width"
    :height="height"
    :often="often"
  />
</template>

<style scoped>
.land {
  position: absolute;
  left: 0;
  right: 0;
  bottom: 0;
  width: 100%;
  height: 340px;
}
.window {
  fill: #ffd98a;
  fill-opacity: 0.85;
}
.window.blink {
  animation: lights steps(1) infinite;
}
@keyframes lights {
  0% {
    fill-opacity: 0.85;
  }
  50% {
    fill-opacity: 0;
  }
}
.glint {
  opacity: var(--o);
  animation: shimmer 2.2s ease-in-out infinite alternate;
}
@keyframes shimmer {
  from {
    opacity: var(--o);
  }
  to {
    opacity: calc(var(--o) * 0.35);
  }
}
.waves {
  animation: waves 60s linear infinite;
}
.waves.slow {
  animation-duration: 110s;
}
.touchable {
  pointer-events: auto;
}
.shimmer {
  animation: shimmer-water 7s ease-in-out infinite alternate;
}
@keyframes shimmer-water {
  from {
    transform: translateX(-2px) scaleY(0.995);
  }
  to {
    transform: translateX(2px) scaleY(1.01);
  }
}
.ripple {
  transform-box: fill-box;
  transform-origin: center;
  opacity: 0;
  animation: ripple 2.2s ease-out forwards;
}
@keyframes ripple {
  from {
    transform: scale(0.15);
    opacity: 0.8;
  }
  to {
    transform: scale(2.2);
    opacity: 0;
  }
}
@keyframes waves {
  from {
    transform: translateX(0);
  }
  to {
    transform: translateX(-1440px);
  }
}
.fireflies {
  position: absolute;
  left: 0;
  right: 0;
  bottom: 0;
  height: 340px;
  pointer-events: none;
}
.firefly {
  position: absolute;
  width: 3px;
  height: 3px;
  border-radius: 50%;
  background: #e8f59a;
  box-shadow: 0 0 8px 2px rgba(214, 240, 110, 0.7);
  animation-name: wander, glow;
  animation-timing-function: ease-in-out, ease-in-out;
  animation-iteration-count: infinite, infinite;
  animation-direction: alternate, alternate;
}
@keyframes wander {
  0% {
    transform: translate(0, 0);
  }
  33% {
    transform: translate(18px, -14px);
  }
  66% {
    transform: translate(-10px, -26px);
  }
  100% {
    transform: translate(12px, -6px);
  }
}
@keyframes glow {
  0%,
  40% {
    opacity: 0;
  }
  70%,
  100% {
    opacity: 1;
  }
}
.paused,
.paused * {
  animation-play-state: paused !important;
}
@media (prefers-reduced-motion: reduce) {
  .waves,
  .glint,
  .window.blink,
  .shimmer,
  .firefly {
    animation: none;
  }
}
/* Movimento reduzido pedido pelo app (Ajustes › Energia): as mesmas regras. */
:root.deskweb-reduce-motion .waves,
:root.deskweb-reduce-motion .glint,
:root.deskweb-reduce-motion .window.blink,
:root.deskweb-reduce-motion .shimmer,
:root.deskweb-reduce-motion .firefly {
  animation: none;
}
</style>
