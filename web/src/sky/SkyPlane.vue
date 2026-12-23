<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import type { RareEventTrigger } from './debug'
import { vFinished } from './finished'
import { makePlane, nextPlaneDelay, type Plane } from './meteors'
import { useRecurring } from './recurring'

const props = defineProps<{
  active: boolean
  /** 0 de dia claro, 1 à noite: a partir do crepúsculo troca o rastro pelas luzes piscando. */
  night: number
  paused: boolean
  width: number
  height: number
  /** `?meteors=often`: um avião a cada poucos segundos, para ver o efeito. */
  often?: boolean
  rareEvent?: RareEventTrigger | null
}>()

const plane = ref<(Plane & { id: number }) | null>(null)
let count = 0

const nightMode = computed(() => props.night >= 0.22)

useRecurring(
  () => props.active && !props.paused,
  (first) => (props.often ? 3 + Math.random() * 3 : first ? 10 + Math.random() * 30 : nextPlaneDelay()),
  () => {
    if (!plane.value) plane.value = { ...makePlane(props.height), id: ++count }
  },
)

watch(
  () => props.rareEvent?.seq,
  () => {
    if (props.rareEvent?.kind === 'plane') {
      plane.value = { ...makePlane(props.height), id: ++count }
    }
  },
)
</script>

<template>
  <div class="planes" :class="{ paused }" aria-hidden="true">
    <span
      v-if="plane"
      :key="plane.id"
      class="plane"
      :style="{
        top: `${plane.y}px`,
        '--from': plane.toRight ? '-150px' : `${width + 150}px`,
        '--to': plane.toRight ? `${width + 150}px` : '-150px',
        animationDuration: often ? '13s' : `${plane.duration}s`,
      }"
      v-finished="() => (plane = null)"
    >
      <template v-if="nightMode">
        <i class="beacon" />
        <i class="strobe" />
      </template>
      <span v-else class="day-body" :class="{ flip: !plane.toRight }" :style="{ opacity: 1 - props.night * 2.5 }">
        <span class="contrail" />
        <svg width="15" height="9" viewBox="0 0 15 9">
          <path
            d="M1.5 4.2 L3.2 4 L0.8 1.5 L2.3 1.5 L5.2 3.9 L9.8 3.8 L7.4 0.8 L9.1 0.8 L12.2 3.8 L13.8 3.9 Q15 4.3 13.8 4.9 L9.5 5.1 L7.8 7.8 L6.3 7.8 L7.8 5.1 L2.2 5 Z"
            fill="#f7faff"
            fill-opacity="0.85"
          />
        </svg>
      </span>
    </span>
  </div>
</template>

<style scoped>
.planes {
  position: absolute;
  inset: 0;
  pointer-events: none;
  overflow: hidden;
}
.plane {
  position: absolute;
  left: 0;
  min-width: 10px;
  min-height: 4px;
  animation: cross linear forwards;
}
.beacon,
.strobe {
  position: absolute;
  top: 0;
  width: 3px;
  height: 3px;
  border-radius: 50%;
}
.beacon {
  left: 0;
  background: #ff5a5a;
  box-shadow: 0 0 6px 1px rgba(255, 90, 90, 0.8);
  animation: blink 1.3s steps(1) infinite;
}
.strobe {
  left: 7px;
  background: #fff;
  box-shadow: 0 0 6px 1px rgba(255, 255, 255, 0.9);
  animation: strobe 2.1s infinite;
}
.day-body {
  display: flex;
  align-items: center;
}
.day-body.flip {
  transform: scaleX(-1);
}
.contrail {
  display: block;
  width: 115px;
  height: 1.6px;
  margin-right: 2px;
  border-radius: 2px;
  background: linear-gradient(90deg, rgba(255, 255, 255, 0), rgba(255, 255, 255, 0.48));
}
@keyframes cross {
  from {
    transform: translateX(var(--from));
  }
  to {
    transform: translateX(var(--to));
  }
}
@keyframes blink {
  0% {
    opacity: 1;
  }
  50% {
    opacity: 0.15;
  }
}
@keyframes strobe {
  0%,
  8% {
    opacity: 1;
  }
  10%,
  100% {
    opacity: 0;
  }
}
.paused,
.paused * {
  animation-play-state: paused !important;
}
</style>
