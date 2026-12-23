<script setup lang="ts">
import { ref, watch } from 'vue'
import type { RareEventTrigger } from './debug'
import { vFinished } from './finished'
import { makeMeteor, makeShowerMeteor, nextMeteorDelay, type Meteor } from './meteors'
import { useRecurring } from './recurring'

const props = defineProps<{
  /** Só com o céu bem escuro. */
  active: boolean
  /** Modo de economia de energia: não sorteia novas. */
  paused: boolean
  width: number
  height: number
  /** `?meteors=often` na URL: uma a cada poucos segundos, para ver o efeito. */
  often?: boolean
  rareEvent?: RareEventTrigger | null
  /** Chuva de meteoros ativa: `rate` vezes mais frequentes, a maioria saindo do radiante (px). */
  shower?: { rate: number; radiant: { x: number; y: number } } | null
}>()

function nextMeteor() {
  const s = props.shower
  // Numa chuva ainda passam meteoros esporádicos: a fração (rate − 1) / rate vem do radiante.
  if (s && Math.random() < (s.rate - 1) / s.rate) return makeShowerMeteor(props.width, props.height, s.radiant)
  return makeMeteor(props.width, props.height)
}

const meteor = ref<(Meteor & { id: number }) | null>(null)
let count = 0

useRecurring(
  () => props.active && !props.paused,
  (first) => (props.often ? 2 + Math.random() * 3 : nextMeteorDelay(Math.random, first) / (props.shower?.rate ?? 1)),
  () => (meteor.value = { ...nextMeteor(), id: ++count }),
)

watch(
  () => props.rareEvent?.seq,
  () => {
    if (props.rareEvent?.kind === 'meteor') {
      meteor.value = { ...makeMeteor(props.width, props.height), id: ++count }
    }
  },
)
</script>

<template>
  <div class="meteors" aria-hidden="true">
    <span
      v-if="meteor"
      :key="meteor.id"
      class="meteor"
      :style="{
        left: `${meteor.x}px`,
        top: `${meteor.y}px`,
        width: `${meteor.length}px`,
        '--rot': `${meteor.angle}deg`,
        '--travel': `${meteor.travel}px`,
        animationDuration: `${meteor.duration}s`,
      }"
      v-finished="() => (meteor = null)"
    />
  </div>
</template>

<style scoped>
.meteors {
  position: absolute;
  inset: 0;
  pointer-events: none;
  overflow: hidden;
}
/* A cabeça fica na ponta direita; o giro aponta essa ponta para onde ela vai. */
.meteor {
  position: absolute;
  height: 1.5px;
  transform-origin: 0 50%;
  border-radius: 1px;
  background: linear-gradient(90deg, rgba(255, 255, 255, 0), rgba(220, 232, 255, 0.55) 70%, #fff);
  filter: drop-shadow(0 0 3px rgba(200, 220, 255, 0.8));
  opacity: 0;
  animation: meteor ease-in forwards;
}
@keyframes meteor {
  0% {
    opacity: 0;
    transform: rotate(var(--rot)) translateX(calc(-1 * var(--travel) * 0.1)) scaleX(0.3);
  }
  15% {
    opacity: 1;
  }
  70% {
    opacity: 0.9;
  }
  100% {
    opacity: 0;
    transform: rotate(var(--rot)) translateX(var(--travel)) scaleX(1);
  }
}
</style>
