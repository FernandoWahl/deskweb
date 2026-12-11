<script setup lang="ts">
import { fmt } from '../../i18n/format'
import { computed, onBeforeUnmount, ref } from 'vue'
import type { WidgetProps } from '../registry'

// Relógio: a hora cresce com o tamanho do widget; a data aparece a partir de 2 linhas ou em widget largo.
const props = defineProps<WidgetProps>()
const now = ref(new Date())
const timer = window.setInterval(() => (now.value = new Date()), 1000)
onBeforeUnmount(() => window.clearInterval(timer))

const time = computed(() => fmt().timeParts(now.value))
const date = computed(() => {
  const text = fmt().date(now.value, 'long')
  return text.charAt(0).toUpperCase() + text.slice(1)
})
const showDate = computed(() => props.size.rows >= 2 || props.size.cols >= 3)
</script>

<template>
  <div class="card clock">
    <div class="time">{{ time.time }}<small v-if="time.period" class="period">{{ time.period }}</small></div>
    <div v-if="showDate" class="date">{{ date }}</div>
  </div>
</template>
