<script setup lang="ts">
import { ref } from 'vue'
import { makePlane, nextPlaneDelay, type Plane } from './meteors'
import { useRecurring } from './recurring'

const props = defineProps<{
  active: boolean
  paused: boolean
  width: number
  height: number
  /** `?meteors=often`: um avião a cada poucos segundos, para ver o efeito. */
  often?: boolean
}>()

const plane = ref<(Plane & { id: number }) | null>(null)
let count = 0

useRecurring(
  () => props.active && !props.paused,
  (first) => (props.often ? 3 + Math.random() * 3 : first ? 10 + Math.random() * 30 : nextPlaneDelay()),
  () => {
    if (!plane.value) plane.value = { ...makePlane(props.height), id: ++count }
  },
)
</script>

<template>
  <div class="planes" aria-hidden="true">
    <span
      v-if="plane"
      :key="plane.id"
      class="plane"
      :style="{
        top: `${plane.y}px`,
        '--from': plane.toRight ? '-24px' : `${width + 24}px`,
        '--to': plane.toRight ? `${width + 24}px` : '-24px',
        animationDuration: often ? '12s' : `${plane.duration}s`,
      }"
      @animationend.self="plane = null"
    >
      <i class="beacon" />
      <i class="strobe" />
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
  width: 10px;
  height: 4px;
  animation: cross linear forwards;
}
.plane i {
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
</style>
