<script setup lang="ts">
// Aurora boreal no céu do Glaciar: três cortinas de raios verticais ao longo de curvas ondulantes,
// verdes embaixo e violeta no alto, com um brilho difuso por trás. As cortinas derivam devagar, se
// esticam e os raios cintilam. Aparece e some aos poucos (transição de opacidade).
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { seeded } from './geometry'

const props = defineProps<{
  /** 0 (sem aurora) a 1 (cortinas no máximo). */
  level: number
  /** Muda a cada aurora, para o desenho variar. */
  seed: number
  paused: boolean
}>()

const W = 1440
const H = 900
const uid = Math.random().toString(36).slice(2, 8)

interface Ray {
  x: number
  y: number
  w: number
  h: number
  o: number
}
interface Curtain {
  rays: Ray[][]
  glow: string
  drift: number
  delay: number
  /** Cor da base: verde mais frio ou mais amarelado. */
  hue: 'green' | 'teal'
}

/** Cortinas da aurora: a base de cada uma é uma senoide somada a outra mais lenta. */
function makeCurtains(seed: number): Curtain[] {
  const rand = seeded(4021 + seed * 97)
  const specs = [
    { baseY: 330, amp: 60, height: 230, from: -80, to: 900, hue: 'green' as const },
    { baseY: 270, amp: 45, height: 170, from: 420, to: 1520, hue: 'teal' as const },
    { baseY: 390, amp: 38, height: 140, from: 120, to: 1300, hue: 'green' as const },
  ]
  return specs.map((s, c) => {
    const f1 = 0.004 + rand() * 0.003
    const f2 = 0.0011 + rand() * 0.001
    const p1 = rand() * Math.PI * 2
    const p2 = rand() * Math.PI * 2
    const baseAt = (x: number) => s.baseY + s.amp * Math.sin(x * f1 + p1) + s.amp * 0.6 * Math.sin(x * f2 + p2)
    // Os raios ficam em 5 grupos que cintilam em ritmos diferentes.
    const groups: Ray[][] = [[], [], [], [], []]
    let glow = ''
    for (let x = s.from; x <= s.to; x += 5 + rand() * 4) {
      const y = baseAt(x)
      // A cortina afina nas pontas.
      const edge = Math.min(1, (x - s.from) / 160, (s.to - x) / 160)
      const h = s.height * (0.45 + 0.55 * rand()) * Math.max(0.15, edge)
      groups[Math.floor(rand() * groups.length)]!.push({
        x: Math.round(x),
        y: Math.round(y),
        w: 3 + Math.round(rand() * 4),
        h: Math.round(h),
        o: Math.round((0.35 + rand() * 0.55) * Math.max(0.2, edge) * 100) / 100,
      })
      glow += `${glow ? 'L' : 'M'}${Math.round(x)} ${Math.round(y - 18)} `
    }
    return { rays: groups, glow, drift: 18 + c * 5 + rand() * 6, delay: -rand() * 20, hue: s.hue }
  })
}

const curtains = computed(() => makeCurtains(props.seed))

// Continua desenhada enquanto some (a transição de opacidade leva alguns segundos).
const mounted = ref(props.level > 0)
let hideTimer: number | undefined
watch(
  () => props.level > 0,
  (on) => {
    window.clearTimeout(hideTimer)
    if (on) mounted.value = true
    else hideTimer = window.setTimeout(() => (mounted.value = false), 9000)
  },
)
onBeforeUnmount(() => window.clearTimeout(hideTimer))
</script>

<template>
  <svg
    v-if="mounted"
    class="aurora"
    :class="{ paused }"
    aria-hidden="true"
    :viewBox="`0 0 ${W} ${H}`"
    preserveAspectRatio="none"
    :style="{ opacity: level }"
  >
    <defs>
      <linearGradient :id="`aurora-green-${uid}`" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" stop-color="#9b6bff" stop-opacity="0" />
        <stop offset="0.3" stop-color="#b07cff" stop-opacity="0.28" />
        <stop offset="0.62" stop-color="#43f5a0" stop-opacity="0.7" />
        <stop offset="0.9" stop-color="#b8ffd9" stop-opacity="0.95" />
        <stop offset="1" stop-color="#43f5a0" stop-opacity="0" />
      </linearGradient>
      <linearGradient :id="`aurora-teal-${uid}`" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" stop-color="#ff6bd0" stop-opacity="0" />
        <stop offset="0.35" stop-color="#d77bff" stop-opacity="0.24" />
        <stop offset="0.68" stop-color="#3fe8c8" stop-opacity="0.62" />
        <stop offset="0.92" stop-color="#c2fff1" stop-opacity="0.85" />
        <stop offset="1" stop-color="#3fe8c8" stop-opacity="0" />
      </linearGradient>
      <filter :id="`aurora-blur-${uid}`" x="-10%" y="-50%" width="120%" height="200%">
        <feGaussianBlur stdDeviation="16" />
      </filter>
    </defs>

    <g
      v-for="(curtain, c) in curtains"
      :key="c"
      class="curtain"
      :style="{ animationDuration: `${curtain.drift}s`, animationDelay: `${curtain.delay}s` }"
    >
      <!-- Brilho difuso ao longo da base -->
      <path
        :d="curtain.glow"
        fill="none"
        :stroke="curtain.hue === 'green' ? '#38f29a' : '#36e2c4'"
        stroke-width="46"
        stroke-linecap="round"
        stroke-opacity="0.35"
        :filter="`url(#aurora-blur-${uid})`"
      />
      <g
        v-for="(group, g) in curtain.rays"
        :key="g"
        class="rays"
        :style="{ animationDuration: `${1.6 + g * 0.45}s`, animationDelay: `${-g * 0.7}s` }"
        :fill="`url(#aurora-${curtain.hue}-${uid})`"
      >
        <rect v-for="(r, i) in group" :key="i" :x="r.x" :y="r.y - r.h" :width="r.w" :height="r.h" :opacity="r.o" />
      </g>
    </g>
  </svg>
</template>

<style scoped>
.aurora {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  pointer-events: none;
  mix-blend-mode: screen;
  transition: opacity 8s ease;
}
.curtain {
  transform-box: fill-box;
  transform-origin: 50% 100%;
  animation: aurora-drift 20s ease-in-out infinite alternate;
}
@keyframes aurora-drift {
  0% {
    transform: translateX(-36px) scaleY(0.9) skewX(-4deg);
  }
  50% {
    transform: translateX(10px) scaleY(1.06) skewX(3deg);
  }
  100% {
    transform: translateX(40px) scaleY(0.96) skewX(-2deg);
  }
}
.rays {
  animation: aurora-shimmer 2s ease-in-out infinite alternate;
}
@keyframes aurora-shimmer {
  from {
    opacity: 0.55;
  }
  to {
    opacity: 1;
  }
}
.paused .curtain,
.paused .rays {
  animation-play-state: paused;
}
@media (prefers-reduced-motion: reduce) {
  .curtain,
  .rays {
    animation: none;
  }
}
:root.deskweb-reduce-motion .curtain,
:root.deskweb-reduce-motion .rays {
  animation: none;
}
</style>
