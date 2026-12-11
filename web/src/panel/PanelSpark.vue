<script setup lang="ts">
import { computed } from 'vue'
import { sparkPath } from './panel'

// Linha do último minuto; `second` desenha uma segunda série tracejada (upload, escrita).
const props = defineProps<{ values: number[]; second?: number[]; color: string; max?: number }>()
const W = 240
const H = 44
const top = computed(() => props.max ?? Math.max(...props.values, ...(props.second ?? []), 1))
const line = computed(() => sparkPath(props.values, W, H, top.value))
const area = computed(() => (line.value ? `${line.value} L${W} ${H} L0 ${H} Z` : ''))
const line2 = computed(() => (props.second ? sparkPath(props.second, W, H, top.value) : ''))
const id = `g${Math.random().toString(36).slice(2, 8)}`
</script>

<template>
  <svg class="spark" :viewBox="`0 0 ${W} ${H}`" preserveAspectRatio="none" aria-hidden="true">
    <defs>
      <linearGradient :id="id" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" :stop-color="color" stop-opacity="0.28" />
        <stop offset="1" :stop-color="color" stop-opacity="0" />
      </linearGradient>
    </defs>
    <path v-if="area" :d="area" :fill="`url(#${id})`" />
    <path v-if="line" :d="line" fill="none" :stroke="color" stroke-width="1.6" vector-effect="non-scaling-stroke" stroke-linejoin="round" />
    <path v-if="line2" :d="line2" fill="none" :stroke="color" stroke-opacity="0.6" stroke-width="1.2" stroke-dasharray="3 3" vector-effect="non-scaling-stroke" />
  </svg>
</template>

<style scoped>
.spark {
  display: block;
  width: 100%;
  height: 44px;
  margin-top: auto;
}
</style>
