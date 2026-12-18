<script setup lang="ts">
// Régua dos próximos 7 dias (opção A do design): curva de temperatura, chance de chuva e uma agulha que se arrasta.
// A hora escolhida sobe por `v-model:index` (0 = agora); a cena mostra o céu e o tempo dela.
import { computed } from 'vue'
import { fmt } from '../i18n/format'
import { t } from '../i18n/messages'
import { formatClock } from './text'
import { timelineChart, type TimelineDay, type TimelineHour } from './forecast'

const props = defineProps<{
  hours: TimelineHour[]
  days: TimelineDay[]
  index: number
}>()
const emit = defineEmits<{ 'update:index': [value: number] }>()

const chart = computed(() => timelineChart(props.hours))
const last = computed(() => Math.max(props.hours.length - 1, 0))
const selected = computed(() => props.hours[Math.min(props.index, last.value)] ?? null)
const pct = (i: number) => ((i + 0.5) / Math.max(props.hours.length, 1)) * 100

function weekday(date: Date): string {
  try {
    return new Intl.DateTimeFormat(fmt().locale, { weekday: 'short' }).format(date).replace('.', '')
  } catch {
    return new Intl.DateTimeFormat('pt-BR', { weekday: 'short' }).format(date).replace('.', '')
  }
}
const capitalize = (text: string) => text.charAt(0).toLocaleUpperCase() + text.slice(1)
const dayName = (date: Date, first: boolean) => (first ? t('Hoje') : capitalize(weekday(date)))

const dayLabels = computed(() =>
  props.days.map((d, i) => ({
    key: d.key,
    name: dayName(d.date, i === 0),
    // Pedaço de dia com poucas horas (o começo de hoje à noite, o fim do sétimo dia): só a linha, sem texto.
    showText: d.span >= 5,
    range: d.max != null && d.min != null ? `${fmt().temperature(d.max, { unit: false })} ${fmt().temperature(d.min, { unit: false })}` : '',
    current: selected.value ? props.index >= d.start && props.index < d.start + d.span : false,
    style: { left: `${(d.start / props.hours.length) * 100}%`, width: `${(d.span / props.hours.length) * 100}%` },
  })),
)

const reading = computed(() => {
  const h = selected.value
  if (!h) return ''
  const day = props.days.findIndex((d) => props.index >= d.start && props.index < d.start + d.span)
  return [
    `${dayName(h.date, day === 0)} ${formatClock(h.date)}`,
    fmt().temperature(h.temperature),
    t('{n}% de chuva', { n: Math.round(h.precipitationProbability) }),
  ].join(' · ')
})
// O balão acompanha a agulha, sem passar das pontas da régua.
const bubbleLeft = computed(() => `clamp(110px, ${pct(props.index)}%, calc(100% - 110px))`)

function onInput(event: Event) {
  emit('update:index', Number((event.target as HTMLInputElement).value))
}
</script>

<template>
  <div class="timeline">
    <div class="days">
      <div v-for="d in dayLabels" :key="d.key" class="day" :class="{ current: d.current }" :style="d.style">
        <template v-if="d.showText">
          <b>{{ d.name }}</b>
          <span class="range">{{ d.range }}</span>
        </template>
      </div>
      <button v-if="index > 0" type="button" class="now" @click="emit('update:index', 0)">{{ t('Agora') }}</button>
    </div>
    <div class="chart">
      <svg class="plot" :viewBox="`0 0 ${chart.width} ${chart.height}`" preserveAspectRatio="none" aria-hidden="true">
        <path :d="chart.rain" class="rain" />
        <path :d="chart.midnights" class="midnight" />
        <polyline :points="chart.temperature" class="temp" />
      </svg>
      <div class="needle" :style="{ left: `${pct(index)}%` }" />
      <input
        class="scrub"
        type="range"
        min="0"
        :max="last"
        step="1"
        :value="index"
        :aria-label="t('Hora da previsão')"
        :aria-valuetext="reading"
        @input="onInput"
      />
    </div>
    <div class="bubble" :style="{ left: bubbleLeft }">{{ reading }}</div>
  </div>
</template>

<style scoped>
.timeline {
  position: absolute;
  z-index: 2;
  left: 64px;
  right: 64px;
  height: 112px;
}
.days {
  position: relative;
  height: 24px;
  font-size: 12px;
  text-shadow: 0 1px 8px rgba(0, 0, 0, 0.4);
}
.day {
  position: absolute;
  top: 0;
  bottom: 0;
  box-sizing: border-box;
  display: flex;
  align-items: center;
  gap: 6px;
  padding-left: 10px;
  white-space: nowrap;
  overflow: hidden;
  opacity: 0.72;
}
.day.current {
  opacity: 1;
}
.day b {
  font-weight: 600;
  text-transform: capitalize;
}
.range {
  opacity: 0.85;
  font-variant-numeric: tabular-nums;
}
.now {
  position: absolute;
  right: 0;
  top: -6px;
  font: inherit;
  font-size: 12px;
  color: #fff;
  cursor: pointer;
  padding: 5px 12px;
  border-radius: 999px;
  background: rgba(255, 255, 255, 0.16);
  border: 1px solid rgba(255, 255, 255, 0.24);
}
.chart {
  position: relative;
  height: 80px;
  margin-top: 8px;
  border-radius: 14px;
  background: rgba(8, 16, 28, 0.32);
  border: 1px solid rgba(255, 255, 255, 0.16);
  overflow: hidden;
}
.plot {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
}
.rain {
  fill: #7cc4ff;
  opacity: 0.6;
}
.midnight {
  stroke: rgba(255, 255, 255, 0.22);
  stroke-width: 1;
  vector-effect: non-scaling-stroke;
}
.temp {
  fill: none;
  stroke: #fff;
  stroke-width: 2;
  stroke-linejoin: round;
  vector-effect: non-scaling-stroke;
}
.needle {
  position: absolute;
  top: 0;
  bottom: 0;
  width: 3px;
  margin-left: -1.5px;
  border-radius: 3px;
  background: #fff;
  pointer-events: none;
}
.chart:focus-within .needle {
  box-shadow: 0 0 0 4px rgba(255, 255, 255, 0.4);
}
.scrub {
  -webkit-appearance: none;
  appearance: none;
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  margin: 0;
  background: transparent;
  opacity: 0;
  cursor: ew-resize;
}
.bubble {
  position: absolute;
  top: -46px;
  transform: translateX(-50%);
  white-space: nowrap;
  padding: 6px 12px;
  border-radius: 10px;
  background: rgba(255, 255, 255, 0.94);
  color: #14202e;
  font-size: 13px;
  font-weight: 500;
  font-variant-numeric: tabular-nums;
  box-shadow: 0 4px 14px rgba(0, 0, 0, 0.25);
  pointer-events: none;
}
</style>
