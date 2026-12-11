<script setup lang="ts">
import { t } from '../../i18n/messages'
import { computed, ref, watch } from 'vue'
import { formatPercent } from '../../deskweb/format'
import { pushSample, sampleOf, series, sparkPath, type Sample } from '../../panel/panel'
import type { WidgetProps } from '../registry'

// CPU: uso total, apps · sistema e, com 2 linhas ou mais, o gráfico do último minuto.
const props = defineProps<WidgetProps>()
const history = ref<Sample[]>([])
watch(
  () => props.system,
  (system) => {
    if (system?.cpu) history.value = pushSample(history.value, sampleOf(system, Date.now()))
  },
  { immediate: true },
)
const cpu = computed(() => props.system?.cpu)
const W = 240
const H = 60
const line = computed(() => sparkPath(series(history.value, 'cpu'), W, H, 100))
const area = computed(() => (line.value ? `${line.value} L${W} ${H} L0 ${H} Z` : ''))
const tall = computed(() => props.size.rows >= 2)
</script>

<template>
  <div class="card cpu" :class="{ tall }">
    <header><span class="dot" />CPU</header>
    <template v-if="cpu">
      <div class="big">{{ Math.round(cpu.usage) }}<small>%</small></div>
      <div class="sub">{{ t('Apps {user} · Sistema {system}', { user: formatPercent(cpu.user), system: formatPercent(cpu.system) }) }}</div>
      <svg v-if="tall" class="spark" :viewBox="`0 0 ${W} ${H}`" preserveAspectRatio="none" aria-hidden="true">
        <path v-if="area" :d="area" fill="rgba(10, 132, 255, 0.22)" />
        <path v-if="line" :d="line" fill="none" stroke="#0a84ff" stroke-width="1.6" vector-effect="non-scaling-stroke" />
      </svg>
    </template>
    <p v-else class="empty">{{ t('Ligue a CPU em Monitoramento.') }}</p>
  </div>
</template>
