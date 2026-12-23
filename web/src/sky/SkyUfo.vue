<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import type { RareEventTrigger } from './debug'
import { vFinished } from './finished'
import { UFO_CHECK_SECONDS, makeUfo, shouldSpawnUfo, type Ufo } from './life'
import { useRecurring } from './recurring'
import { recordUfoVisit } from './ufoTrace'

/**
 * OVNI: easter egg muito raro, em qualquer paisagem, só com a noite fechada.
 * A cada 10 min de noite ativa há um sorteio (ver `UFO_CHANCE`); o menu de debug chama na hora.
 * Entra rápido, paira com o feixe de luz aceso e some num risco.
 */
const props = defineProps<{
  active: boolean
  paused: boolean
  width: number
  height: number
  /** `?meteors=often`: sorteio a cada poucos segundos e sempre aparece, para ver o efeito. */
  often?: boolean
  rareEvent?: RareEventTrigger | null
}>()

/** Duração total: entrada, pairar com o feixe e disparada. */
const DURATION = 9

const ufo = ref<Ufo | null>(null)
let count = 0

function spawn() {
  ufo.value = makeUfo(++count, props.width, props.height)
  recordUfoVisit()
}

useRecurring(
  () => props.active && !props.paused,
  () => (props.often ? 8 + Math.random() * 4 : UFO_CHECK_SECONDS),
  () => {
    if (!ufo.value && (props.often || shouldSpawnUfo())) spawn()
  },
)

watch(
  () => props.rareEvent?.seq,
  () => {
    if (props.rareEvent?.kind === 'ufo') spawn()
  },
)

const style = computed(() => {
  const u = ufo.value
  if (!u) return {}
  const exit =
    u.exit === 'up'
      ? { x: u.x, y: -140 }
      : { x: u.exit === 'left' ? -220 : props.width + 220, y: u.y - props.height * 0.3 }
  return {
    '--sx': `${u.fromLeft ? -120 : props.width + 120}px`,
    '--sy': `${u.y - props.height * 0.12}px`,
    '--x': `${u.x}px`,
    '--y': `${u.y}px`,
    '--ex': `${exit.x}px`,
    '--ey': `${exit.y}px`,
    '--tilt': u.fromLeft ? '-8deg' : '8deg',
    animationDuration: `${DURATION}s`,
  }
})
</script>

<template>
  <div class="ufos" :class="{ paused }" aria-hidden="true">
    <span v-if="ufo" :key="ufo.id" class="ufo" :style="style" v-finished="() => (ufo = null)">
      <span class="beam ufo-beam" :style="{ animationDuration: `${DURATION}s` }" />
      <span class="bob">
        <svg width="40" height="18" viewBox="0 0 58 26">
          <defs>
            <radialGradient id="ufo-dome" cx="50%" cy="70%" r="60%">
              <stop offset="0%" stop-color="#d9fff6" stop-opacity="0.95" />
              <stop offset="100%" stop-color="#6fd8c8" stop-opacity="0.55" />
            </radialGradient>
            <linearGradient id="ufo-hull" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stop-color="#c9d2e0" />
              <stop offset="100%" stop-color="#4a5466" />
            </linearGradient>
          </defs>
          <ellipse cx="29" cy="10" rx="10" ry="8" fill="url(#ufo-dome)" />
          <ellipse cx="29" cy="15" rx="28" ry="6.5" fill="url(#ufo-hull)" />
          <ellipse cx="29" cy="19.5" rx="12" ry="2.6" fill="#7dffd9" fill-opacity="0.55" />
          <circle class="lamp" cx="9" cy="15.5" r="1.6" />
          <circle class="lamp" cx="19" cy="17" r="1.6" style="animation-delay: 0.15s" />
          <circle class="lamp" cx="29" cy="17.6" r="1.6" style="animation-delay: 0.3s" />
          <circle class="lamp" cx="39" cy="17" r="1.6" style="animation-delay: 0.45s" />
          <circle class="lamp" cx="49" cy="15.5" r="1.6" style="animation-delay: 0.6s" />
        </svg>
      </span>
    </span>
  </div>
</template>

<style scoped>
.ufos {
  position: absolute;
  inset: 0;
  pointer-events: none;
  overflow: hidden;
}
.ufo {
  position: absolute;
  left: -20px;
  top: -9px;
  width: 40px;
  height: 18px;
  animation-name: fly;
  animation-fill-mode: forwards;
  filter: drop-shadow(0 0 6px rgba(125, 255, 217, 0.45));
}
.bob {
  display: block;
  animation: bob 1.6s ease-in-out infinite;
}
.lamp {
  fill: #fff6b0;
  animation: lamp 0.75s steps(1) infinite;
}
.beam {
  position: absolute;
  left: 50%;
  top: 14px;
  width: 76px;
  height: 140px;
  transform: translateX(-50%);
  transform-origin: top center;
  clip-path: polygon(42% 0, 58% 0, 100% 100%, 0 100%);
  background: linear-gradient(180deg, rgba(140, 255, 220, 0.55), rgba(120, 240, 255, 0.18) 60%, rgba(120, 240, 255, 0));
  opacity: 0;
  animation-name: beam;
  animation-timing-function: linear;
  animation-fill-mode: forwards;
}
/* 0–22%: entrada rápida; 22–90%: paira; 90–100%: dispara e some. */
@keyframes fly {
  0% {
    transform: translate(var(--sx), var(--sy)) rotate(var(--tilt));
    animation-timing-function: cubic-bezier(0.15, 0.7, 0.25, 1);
    opacity: 0.9;
  }
  22% {
    transform: translate(var(--x), var(--y)) rotate(0deg);
    animation-timing-function: ease-in-out;
  }
  56% {
    transform: translate(calc(var(--x) + 6px), calc(var(--y) - 3px));
    animation-timing-function: ease-in-out;
  }
  88% {
    transform: translate(var(--x), var(--y)) scale(1);
    animation-timing-function: cubic-bezier(0.7, 0, 0.9, 0.4);
    opacity: 1;
  }
  90% {
    transform: translate(var(--x), calc(var(--y) + 4px)) scale(0.92, 1.08);
    animation-timing-function: cubic-bezier(0.6, 0, 1, 0.6);
  }
  100% {
    transform: translate(var(--ex), var(--ey)) scale(1.6, 0.35);
    opacity: 0.2;
  }
}
@keyframes beam {
  0%,
  28% {
    opacity: 0;
    transform: translateX(-50%) scaleY(0);
  }
  34% {
    opacity: 1;
    transform: translateX(-50%) scaleY(1);
  }
  44% {
    opacity: 0.75;
  }
  58% {
    opacity: 1;
  }
  70% {
    opacity: 0.8;
  }
  82% {
    opacity: 1;
    transform: translateX(-50%) scaleY(1);
  }
  88%,
  100% {
    opacity: 0;
    transform: translateX(-50%) scaleY(0);
  }
}
@keyframes bob {
  0%,
  100% {
    transform: translateY(0);
  }
  50% {
    transform: translateY(-3px);
  }
}
@keyframes lamp {
  0% {
    opacity: 1;
  }
  50% {
    opacity: 0.25;
  }
}
.paused,
.paused * {
  animation-play-state: paused !important;
}
</style>
