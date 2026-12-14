<wallpaper>
{
  "name": "Relógio clássico",
  "description": "Relógio minimalista com anéis sutis, data e etiqueta da tela e mesa ativa.",
  "category": "clock",
  "version": "1.0",
  "icon": "clock",
  "capabilities": [],
  "interactive": false,
  "options": {
    "clock": {
      "type": "toggle",
      "label": "Mostrar relógio",
      "default": true,
      "group": "Exibição"
    },
    "seconds": {
      "type": "toggle",
      "label": "Mostrar segundos",
      "default": false,
      "group": "Exibição",
      "when": { "clock": true }
    },
    "date": {
      "type": "toggle",
      "label": "Mostrar data",
      "default": true,
      "group": "Exibição"
    },
    "context": {
      "type": "toggle",
      "label": "Mostrar tela e mesa",
      "default": true,
      "group": "Exibição"
    }
  }
}
</wallpaper>

<script setup>
import { computed, onBeforeUnmount, ref } from 'vue'
import { fmt, t } from 'deskweb/format'

const props = defineProps({
  options: { type: Object, default: () => ({}) },
  context: { type: Object, default: null },
  format: { type: Object, default: null },
})

const now = ref(new Date())
const timer = window.setInterval(() => {
  now.value = new Date()
}, 1000)
onBeforeUnmount(() => window.clearInterval(timer))

const formatter = computed(() => props.format || fmt())
const timeParts = computed(() => formatter.value.timeParts(now.value))
const seconds = computed(() => String(now.value.getSeconds()).padStart(2, '0'))
const dateText = computed(() => {
  const text = formatter.value.date(now.value, 'long')
  return text ? text.charAt(0).toUpperCase() + text.slice(1) : ''
})

const screenName = computed(() => props.context?.screen?.name || '')
const spaceLabel = computed(() => {
  const s = props.context?.space
  if (!s) return ''
  if (s.fullscreen) return t('Tela cheia')
  if (s.index) {
    return s.count && s.count > 1
      ? t('Mesa {n} de {total}', { n: s.index, total: s.count })
      : t('Mesa {n}', { n: s.index })
  }
  return ''
})

const showClock = computed(() => props.options?.clock !== false)
const showSeconds = computed(() => Boolean(props.options?.seconds))
const showDate = computed(() => props.options?.date !== false)
const showContext = computed(() => props.options?.context !== false && (screenName.value || spaceLabel.value))
</script>

<template>
  <div class="classic-root">
    <div class="ring r1" aria-hidden="true" />
    <div class="ring r2" aria-hidden="true" />

    <main class="classic-main">
      <div v-if="showContext" class="chip">
        <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
          <rect x="3" y="4" width="18" height="12" rx="2" />
          <path d="M8 20h8M12 16v4" />
        </svg>
        <span v-if="screenName">{{ screenName }}</span>
        <span v-if="screenName && spaceLabel" class="dot" />
        <span v-if="spaceLabel">{{ spaceLabel }}</span>
      </div>

      <div v-if="showClock" class="time">
        <span class="hm">{{ timeParts.time }}</span>
        <span v-if="showSeconds" class="ss">{{ seconds }}</span>
        <span v-if="timeParts.period" class="period">{{ timeParts.period }}</span>
      </div>

      <div v-if="showDate" class="date">{{ dateText }}</div>
    </main>
  </div>
</template>

<style scoped>
.classic-root {
  position: relative;
  width: 100%;
  height: 100%;
  overflow: hidden;
  background: #0e1116;
  color: #f4f4f5;
  font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", Inter, sans-serif;
  -webkit-font-smoothing: antialiased;
}
.ring {
  position: absolute;
  left: 50%;
  top: 46%;
  border-radius: 50%;
  transform: translate(-50%, -50%);
  pointer-events: none;
}
.r1 {
  width: 100vmin;
  height: 100vmin;
  border: 1px solid rgba(255, 255, 255, 0.05);
}
.r2 {
  width: 69vmin;
  height: 69vmin;
  border: 1px solid rgba(255, 255, 255, 0.07);
}
.classic-main {
  position: absolute;
  inset: 0;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 1.6vh;
  padding-bottom: 6vh;
}
.chip {
  display: flex;
  align-items: center;
  gap: 10px;
  padding: 7px 14px;
  border-radius: 999px;
  background: rgba(255, 255, 255, 0.07);
  border: 1px solid rgba(255, 255, 255, 0.1);
  font-size: clamp(12px, 1vw, 16px);
  color: #d4d4d8;
}
.dot {
  width: 4px;
  height: 4px;
  border-radius: 2px;
  background: #71717a;
}
.time {
  display: flex;
  align-items: baseline;
  gap: 0.8vw;
  font-variant-numeric: tabular-nums;
}
.hm {
  font-size: clamp(96px, 15.3vw, 320px);
  line-height: 1;
  font-weight: 200;
  letter-spacing: -0.045em;
}
.ss {
  font-size: clamp(28px, 3.9vw, 84px);
  font-weight: 300;
  color: #a1a1aa;
}
.period {
  font-size: clamp(24px, 3vw, 64px);
  font-weight: 300;
  color: #a1a1aa;
}
.date {
  font-size: clamp(16px, 1.8vw, 38px);
  font-weight: 300;
  color: #d4d4d8;
}
</style>
