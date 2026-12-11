<script setup lang="ts">
import { fmt } from '../i18n/format'
import { t } from '../i18n/messages'
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import type { SystemSnapshot } from '../deskweb/types'
import PanelCard from './PanelCard.vue'
import { alertsFor, cpuHighSince, pushSample, sampleOf, type PanelOptions, type Sample } from './panel'

/** `place` = "Tela 1" etc., mostrado sob a data na coluna à direita. */
const props = defineProps<{ options: PanelOptions; snapshot: SystemSnapshot; place?: string }>()

// Relógio
const now = ref(new Date())
const timer = window.setInterval(() => (now.value = new Date()), 1000)
onBeforeUnmount(() => window.clearInterval(timer))
const time = computed(() => fmt().timeParts(now.value))
const date = computed(() => {
  const text = fmt().date(now.value, 'long')
  return text.charAt(0).toUpperCase() + text.slice(1)
})

// Histórico do último minuto e alertas, a cada leitura nova.
const history = ref<Sample[]>([])
const cpuSince = ref<number | null>(null)
const received = ref(false)
watch(
  () => props.snapshot,
  (snapshot) => {
    if (!snapshot || Object.keys(snapshot).length === 0) return
    const t = Date.now()
    received.value = true
    history.value = pushSample(history.value, sampleOf(snapshot, t))
    cpuSince.value = cpuHighSince(cpuSince.value, snapshot.cpu?.usage, t)
  },
  { immediate: true },
)
const alerts = computed(() => (props.options.alerts ? alertsFor(props.snapshot, cpuSince.value, Date.now()) : {}))

const column = computed(() => props.options.layout === 'column')
// 1 a 4 cartões numa linha; 5 e 6 em 3 colunas (3 + 3); 7 e 8 em 4.
const columns = computed(() => {
  const n = Math.max(1, props.options.groups.length)
  return n <= 4 ? n : n <= 6 ? 3 : 4
})
const updated = computed(() => {
  const at = props.snapshot.updatedAt
  return at ? fmt().time(at, { seconds: true }) : ''
})
</script>

<template>
  <main class="panel" :class="options.layout">
    <div v-if="options.clock && column" class="clock corner">
      <div class="time">{{ time.time }}<small v-if="time.period" class="period">{{ time.period }}</small></div>
      <div class="date">{{ date }}</div>
      <div v-if="place" class="place">{{ place }}</div>
    </div>
    <section class="wrap">
      <div v-if="options.clock && !column" class="clock">
        <div class="time">{{ time.time }}<small v-if="time.period" class="period">{{ time.period }}</small></div>
        <div class="date">{{ date }}</div>
      </div>

      <p v-if="options.groups.length === 0" class="none">{{ t('Nenhum cartão ligado. Escolha as informações nos Ajustes do DeskWeb.') }}</p>
      <div v-else class="cards" :style="{ '--columns': column ? 1 : columns }">
        <PanelCard
          v-for="group in options.groups"
          :key="group"
          :group="group"
          :snapshot="snapshot"
          :history="history"
          :charts="options.charts"
          :alert="alerts[group]"
          :received="received"
          :compact="column && options.groups.length > 3"
        />
      </div>
      <footer v-if="updated">{{ t('Atualizado às {time}', { time: updated }) }}</footer>
    </section>
  </main>
</template>

<style scoped>
.panel {
  position: fixed;
  inset: 0;
  overflow: hidden;
  color: #f4f4f5;
  background:
    radial-gradient(1200px 700px at 20% -10%, rgba(10, 132, 255, 0.14), transparent 60%),
    radial-gradient(900px 600px at 110% 110%, rgba(191, 90, 242, 0.1), transparent 60%),
    linear-gradient(180deg, #0b0d12, #05060a);
  font-family: Inter, -apple-system, sans-serif;
  -webkit-font-smoothing: antialiased;
}
.wrap {
  position: absolute;
  inset: 0;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: clamp(24px, 4vh, 48px);
  padding: 96px 64px 72px;
}
.column .wrap {
  left: auto;
  width: clamp(320px, 26vw, 400px);
  align-items: stretch;
  justify-content: flex-start;
  gap: 16px;
  padding: 120px 64px 32px 0;
  overflow: hidden;
}
.clock.corner { position: absolute; left: 64px; top: 56px; text-align: left; }
.corner .time { font-size: clamp(80px, 8vw, 120px); }
.corner .date { font-size: 20px; color: rgba(255, 255, 255, 0.85); }
.place { margin-top: 6px; font-size: 14px; color: rgba(255, 255, 255, 0.6); }
.clock { text-align: center; }
.time {
  font-size: clamp(64px, 9vw, 132px);
  font-weight: 200;
  letter-spacing: -0.03em;
  line-height: 1;
  font-variant-numeric: tabular-nums;
}
.date { margin-top: 8px; font-size: 17px; color: rgba(255, 255, 255, 0.6); }
.cards {
  display: grid;
  grid-template-columns: repeat(var(--columns), clamp(220px, 19vw, 320px));
  gap: 16px;
}
.column .cards { grid-template-columns: 1fr; gap: 16px; }
.none { color: rgba(255, 255, 255, 0.55); font-size: 15px; }
footer { font-size: 12px; color: rgba(255, 255, 255, 0.35); }
.column footer { text-align: right; }
/* AM/PM do relógio de 12 h: menor, ao lado da hora. */
.period { font-size: 0.32em; margin-left: 0.18em; letter-spacing: 0.02em; font-weight: 400; opacity: 0.8; }
</style>
