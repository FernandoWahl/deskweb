<script setup lang="ts">
import { computed } from 'vue'
import { moonShadowOffset } from './geometry'

const props = defineProps<{
  size: number
  illumination: number
  phaseAngle: number
  latitude: number
  shadow: string
  glow?: boolean
}>()

const offset = computed(() => moonShadowOffset(props.size, props.illumination, props.phaseAngle, props.latitude))
</script>

<template>
  <span
    class="moon"
    aria-hidden="true"
    :style="{ width: `${size}px`, height: `${size}px`, boxShadow: glow ? '0 0 40px 6px rgba(241,238,228,0.25)' : 'none' }"
  >
    <span class="shadow" :style="{ width: `${size}px`, height: `${size}px`, left: `${offset}px`, background: shadow }" />
  </span>
</template>

<style scoped>
.moon {
  position: relative;
  display: inline-block;
  border-radius: 50%;
  overflow: hidden;
  background: #f1eee4;
}
.shadow {
  position: absolute;
  top: 0;
  border-radius: 50%;
}
</style>
