<wallpaper>
{
  "name": "Painel do Mac",
  "description": "Painel ao vivo de CPU, memória, rede, disco, bateria, GPU, sistema e atividade com gráficos e alertas.",
  "category": "system",
  "version": "1.0",
  "icon": "gauge.with.dots.needle.67percent",
  "capabilities": ["system", "network"],
  "interactive": false,
  "options": {
    "groups": {
      "type": "multiselect",
      "label": "Cartões visíveis",
      "default": ["cpu", "memory", "network", "disk", "power", "system"],
      "group": "Conteúdo",
      "choices": [
        { "value": "cpu", "label": "CPU" },
        { "value": "memory", "label": "Memória" },
        { "value": "network", "label": "Rede" },
        { "value": "disk", "label": "Disco" },
        { "value": "power", "label": "Energia" },
        { "value": "gpu", "label": "GPU" },
        { "value": "system", "label": "Sistema" },
        { "value": "activity", "label": "Uso" }
      ]
    },
    "layout": {
      "type": "select",
      "label": "Disposição",
      "default": "grid",
      "group": "Layout",
      "choices": [
        { "value": "grid", "label": "Grade centralizada" },
        { "value": "column", "label": "Coluna à direita" }
      ]
    },
    "clock": {
      "type": "toggle",
      "label": "Mostrar relógio",
      "default": true,
      "group": "Layout"
    },
    "charts": {
      "type": "toggle",
      "label": "Mostrar gráficos",
      "default": true,
      "group": "Visual"
    },
    "alerts": {
      "type": "toggle",
      "label": "Destacar alertas",
      "default": true,
      "group": "Visual",
      "help": "Realça CPU alta, pressão de memória e bateria baixa."
    }
  }
}
</wallpaper>

<script setup>
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { fmt, formatBytes, formatDuration, formatPercent, formatRate, t } from 'deskweb/format'

const props = defineProps({
  options: { type: Object, default: () => ({}) },
  system: { type: Object, default: () => ({}) },
  context: { type: Object, default: null },
  format: { type: Object, default: null },
})

const PANEL_GROUPS = ['cpu', 'memory', 'network', 'disk', 'power', 'gpu', 'system', 'activity']
const GROUP_TITLES = {
  cpu: 'CPU',
  memory: 'Memória',
  network: 'Rede',
  disk: 'Disco',
  power: 'Energia',
  gpu: 'GPU',
  system: 'Sistema',
  activity: 'Uso',
}
const GROUP_TINTS = {
  cpu: '#0a84ff',
  memory: '#bf5af2',
  network: '#30d1bf',
  disk: '#ff9f0a',
  power: '#34d64a',
  gpu: '#ff375f',
  system: '#99999e',
  activity: '#ffd60a',
}
const PRESSURE = { normal: 'Pressão normal', warning: 'Sob pressão', critical: 'Pressão crítica' }
const THERMAL = { fair: 'Morno', serious: 'Quente', critical: 'Muito quente' }
const CONNECTION = { wifi: 'Wi-Fi', ethernet: 'Cabo', cellular: 'Celular', other: 'Conectado', none: 'Sem rede' }

const now = ref(new Date())
const timer = window.setInterval(() => {
  now.value = new Date()
}, 1000)
onBeforeUnmount(() => window.clearInterval(timer))

const formatter = computed(() => props.format || fmt())
const time = computed(() => formatter.value.timeParts(now.value))
const date = computed(() => {
  const text = formatter.value.date(now.value, 'long')
  return text ? text.charAt(0).toUpperCase() + text.slice(1) : ''
})
const place = computed(() =>
  props.context?.screen ? `${props.context.screen.name} · ${t('Tela {n}', { n: props.context.screen.index })}` : '',
)

const groups = computed(() => {
  const raw = props.options?.groups
  if (!Array.isArray(raw)) return ['cpu', 'memory', 'network', 'disk', 'power', 'system']
  const wanted = new Set(raw)
  return PANEL_GROUPS.filter((g) => wanted.has(g))
})
const layout = computed(() => (props.options?.layout === 'column' ? 'column' : 'grid'))
const showClock = computed(() => props.options?.clock !== false)
const showCharts = computed(() => props.options?.charts !== false)
const showAlerts = computed(() => props.options?.alerts !== false)
const column = computed(() => layout.value === 'column')
const columns = computed(() => {
  const n = Math.max(1, groups.value.length)
  return n <= 4 ? n : n <= 6 ? 3 : 4
})

const history = ref([])
const cpuSince = ref(null)
const received = ref(false)

watch(
  () => props.system,
  (snap) => {
    if (!snap || Object.keys(snap).length === 0) return
    const ts = Date.now()
    received.value = true
    const sample = {
      t: ts,
      cpu: snap.cpu?.usage,
      memory: snap.memory && snap.memory.total > 0 ? (snap.memory.used / snap.memory.total) * 100 : undefined,
      down: snap.network?.download,
      up: snap.network?.upload,
      read: snap.disk?.read,
      write: snap.disk?.write,
      gpu: snap.gpu?.usage,
    }
    history.value = [...history.value, sample].filter((s) => ts - s.t <= 60_000)
    const usage = snap.cpu?.usage
    if (usage == null || usage <= 85) cpuSince.value = null
    else if (cpuSince.value == null) cpuSince.value = ts
  },
  { immediate: true },
)

const alerts = computed(() => {
  if (!showAlerts.value) return {}
  const snap = props.system || {}
  const out = {}
  if (cpuSince.value != null && Date.now() - cpuSince.value >= 60_000) {
    out.cpu = t('Alta há {n} min', { n: Math.max(1, Math.floor((Date.now() - cpuSince.value) / 60_000)) })
  }
  const pressure = snap.memory?.pressure
  if (pressure === 'warning') out.memory = t('Sob pressão')
  if (pressure === 'critical') out.memory = t('Pressão crítica')
  const power = snap.power
  if (power?.hasBattery && power.percent != null && power.percent < 20 && !power.pluggedIn) {
    out.power = t('Bateria fraca')
  }
  return out
})

const updated = computed(() => {
  const at = props.system?.updatedAt
  return at ? formatter.value.time(at, { seconds: true }) : ''
})

function seriesOf(key) {
  return history.value.map((s) => s[key]).filter((v) => typeof v === 'number' && Number.isFinite(v))
}

function sparkPath(values, width, height, max) {
  if (values.length < 2) return ''
  const top = Math.max(max ?? Math.max(...values), 1e-9)
  const step = width / (values.length - 1)
  return values
    .map((v, i) => {
      const y = height - (Math.min(Math.max(v, 0), top) / top) * height
      return `${i === 0 ? 'M' : 'L'}${(i * step).toFixed(1)} ${y.toFixed(1)}`
    })
    .join(' ')
}

function sparkPaths(primaryKey, secondaryKey, max) {
  const a = seriesOf(primaryKey)
  const b = secondaryKey ? seriesOf(secondaryKey) : []
  const top = max ?? Math.max(...a, ...b, 1)
  const line = sparkPath(a, 240, 36, top)
  const area = line ? `${line} L240 36 L0 36 Z` : ''
  const second = secondaryKey ? sparkPath(b, 240, 36, top) : ''
  return { line, area, second }
}

function wifiBars(rssi) {
  if (rssi == null) return 0
  if (rssi >= -55) return 4
  if (rssi >= -67) return 3
  if (rssi >= -75) return 2
  if (rssi >= -85) return 1
  return 0
}

function tintFor(group) {
  return alerts.value[group] ? '#ff9f0a' : GROUP_TINTS[group]
}

function titleFor(group) {
  return t(GROUP_TITLES[group] || group)
}

const cpu = computed(() => props.system?.cpu)
const memory = computed(() => props.system?.memory)
const network = computed(() => props.system?.network)
const disk = computed(() => props.system?.disk)
const power = computed(() => props.system?.power)
const gpu = computed(() => props.system?.gpu)
const sys = computed(() => props.system?.system)
const activity = computed(() => props.system?.activity)

const memoryPercent = computed(() => (memory.value && memory.value.total > 0 ? (memory.value.used / memory.value.total) * 100 : 0))
const diskPercent = computed(() => (disk.value && disk.value.total > 0 ? (disk.value.used / disk.value.total) * 100 : 0))
const coresLabel = computed(() => {
  const c = cpu.value
  if (!c) return ''
  const split = c.performanceCores && c.efficiencyCores ? ` (${c.performanceCores}P + ${c.efficiencyCores}E)` : ''
  return t('{count} núcleos{split}', { count: c.count, split })
})
const loadLabel = computed(() => {
  const value = cpu.value?.load?.[0]
  return value == null ? '—' : formatter.value.number(value, { maximumFractionDigits: 2 })
})
const netLine = computed(() => {
  const n = network.value
  if (!n) return ''
  if (!n.online) return t('Sem conexão')
  return [CONNECTION[n.type] ? t(CONNECTION[n.type]) : n.type, n.localIP, n.vpn ? 'VPN' : ''].filter(Boolean).join(' · ')
})
const powerLine = computed(() => {
  const p = power.value
  if (!p) return ''
  if (!p.hasBattery) return t('Sem bateria · na tomada')
  const dur = p.timeRemaining != null && p.timeRemaining > 0 ? formatDuration(p.timeRemaining * 60) : ''
  if (p.charging) return dur ? t('Carregando · {time} até completar', { time: dur }) : t('Carregando')
  if (p.pluggedIn) return t('Na tomada')
  return dur ? t('Na bateria · {time} restantes', { time: dur }) : t('Na bateria')
})
const idleLabel = computed(() => {
  const a = activity.value
  if (!a) return ''
  return a.idle < 60 ? t('Em uso agora') : t('Sem uso há {time}', { time: formatDuration(a.idle) })
})
const volumeLabel = computed(() => {
  const a = activity.value
  if (a?.volume == null) return ''
  return a.muted ? t('Mudo') : t('Volume {n}%', { n: a.volume })
})
</script>

<template>
  <main class="panel" :class="layout">
    <div v-if="showClock && column" class="clock corner">
      <div class="time">{{ time.time }}<small v-if="time.period" class="period">{{ time.period }}</small></div>
      <div class="date">{{ date }}</div>
      <div v-if="place" class="place">{{ place }}</div>
    </div>

    <section class="wrap">
      <div v-if="showClock && !column" class="clock">
        <div class="time">{{ time.time }}<small v-if="time.period" class="period">{{ time.period }}</small></div>
        <div class="date">{{ date }}</div>
      </div>

      <p v-if="groups.length === 0" class="none">
        {{ t('Nenhum cartão ligado. Escolha as informações nos Ajustes do DeskWeb.') }}
      </p>

      <div v-else class="cards" :style="{ '--columns': column ? 1 : columns }">
        <article
          v-for="group in groups"
          :key="group"
          class="card"
          :class="{ alert: !!alerts[group], compact: column && groups.length > 3 }"
          :style="{ '--tint': tintFor(group) }"
        >
          <header>
            <span class="dot" />
            <span class="title">{{ titleFor(group) }}</span>
            <span v-if="alerts[group]" class="badge">{{ alerts[group] }}</span>
          </header>

          <p v-if="!system || system[group] == null" class="empty">
            {{ t(received ? 'Coleta desligada no Monitoramento' : 'Aguardando dados…') }}
          </p>

          <template v-else-if="group === 'cpu' && cpu">
            <div class="big">{{ Math.round(cpu.usage) }}<small class="unit">%</small> <small>{{ t('uso total') }}</small></div>
            <svg v-if="showCharts" class="spark" viewBox="0 0 240 36" preserveAspectRatio="none" aria-hidden="true">
              <path v-if="sparkPaths('cpu', null, 100).area" :d="sparkPaths('cpu', null, 100).area" :fill="tintFor('cpu')" fill-opacity="0.16" />
              <path v-if="sparkPaths('cpu', null, 100).line" :d="sparkPaths('cpu', null, 100).line" :stroke="tintFor('cpu')" fill="none" stroke-width="1.6" stroke-linejoin="round" stroke-linecap="round" />
            </svg>
            <div v-if="!(column && groups.length > 3)" class="cores">
              <span v-for="(core, i) in cpu.cores" :key="i" :style="{ height: `${Math.max(8, core)}%` }" />
            </div>
            <div class="kv"><span>{{ t('Apps · sistema') }}</span><b>{{ formatPercent(cpu.user) }} · {{ formatPercent(cpu.system) }}</b></div>
            <div v-if="!(column && groups.length > 3)" class="kv">
              <span>{{ coresLabel }}</span>
              <b>{{ t('carga {load}', { load: loadLabel }) }}<template v-if="THERMAL[cpu.thermal]"> · {{ t(THERMAL[cpu.thermal]) }}</template></b>
            </div>
          </template>

          <template v-else-if="group === 'memory' && memory">
            <div class="ring-row">
              <svg class="ring" viewBox="0 0 80 80" aria-hidden="true">
                <circle cx="40" cy="40" r="34" class="track" />
                <circle cx="40" cy="40" r="34" class="fill" :stroke-dasharray="`${(memoryPercent / 100) * 213.6} 213.6`" />
                <text x="40" y="46" text-anchor="middle">{{ Math.round(memoryPercent) }}%</text>
              </svg>
              <div>
                <div class="big mid">{{ formatBytes(memory.used) }} <small>{{ t('de {total}', { total: formatBytes(memory.total, 0) }) }}</small></div>
                <span v-if="!alerts.memory" class="chip" :class="memory.pressure">● {{ PRESSURE[memory.pressure] ? t(PRESSURE[memory.pressure]) : memory.pressure }}</span>
              </div>
            </div>
            <div class="kv"><span>{{ t('Apps') }}</span><b>{{ formatBytes(memory.app) }}</b></div>
            <div class="kv"><span>{{ t('Fixa · comprimida') }}</span><b>{{ formatBytes(memory.wired) }} · {{ formatBytes(memory.compressed) }}</b></div>
            <div v-if="!(column && groups.length > 3)" class="kv">
              <span>{{ t('Swap') }}</span>
              <b>{{ t('{used} de {total}', { used: formatBytes(memory.swapUsed), total: formatBytes(memory.swapTotal, 0) }) }}</b>
            </div>
          </template>

          <template v-else-if="group === 'network' && network">
            <div class="rates">
              <div><span class="caption">{{ t('↓ Download') }}</span><div class="big mid">{{ formatRate(network.download) }}</div></div>
              <div><span class="caption">{{ t('↑ Upload') }}</span><div class="big mid">{{ formatRate(network.upload) }}</div></div>
            </div>
            <svg v-if="showCharts" class="spark" viewBox="0 0 240 36" preserveAspectRatio="none" aria-hidden="true">
              <path v-if="sparkPaths('down', 'up').area" :d="sparkPaths('down', 'up').area" :fill="tintFor('network')" fill-opacity="0.16" />
              <path v-if="sparkPaths('down', 'up').second" :d="sparkPaths('down', 'up').second" :stroke="tintFor('network')" stroke-opacity="0.45" stroke-dasharray="3 3" fill="none" stroke-width="1.3" />
              <path v-if="sparkPaths('down', 'up').line" :d="sparkPaths('down', 'up').line" :stroke="tintFor('network')" fill="none" stroke-width="1.6" stroke-linejoin="round" stroke-linecap="round" />
            </svg>
            <div class="sub">
              <span v-if="network.type === 'wifi' && network.online" class="wifi" :title="`${network.wifi?.rssi ?? ''} dBm`">
                <i v-for="n in 4" :key="n" :class="{ on: n <= wifiBars(network.wifi?.rssi) }" :style="{ height: `${n * 25}%` }" />
              </span>
              {{ netLine }}<template v-if="network.wifi && network.type === 'wifi'"> · {{ network.wifi.rssi }} dBm</template>
            </div>
          </template>

          <template v-else-if="group === 'disk' && disk">
            <div class="big">{{ formatBytes(disk.free, 0) }} <small>{{ t('livres de {total}', { total: formatBytes(disk.total, 0) }) }}</small></div>
            <div class="bar"><span :style="{ width: `${diskPercent}%` }" /></div>
            <div class="meta">{{ t('Leitura {read} · Escrita {write}', { read: formatRate(disk.read), write: formatRate(disk.write) }) }}</div>
            <svg v-if="showCharts" class="spark" viewBox="0 0 240 36" preserveAspectRatio="none" aria-hidden="true">
              <path v-if="sparkPaths('read', 'write').area" :d="sparkPaths('read', 'write').area" :fill="tintFor('disk')" fill-opacity="0.16" />
              <path v-if="sparkPaths('read', 'write').second" :d="sparkPaths('read', 'write').second" :stroke="tintFor('disk')" stroke-opacity="0.45" stroke-dasharray="3 3" fill="none" stroke-width="1.3" />
              <path v-if="sparkPaths('read', 'write').line" :d="sparkPaths('read', 'write').line" :stroke="tintFor('disk')" fill="none" stroke-width="1.6" stroke-linejoin="round" stroke-linecap="round" />
            </svg>
          </template>

          <template v-else-if="group === 'power' && power">
            <div class="big battery-row">
              <span v-if="power.hasBattery" class="battery" :class="{ low: (power.percent ?? 100) < 20 }">
                <span :style="{ width: `${power.percent ?? 0}%` }" />
              </span>
              {{ power.hasBattery ? formatPercent(power.percent) : t('Tomada') }}
            </div>
            <div class="sub">{{ powerLine }}</div>
            <div v-if="power.lowPowerMode" class="sub"><span class="chip warning">{{ t('Pouca Energia') }}</span></div>
          </template>

          <template v-else-if="group === 'gpu' && gpu">
            <div class="big">{{ gpu.usage != null ? formatPercent(gpu.usage) : t('Indisponível') }}</div>
            <div class="sub">{{ t('Uso da GPU') }}</div>
            <svg v-if="showCharts && gpu.usage != null" class="spark" viewBox="0 0 240 36" preserveAspectRatio="none" aria-hidden="true">
              <path v-if="sparkPaths('gpu', null, 100).area" :d="sparkPaths('gpu', null, 100).area" :fill="tintFor('gpu')" fill-opacity="0.16" />
              <path v-if="sparkPaths('gpu', null, 100).line" :d="sparkPaths('gpu', null, 100).line" :stroke="tintFor('gpu')" fill="none" stroke-width="1.6" stroke-linejoin="round" stroke-linecap="round" />
            </svg>
          </template>

          <template v-else-if="group === 'system' && sys">
            <div class="big name">{{ sys.hostname }}</div>
            <div class="sub">macOS {{ sys.osVersion }} · {{ sys.chip }}</div>
            <div class="meta">{{ t('{model} · ligado há {time}', { model: sys.model, time: formatDuration(sys.uptime) }) }}</div>
          </template>

          <template v-else-if="group === 'activity' && activity">
            <div class="big name">{{ activity.frontApp ?? '—' }}</div>
            <div class="sub">{{ idleLabel }}</div>
            <div v-if="volumeLabel" class="meta">{{ volumeLabel }}</div>
          </template>
        </article>
      </div>

      <footer v-if="updated">{{ t('Atualizado às {time}', { time: updated }) }}</footer>
    </section>
  </main>
</template>

<style scoped>
.panel {
  position: relative;
  width: 100%;
  height: 100%;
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
.period { font-size: 0.32em; margin-left: 0.18em; letter-spacing: 0.02em; font-weight: 400; opacity: 0.8; }
.cards {
  display: grid;
  grid-template-columns: repeat(var(--columns), clamp(220px, 19vw, 320px));
  gap: 16px;
}
.column .cards { grid-template-columns: 1fr; gap: 16px; }
.none { color: rgba(255, 255, 255, 0.55); font-size: 15px; }
footer { font-size: 12px; color: rgba(255, 255, 255, 0.35); }
.column footer { text-align: right; }

.card {
  display: flex;
  flex-direction: column;
  gap: 6px;
  min-height: 176px;
  padding: 16px 18px 14px;
  border-radius: 18px;
  background: rgba(255, 255, 255, 0.055);
  border: 1px solid rgba(255, 255, 255, 0.08);
  backdrop-filter: blur(20px);
  -webkit-backdrop-filter: blur(20px);
  overflow: hidden;
  transition: background 0.4s, border-color 0.4s;
}
.card.compact { min-height: 0; padding: 12px 16px 10px; gap: 4px; }
.card.compact .big { font-size: 24px; }
.card.compact .spark { height: 28px; }
.card.alert {
  background: rgba(255, 159, 10, 0.12);
  border-color: rgba(255, 159, 10, 0.55);
}
header {
  display: flex;
  align-items: center;
  gap: 8px;
  font-size: 13px;
  font-weight: 500;
  color: rgba(255, 255, 255, 0.72);
}
.dot { width: 8px; height: 8px; border-radius: 50%; background: var(--tint); }
.badge {
  margin-left: auto;
  padding: 2px 8px;
  border-radius: 999px;
  background: #ff9f0a;
  color: #1c1300;
  font-size: 11px;
  font-weight: 500;
}
.big {
  font-size: 30px;
  font-weight: 300;
  letter-spacing: -0.01em;
  font-variant-numeric: tabular-nums;
  line-height: 1.15;
}
.big small { font-size: 14px; color: rgba(255, 255, 255, 0.5); font-weight: 400; }
.big.mid { font-size: 22px; white-space: nowrap; }
.big .unit { margin-left: 2px; font-size: 18px; color: rgba(255, 255, 255, 0.75); }
.spark { width: 100%; height: 36px; display: block; margin: 2px 0; }
.kv { display: flex; justify-content: space-between; gap: 12px; font-size: 12px; color: rgba(255, 255, 255, 0.55); }
.kv b { font-weight: 500; color: rgba(255, 255, 255, 0.85); font-variant-numeric: tabular-nums; white-space: nowrap; }
.ring-row { display: flex; align-items: center; gap: 16px; margin: 2px 0 6px; }
.ring { width: 72px; height: 72px; flex: none; transform: rotate(-90deg); }
.ring .track { fill: none; stroke: rgba(255, 255, 255, 0.1); stroke-width: 7; }
.ring .fill { fill: none; stroke: var(--tint); stroke-width: 7; stroke-linecap: round; transition: stroke-dasharray 0.6s; }
.ring text { transform: rotate(90deg); transform-origin: 40px 40px; fill: #fff; font-size: 16px; font-weight: 500; }
.ring-row .chip { display: inline-block; margin-top: 6px; }
.rates { display: flex; gap: 24px; }
.rates .caption { font-size: 11px; color: rgba(255, 255, 255, 0.55); }
.big.name { font-size: 22px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.sub { display: flex; align-items: center; gap: 8px; font-size: 13px; color: rgba(255, 255, 255, 0.75); }
.meta { font-size: 12px; color: rgba(255, 255, 255, 0.5); font-variant-numeric: tabular-nums; }
.empty { margin: auto 0; font-size: 13px; color: rgba(255, 255, 255, 0.45); }
.bar { height: 5px; border-radius: 3px; background: rgba(255, 255, 255, 0.1); overflow: hidden; }
.bar span { display: block; height: 100%; background: var(--tint); border-radius: 3px; transition: width 0.6s; }
.cores { display: flex; align-items: flex-end; gap: 4px; height: 28px; }
.cores span { flex: 1; border-radius: 2px; background: var(--tint); opacity: 0.75; transition: height 0.6s; }
.chip {
  padding: 2px 8px;
  border-radius: 999px;
  font-size: 11px;
  background: rgba(52, 214, 74, 0.16);
  color: #6ee787;
}
.chip.warning { background: rgba(255, 159, 10, 0.18); color: #ffbf5c; }
.chip.critical { background: rgba(255, 69, 58, 0.2); color: #ff8a80; }
.wifi { display: inline-flex; align-items: flex-end; gap: 2px; height: 12px; }
.wifi i { width: 3px; border-radius: 1px; background: rgba(255, 255, 255, 0.2); }
.wifi i.on { background: var(--tint); }
.battery-row { display: flex; align-items: center; gap: 12px; }
.battery {
  position: relative;
  width: 44px;
  height: 20px;
  padding: 2px;
  border: 1.5px solid rgba(255, 255, 255, 0.5);
  border-radius: 6px;
  box-sizing: border-box;
}
.battery::after {
  content: '';
  position: absolute;
  right: -5px;
  top: 6px;
  width: 3px;
  height: 6px;
  border-radius: 0 2px 2px 0;
  background: rgba(255, 255, 255, 0.5);
}
.battery span { display: block; height: 100%; border-radius: 3px; background: var(--tint); }
.battery.low span { background: #ff453a; }
</style>
