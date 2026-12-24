<wallpaper>
{
  "name": "Painel do Mac",
  "description": "Painel ao vivo de CPU, memória, rede, disco, bateria, GPU, sistema, atividade e Docker com gráficos e alertas.",
  "category": "system",
  "version": "1.4",
  "icon": "gauge.with.dots.needle.67percent",
  "capabilities": ["system", "network"],
  "interactive": true,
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
        { "value": "activity", "label": "Uso" },
        { "value": "docker", "label": "Docker" },
        { "value": "music", "label": "Tocando agora" }
      ]
    },
    "header": {
      "type": "toggle",
      "label": "Mostrar dados do Mac",
      "default": true,
      "group": "Conteúdo",
      "help": "Nome, chip, macOS, modelo e tempo ligado, junto do relógio. Precisa do grupo Sistema no Monitoramento."
    },
    "status": {
      "type": "toggle",
      "label": "Mostrar faixa de status",
      "default": true,
      "group": "Conteúdo",
      "help": "Wi-Fi com sinal, IP local, VPN, Modo de Pouca Energia e volume."
    },
    "layout": {
      "type": "select",
      "label": "Disposição",
      "default": "grid",
      "group": "Layout",
      "choices": [
        { "value": "grid", "label": "Grade centralizada" },
        { "value": "compact", "label": "Compacto" },
        { "value": "column", "label": "Coluna à direita" },
        { "value": "dock", "label": "Faixa inferior" }
      ]
    },
    "clock": {
      "type": "toggle",
      "label": "Mostrar relógio",
      "default": true,
      "group": "Layout"
    },
    "theme": {
      "type": "select",
      "label": "Tema",
      "default": "dark",
      "group": "Visual",
      "choices": [
        { "value": "dark", "label": "Escuro" },
        { "value": "light", "label": "Claro" },
        { "value": "auto", "label": "Seguir o macOS" }
      ],
      "help": "Seguir o macOS usa a aparência do sistema (grupo Sistema no Monitoramento)."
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
      "help": "Realça CPU alta, Mac quente, pressão de memória, bateria baixa e containers com healthcheck falhando."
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

const PANEL_GROUPS = ['cpu', 'memory', 'network', 'disk', 'power', 'gpu', 'system', 'activity', 'docker', 'music']
/** O que um clique no cartão abre (no modo interação): um app pelo id ou um painel dos Ajustes do Sistema. */
const GROUP_OPEN = {
  cpu: 'app:com.apple.ActivityMonitor',
  memory: 'app:com.apple.ActivityMonitor',
  gpu: 'app:com.apple.ActivityMonitor',
  activity: 'app:com.apple.ActivityMonitor',
  network: 'x-apple.systempreferences:com.apple.Network-Settings.extension',
  disk: 'app:com.apple.DiskUtility',
  power: 'x-apple.systempreferences:com.apple.Battery-Settings.extension',
  system: 'app:com.apple.SystemProfiler',
  docker: 'app:com.docker.docker',
}
function openGroup(group) {
  const api = window.deskweb
  // Tocando agora: abre o app que está tocando.
  if (group === 'music') {
    const id = nowPlaying.value?.app?.bundleId
    if (id && api && typeof api.openApp === 'function') api.openApp(id)
    return
  }
  const target = GROUP_OPEN[group]
  if (!target || !api || typeof api.open !== 'function') return
  if (target.startsWith('app:')) api.openApp(target.slice(4))
  else api.open(target)
}
const GROUP_TITLES = {
  cpu: 'CPU',
  memory: 'Memória',
  network: 'Rede',
  disk: 'Disco',
  power: 'Energia',
  gpu: 'GPU',
  system: 'Sistema',
  activity: 'Uso',
  docker: 'Docker',
  music: 'Tocando agora',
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
  docker: '#5e5ce6',
  music: '#ff6482',
}
const PRESSURE = { normal: 'Pressão normal', warning: 'Sob pressão', critical: 'Pressão crítica' }
const THERMAL = { nominal: 'Normal', fair: 'Morno', serious: 'Quente', critical: 'Muito quente' }
const THERMAL_CHIP = { fair: 'fair', serious: 'warning', critical: 'critical' }
const CONNECTION = { wifi: 'Wi-Fi', ethernet: 'Cabo', cellular: 'Celular', other: 'Conectado', none: 'Sem rede' }
const LAYOUTS = ['grid', 'compact', 'column', 'dock']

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
const layout = computed(() => (LAYOUTS.includes(props.options?.layout) ? props.options.layout : 'grid'))
const showClock = computed(() => props.options?.clock !== false)
const showHeader = computed(() => props.options?.header !== false)
const showStatus = computed(() => props.options?.status !== false)
const showCharts = computed(() => props.options?.charts !== false)
const showAlerts = computed(() => props.options?.alerts !== false)
/** Relógio e cabeçalho no canto superior esquerdo, cartões numa coluna ou numa faixa. */
const corner = computed(() => layout.value === 'column' || layout.value === 'dock')
const compactCards = computed(
  () => layout.value === 'compact' || layout.value === 'dock' || (layout.value === 'column' && groups.value.length > 3),
)
const columns = computed(() => {
  const n = Math.max(1, groups.value.length)
  if (layout.value === 'column') return 1
  if (layout.value === 'dock') return n
  if (layout.value === 'compact') return n <= 5 ? n : n <= 8 ? 4 : 5
  return n <= 4 ? n : n <= 6 ? 3 : 4
})
const theme = computed(() => {
  const chosen = props.options?.theme
  if (chosen === 'light') return 'light'
  if (chosen === 'auto') return props.system?.system?.appearance === 'light' ? 'light' : 'dark'
  return 'dark'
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
      docker: snap.docker?.available ? snap.docker.cpu : undefined,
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
  const cpuParts = []
  if (cpuSince.value != null && Date.now() - cpuSince.value >= 60_000) {
    cpuParts.push(t('Alta há {n} min', { n: Math.max(1, Math.floor((Date.now() - cpuSince.value) / 60_000)) }))
  }
  const thermal = snap.cpu?.thermal
  if (thermal === 'serious' || thermal === 'critical') cpuParts.push(t(THERMAL[thermal]))
  if (cpuParts.length) out.cpu = cpuParts.join(' · ')
  const pressure = snap.memory?.pressure
  if (pressure === 'warning') out.memory = t('Sob pressão')
  if (pressure === 'critical') out.memory = t('Pressão crítica')
  const power = snap.power
  if (power?.hasBattery && power.percent != null && power.percent < 20 && !power.pluggedIn) {
    out.power = t('Bateria fraca')
  }
  const docker = snap.docker
  if (docker?.available && docker.unhealthy > 0) out.docker = t('{n} com falha', { n: docker.unhealthy })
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
const docker = computed(() => props.system?.docker)

// ——— Cabeçalho e faixa de status ———

/** O app do Mac manda só o número da versão; o do Windows, o nome inteiro ("Windows 11 Pro"). */
const osName = computed(() => (props.context?.platform === 'windows' ? sys.value?.osVersion : `macOS ${sys.value?.osVersion}`))
const macLine = computed(() => {
  const s = sys.value
  if (!s) return ''
  return [s.hostname, s.chip, osName.value, s.model].filter(Boolean).join(' · ')
})
const uptimeLabel = computed(() => (sys.value ? t('Ligado há {time}', { time: formatDuration(sys.value.uptime) }) : ''))
const headerVisible = computed(() => showHeader.value && !!sys.value)

const statusItems = computed(() => {
  const items = []
  const n = network.value
  if (n) {
    if (!n.online) items.push({ key: 'net', text: t('Sem conexão'), tone: 'warning' })
    else if (n.type === 'wifi') {
      items.push({ key: 'net', text: n.wifi ? `Wi-Fi · ${n.wifi.rssi} dBm` : 'Wi-Fi', bars: wifiBars(n.wifi?.rssi) })
    } else items.push({ key: 'net', text: CONNECTION[n.type] ? t(CONNECTION[n.type]) : n.type })
    if (n.online && n.localIP) items.push({ key: 'ip', text: n.localIP })
    if (n.vpn) items.push({ key: 'vpn', text: 'VPN', tone: 'on' })
  }
  if (power.value?.lowPowerMode) items.push({ key: 'low', text: t('Pouca Energia'), tone: 'warning' })
  const a = activity.value
  if (a?.volume != null) items.push({ key: 'vol', text: a.muted ? t('Mudo') : t('Volume {n}%', { n: a.volume }) })
  return items
})
const statusVisible = computed(() => showStatus.value && statusItems.value.length > 0)

// ——— Cartões ———

const memoryPercent = computed(() => (memory.value && memory.value.total > 0 ? (memory.value.used / memory.value.total) * 100 : 0))
const diskPercent = computed(() => (disk.value && disk.value.total > 0 ? (disk.value.used / disk.value.total) * 100 : 0))
const coresLabel = computed(() => {
  const c = cpu.value
  if (!c) return ''
  const split = c.performanceCores && c.efficiencyCores ? ` (${c.performanceCores}P + ${c.efficiencyCores}E)` : ''
  return t('{count} núcleos{split}', { count: c.count, split })
})
/** No Apple Silicon o macOS lista primeiro os núcleos de eficiência, depois os de desempenho. */
const coreGroups = computed(() => {
  const c = cpu.value
  if (!c?.cores?.length) return []
  const e = c.efficiencyCores ?? 0
  const p = c.performanceCores ?? 0
  if (e > 0 && p > 0 && e + p === c.cores.length) {
    return [
      { key: 'p', label: 'P', cores: c.cores.slice(e), weight: p },
      { key: 'e', label: 'E', cores: c.cores.slice(0, e), weight: e },
    ]
  }
  return [{ key: 'all', label: '', cores: c.cores, weight: c.cores.length }]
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
/** Só quando há mais de um volume: o principal já está no número grande. */
const volumes = computed(() => {
  const list = disk.value?.volumes ?? []
  if (list.length < 2) return []
  return list.slice(0, 4).map((v) => ({
    ...v,
    percent: v.total > 0 ? ((v.total - v.free) / v.total) * 100 : 0,
  }))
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
const dockerTop = computed(() =>
  (docker.value?.containers ?? [])
    .filter((c) => c.state === 'running' && c.cpu != null)
    .sort((a, b) => (b.cpu ?? 0) - (a.cpu ?? 0))
    .slice(0, 3),
)
const dockerMemory = computed(() => {
  const d = docker.value
  if (!d) return ''
  return d.memoryTotal ? t('{used} de {total}', { used: formatBytes(d.memory), total: formatBytes(d.memoryTotal, 0) }) : formatBytes(d.memory)
})
// ——— Tocando agora (context.nowPlaying; Ajustes › Monitoramento › Tocando agora) ———

/** undefined: app antigo; null: desligado ou nada tocando. */
const nowPlaying = computed(() => props.context?.nowPlaying)
/** A posição não chega a cada segundo: anda com o relógio do painel enquanto toca. */
const musicPosition = computed(() => {
  const n = nowPlaying.value
  if (!n || n.elapsed == null) return null
  const since = n.playing && n.elapsedAt ? Math.max(0, (now.value.getTime() - n.elapsedAt) / 1000) * (n.rate || 1) : 0
  const position = n.elapsed + since
  return n.duration ? Math.min(position, n.duration) : position
})
const musicFraction = computed(() => {
  const n = nowPlaying.value
  return n?.duration && musicPosition.value != null ? (musicPosition.value / n.duration) * 100 : 0
})
function clockLabel(seconds) {
  const s = Math.max(0, Math.floor(seconds))
  const h = Math.floor(s / 3600)
  const m = Math.floor((s % 3600) / 60)
  const rest = String(s % 60).padStart(2, '0')
  return h ? `${h}:${String(m).padStart(2, '0')}:${rest}` : `${m}:${rest}`
}
const musicElapsed = computed(() => (musicPosition.value != null ? clockLabel(musicPosition.value) : ''))
const musicRemaining = computed(() => {
  const n = nowPlaying.value
  if (!n) return ''
  if (!n.duration) return n.elapsed != null ? t('ao vivo') : ''
  return `-${clockLabel(n.duration - (musicPosition.value ?? 0))}`
})
const musicSubtitle = computed(() => {
  const n = nowPlaying.value
  if (!n) return ''
  return [n.artist, n.kind === 'music' ? n.album : null].filter(Boolean).join(' — ')
})
function media(action, position) {
  const api = window.deskweb
  if (api && typeof api.media === 'function') api.media(action, position)
}
/** Clique na barra: vai para aquele ponto. */
function seekMusic(event) {
  const n = nowPlaying.value
  if (!n?.duration) return
  const box = event.currentTarget.getBoundingClientRect()
  media('seek', Math.min(1, Math.max(0, (event.clientX - box.left) / box.width)) * n.duration)
}

const volumeLabel = computed(() => {
  const a = activity.value
  if (a?.volume == null) return ''
  return a.muted ? t('Mudo') : t('Volume {n}%', { n: a.volume })
})
</script>

<template>
  <main class="panel" :class="[layout, theme]">
    <div v-if="corner && (showClock || headerVisible || statusVisible)" class="clock corner">
      <template v-if="showClock">
        <div class="time">{{ time.time }}<small v-if="time.period" class="period">{{ time.period }}</small></div>
        <div class="date">{{ date }}</div>
      </template>
      <div v-if="headerVisible" class="mac">
        <span>{{ macLine }}</span>
        <span class="uptime">{{ uptimeLabel }}</span>
      </div>
      <div v-if="place" class="place">{{ place }}</div>
      <div v-if="statusVisible" class="status">
        <span v-for="item in statusItems" :key="item.key" class="pill" :class="item.tone">
          <span v-if="item.bars != null" class="wifi">
            <i v-for="n in 4" :key="n" :class="{ on: n <= item.bars }" :style="{ height: `${n * 25}%` }" />
          </span>
          {{ item.text }}
        </span>
      </div>
    </div>

    <section class="wrap">
      <div v-if="!corner && (showClock || headerVisible || statusVisible)" class="clock">
        <template v-if="showClock">
          <div class="time">{{ time.time }}<small v-if="time.period" class="period">{{ time.period }}</small></div>
          <div class="date">{{ date }}</div>
        </template>
        <div v-if="headerVisible" class="mac">
          <span>{{ macLine }}</span>
          <span class="uptime">{{ uptimeLabel }}</span>
        </div>
        <div v-if="statusVisible" class="status">
          <span v-for="item in statusItems" :key="item.key" class="pill" :class="item.tone">
            <span v-if="item.bars != null" class="wifi">
              <i v-for="n in 4" :key="n" :class="{ on: n <= item.bars }" :style="{ height: `${n * 25}%` }" />
            </span>
            {{ item.text }}
          </span>
        </div>
      </div>

      <p v-if="groups.length === 0" class="none">
        {{ t('Nenhum cartão ligado. Escolha as informações nos Ajustes do DeskWeb.') }}
      </p>

      <div v-else class="cards" :style="{ '--columns': columns }">
        <article
          v-for="group in groups"
          :key="group"
          class="card"
          :class="{ alert: !!alerts[group], compact: compactCards }"
          :style="{ '--tint': tintFor(group) }"
          @click="openGroup(group)"
        >
          <header>
            <span class="dot" />
            <span class="title">{{ titleFor(group) }}</span>
            <span v-if="alerts[group]" class="badge">{{ alerts[group] }}</span>
          </header>

          <p v-if="group !== 'music' && (!system || system[group] == null)" class="empty">
            {{ t(received ? 'Coleta desligada no Monitoramento' : 'Aguardando dados…') }}
          </p>

          <template v-else-if="group === 'cpu' && cpu">
            <div class="big">{{ Math.round(cpu.usage) }}<small class="unit">%</small> <small>{{ t('uso total') }}</small></div>
            <svg v-if="showCharts" class="spark" viewBox="0 0 240 36" preserveAspectRatio="none" aria-hidden="true">
              <path v-if="sparkPaths('cpu', null, 100).area" :d="sparkPaths('cpu', null, 100).area" :fill="tintFor('cpu')" fill-opacity="0.16" />
              <path v-if="sparkPaths('cpu', null, 100).line" :d="sparkPaths('cpu', null, 100).line" :stroke="tintFor('cpu')" fill="none" stroke-width="1.6" stroke-linejoin="round" stroke-linecap="round" />
            </svg>
            <div v-if="!compactCards" class="core-groups">
              <div v-for="g in coreGroups" :key="g.key" class="core-group" :class="g.key" :style="{ flexGrow: g.weight }">
                <div class="cores">
                  <span v-for="(core, i) in g.cores" :key="i" :style="{ height: `${Math.max(8, core)}%` }" />
                </div>
                <small v-if="g.label">{{ g.label }}</small>
              </div>
            </div>
            <div v-if="cpu.user != null" class="kv"><span>{{ t('Apps · sistema') }}</span><b>{{ formatPercent(cpu.user) }} · {{ formatPercent(cpu.system) }}</b></div>
            <div v-if="!compactCards" class="kv">
              <span>{{ coresLabel }}</span>
              <b v-if="cpu.load">{{ t('carga {load}', { load: loadLabel }) }}</b>
            </div>
            <div v-if="THERMAL[cpu.thermal] && !(alerts.cpu && cpu.thermal !== 'nominal' && cpu.thermal !== 'fair')" class="kv">
              <span>{{ t('Estado térmico') }}</span>
              <span class="chip" :class="THERMAL_CHIP[cpu.thermal]">● {{ t(THERMAL[cpu.thermal]) }}</span>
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
                <span v-if="!alerts.memory && memory.pressure" class="chip" :class="memory.pressure">● {{ PRESSURE[memory.pressure] ? t(PRESSURE[memory.pressure]) : memory.pressure }}</span>
              </div>
            </div>
            <div v-if="memory.app != null" class="kv"><span>{{ t('Apps') }}</span><b>{{ formatBytes(memory.app) }}</b></div>
            <div v-if="memory.wired != null" class="kv"><span>{{ t('Fixa · comprimida') }}</span><b>{{ formatBytes(memory.wired) }} · {{ formatBytes(memory.compressed) }}</b></div>
            <div v-if="!compactCards" class="kv">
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
            <ul v-if="!compactCards && volumes.length" class="volumes">
              <li v-for="v in volumes" :key="v.path">
                <div class="kv">
                  <span class="ellipsis">{{ v.name }}</span>
                  <b>{{ t('{free} livres', { free: formatBytes(v.free, 0) }) }}</b>
                </div>
                <div class="bar thin"><span :style="{ width: `${v.percent}%` }" /></div>
              </li>
            </ul>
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
            <div class="sub">{{ osName }} · {{ sys.chip }}</div>
            <div class="meta">{{ t('{model} · ligado há {time}', { model: sys.model, time: formatDuration(sys.uptime) }) }}</div>
          </template>

          <template v-else-if="group === 'activity' && activity">
            <div class="big name">{{ activity.frontApp ?? '—' }}</div>
            <div class="sub">{{ idleLabel }}</div>
            <div v-if="volumeLabel" class="meta">{{ volumeLabel }}</div>
          </template>

          <template v-else-if="group === 'music'">
            <template v-if="nowPlaying">
              <div class="np">
                <div class="np-art" :class="{ video: nowPlaying.kind === 'video' }">
                  <img v-if="nowPlaying.artwork" :src="nowPlaying.artwork" alt="" />
                  <svg v-else viewBox="0 0 24 24" aria-hidden="true"><path d="M9 18V6l11-2v12M9 18a3 3 0 1 1-3-3 3 3 0 0 1 3 3Zm11-2a3 3 0 1 1-3-3 3 3 0 0 1 3 3Z" /></svg>
                </div>
                <div class="np-text">
                  <div class="np-title">{{ nowPlaying.title || t('Sem título') }}</div>
                  <div v-if="musicSubtitle" class="sub"><span class="ellipsis">{{ musicSubtitle }}</span></div>
                  <div v-if="nowPlaying.app && !compactCards" class="meta ellipsis">{{ nowPlaying.app.name }}</div>
                </div>
              </div>
              <div class="np-seek" :class="{ live: !nowPlaying.duration }" @click.stop="seekMusic">
                <div class="bar"><span :style="{ width: `${musicFraction}%` }" /></div>
              </div>
              <div class="kv"><span>{{ musicElapsed }}</span><b>{{ musicRemaining }}</b></div>
              <div class="np-controls">
                <button :title="t('Anterior')" @click.stop="media('previous')"><svg viewBox="0 0 24 24"><path d="M6 5h2v14H6zM9.5 12 19 5v14z" /></svg></button>
                <button class="main" :title="nowPlaying.playing ? t('Pausar') : t('Tocar')" @click.stop="media('toggle')">
                  <svg viewBox="0 0 24 24"><path v-if="nowPlaying.playing" d="M7 5h4v14H7zM13 5h4v14h-4z" /><path v-else d="M8 5v14l11-7z" /></svg>
                </button>
                <button :title="t('Próxima')" @click.stop="media('next')"><svg viewBox="0 0 24 24"><path d="M16 5h2v14h-2zM14.5 12 5 19V5z" /></svg></button>
              </div>
            </template>
            <p v-else class="empty">
              {{ nowPlaying === undefined ? t('Atualize o DeskWeb para ver o que está tocando.') : t('Nada tocando agora.') }}
            </p>
          </template>

          <template v-else-if="group === 'docker' && docker">
            <template v-if="docker.available">
              <div class="big">{{ docker.running }} <small>{{ t('de {total} rodando', { total: docker.total }) }}</small></div>
              <svg v-if="showCharts" class="spark" viewBox="0 0 240 36" preserveAspectRatio="none" aria-hidden="true">
                <path v-if="sparkPaths('docker', null).area" :d="sparkPaths('docker', null).area" :fill="tintFor('docker')" fill-opacity="0.16" />
                <path v-if="sparkPaths('docker', null).line" :d="sparkPaths('docker', null).line" :stroke="tintFor('docker')" fill="none" stroke-width="1.6" stroke-linejoin="round" stroke-linecap="round" />
              </svg>
              <div class="kv"><span>{{ t('CPU · memória') }}</span><b>{{ formatPercent(docker.cpu) }} · {{ dockerMemory }}</b></div>
              <div v-if="!compactCards && docker.storage" class="kv">
                <span>{{ t('{n} imagens · disco', { n: docker.images }) }}</span>
                <b>{{ formatBytes(docker.storage.total, 0) }}</b>
              </div>
              <div v-for="c in compactCards ? [] : dockerTop" :key="c.id" class="kv">
                <span class="ellipsis">{{ c.name }}</span><b>{{ formatPercent(c.cpu) }} · {{ formatBytes(c.memory ?? 0) }}</b>
              </div>
            </template>
            <p v-else class="empty">{{ t('Docker parado ou não encontrado') }}</p>
          </template>
        </article>
      </div>

      <footer v-if="updated">{{ t('Atualizado às {time}', { time: updated }) }}</footer>
    </section>
  </main>
</template>

<style scoped>
/* --ink é a cor do texto em R, G, B: os tons saem de rgba(var(--ink), opacidade). */
.panel {
  --ink: 255, 255, 255;
  --fg: #f4f4f5;
  --card-bg: rgba(255, 255, 255, 0.055);
  --ok-bg: rgba(52, 214, 74, 0.16);
  --ok-fg: #6ee787;
  --warn-bg: rgba(255, 159, 10, 0.18);
  --warn-fg: #ffbf5c;
  --bad-bg: rgba(255, 69, 58, 0.2);
  --bad-fg: #ff8a80;
  --fair-bg: rgba(255, 214, 10, 0.16);
  --fair-fg: #ffe066;
  position: relative;
  width: 100%;
  height: 100%;
  overflow: hidden;
  color: var(--fg);
  background:
    radial-gradient(1200px 700px at 20% -10%, rgba(10, 132, 255, 0.14), transparent 60%),
    radial-gradient(900px 600px at 110% 110%, rgba(191, 90, 242, 0.1), transparent 60%),
    linear-gradient(180deg, #0b0d12, #05060a);
  font-family: Inter, -apple-system, sans-serif;
  -webkit-font-smoothing: antialiased;
}
.panel.light {
  --ink: 0, 0, 0;
  --fg: #1d1d1f;
  --card-bg: rgba(255, 255, 255, 0.62);
  --ok-bg: rgba(40, 167, 69, 0.14);
  --ok-fg: #1e7a34;
  --warn-bg: rgba(255, 149, 0, 0.16);
  --warn-fg: #a15c00;
  --bad-bg: rgba(255, 59, 48, 0.14);
  --bad-fg: #c42b21;
  --fair-bg: rgba(204, 160, 0, 0.16);
  --fair-fg: #806300;
  background:
    radial-gradient(1200px 700px at 20% -10%, rgba(10, 132, 255, 0.12), transparent 60%),
    radial-gradient(900px 600px at 110% 110%, rgba(191, 90, 242, 0.1), transparent 60%),
    linear-gradient(180deg, #f5f6f8, #e6e8ec);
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
.compact .wrap { gap: clamp(16px, 3vh, 32px); }
.column .wrap {
  left: auto;
  width: clamp(320px, 26vw, 400px);
  align-items: stretch;
  justify-content: flex-start;
  gap: 16px;
  padding: 120px 64px 32px 0;
  overflow: hidden;
}
.dock .wrap {
  top: auto;
  align-items: stretch;
  justify-content: flex-end;
  gap: 10px;
  padding: 0 48px 40px;
}
.clock.corner { position: absolute; left: 64px; top: 56px; text-align: left; max-width: 52vw; }
.corner .time { font-size: clamp(80px, 8vw, 120px); }
.corner .date { font-size: 20px; color: rgba(var(--ink), 0.85); }
.place { margin-top: 6px; font-size: 14px; color: rgba(var(--ink), 0.6); }
.clock { text-align: center; }
.time {
  font-size: clamp(64px, 9vw, 132px);
  font-weight: 200;
  letter-spacing: -0.03em;
  line-height: 1;
  font-variant-numeric: tabular-nums;
}
.compact .clock:not(.corner) .time { font-size: clamp(48px, 6vw, 96px); }
.date { margin-top: 8px; font-size: 17px; color: rgba(var(--ink), 0.6); }
.period { font-size: 0.32em; margin-left: 0.18em; letter-spacing: 0.02em; font-weight: 400; opacity: 0.8; }
.mac {
  display: flex;
  flex-wrap: wrap;
  justify-content: center;
  gap: 4px 12px;
  margin-top: 12px;
  font-size: 14px;
  color: rgba(var(--ink), 0.72);
}
.corner .mac { justify-content: flex-start; }
/* Sempre na linha de baixo, com o alinhamento do cabeçalho. */
.mac .uptime { flex-basis: 100%; color: rgba(var(--ink), 0.5); }
.status {
  display: flex;
  flex-wrap: wrap;
  justify-content: center;
  gap: 8px;
  margin-top: 14px;
}
.corner .status { justify-content: flex-start; }
.pill {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 4px 11px;
  border-radius: 999px;
  font-size: 12px;
  font-variant-numeric: tabular-nums;
  color: rgba(var(--ink), 0.8);
  background: rgba(var(--ink), 0.07);
  border: 1px solid rgba(var(--ink), 0.08);
}
.pill.on { background: var(--ok-bg); color: var(--ok-fg); border-color: transparent; }
.pill.warning { background: var(--warn-bg); color: var(--warn-fg); border-color: transparent; }
.pill .wifi i.on { background: #30d1bf; }
.cards {
  display: grid;
  grid-template-columns: repeat(var(--columns), clamp(220px, 19vw, 320px));
  gap: 16px;
}
.compact .cards { grid-template-columns: repeat(var(--columns), clamp(190px, 15vw, 260px)); gap: 12px; }
.column .cards { grid-template-columns: 1fr; gap: 16px; }
.dock .cards { grid-template-columns: repeat(var(--columns), minmax(0, 1fr)); gap: 12px; }
.none { color: rgba(var(--ink), 0.55); font-size: 15px; }
footer { font-size: 12px; color: rgba(var(--ink), 0.35); }
.column footer, .dock footer { text-align: right; }

.card {
  display: flex;
  flex-direction: column;
  gap: 6px;
  min-width: 0;
  min-height: 176px;
  padding: 16px 18px 14px;
  border-radius: 18px;
  background: var(--card-bg);
  border: 1px solid rgba(var(--ink), 0.08);
  backdrop-filter: blur(20px);
  -webkit-backdrop-filter: blur(20px);
  overflow: hidden;
  cursor: pointer;
  transition: background 0.4s, border-color 0.4s;
}
.card:hover { border-color: rgba(var(--ink), 0.2); }
.card.compact { min-height: 0; padding: 12px 16px 10px; gap: 4px; }
.card.compact .big { font-size: 24px; }
.card.compact .big.mid, .card.compact .big.name { font-size: 18px; }
.card.compact .spark { height: 28px; }
/* Cartão estreito: o complemento do número vai para a linha de baixo e as taxas quebram quando não cabem. */
.card.compact .big small:not(.unit) { display: block; margin-top: 2px; font-size: 12px; }
.card.compact .rates { flex-wrap: wrap; gap: 2px 14px; }
.card.compact .ring-row { gap: 10px; }
.card.compact .ring { width: 56px; height: 56px; }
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
  color: rgba(var(--ink), 0.72);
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
  white-space: nowrap;
}
.big {
  font-size: 30px;
  font-weight: 300;
  letter-spacing: -0.01em;
  font-variant-numeric: tabular-nums;
  line-height: 1.15;
}
.big small { font-size: 14px; color: rgba(var(--ink), 0.5); font-weight: 400; }
.big.mid { font-size: 22px; white-space: nowrap; }
/* Ao lado do anel falta largura em telas pequenas: o total desce em vez de ser cortado. */
.ring-row .big.mid { white-space: normal; }
.ring-row .big.mid small { white-space: nowrap; }
.big .unit { margin-left: 2px; font-size: 18px; color: rgba(var(--ink), 0.75); }
.spark { width: 100%; height: 36px; display: block; margin: 2px 0; }
.kv { display: flex; justify-content: space-between; align-items: center; gap: 12px; font-size: 12px; color: rgba(var(--ink), 0.55); }
.kv b { font-weight: 500; color: rgba(var(--ink), 0.85); font-variant-numeric: tabular-nums; white-space: nowrap; }
.ring-row { display: flex; align-items: center; gap: 16px; margin: 2px 0 6px; }
.ring { width: 72px; height: 72px; flex: none; transform: rotate(-90deg); }
.ring .track { fill: none; stroke: rgba(var(--ink), 0.1); stroke-width: 7; }
.ring .fill { fill: none; stroke: var(--tint); stroke-width: 7; stroke-linecap: round; transition: stroke-dasharray 0.6s; }
.ring text { transform: rotate(90deg); transform-origin: 40px 40px; fill: var(--fg); font-size: 16px; font-weight: 500; }
.ring-row .chip { display: inline-block; margin-top: 6px; }
.rates { display: flex; gap: 24px; }
.rates .caption { font-size: 11px; color: rgba(var(--ink), 0.55); }
.big.name { font-size: 22px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.ellipsis { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.sub { display: flex; align-items: center; gap: 8px; font-size: 13px; color: rgba(var(--ink), 0.75); }
.meta { font-size: 12px; color: rgba(var(--ink), 0.5); font-variant-numeric: tabular-nums; }
.empty { margin: auto 0; font-size: 13px; color: rgba(var(--ink), 0.45); }
.bar { height: 5px; border-radius: 3px; background: rgba(var(--ink), 0.1); overflow: hidden; }
.bar.thin { height: 3px; margin-top: 3px; }
.bar span { display: block; height: 100%; background: var(--tint); border-radius: 3px; transition: width 0.6s; }
.volumes { list-style: none; margin: 4px 0 0; padding: 0; display: flex; flex-direction: column; gap: 6px; }
.core-groups { display: flex; gap: 8px; }
.core-group { display: flex; flex-direction: column; gap: 2px; min-width: 0; flex-basis: 0; }
.core-group small { font-size: 10px; color: rgba(var(--ink), 0.45); text-align: center; letter-spacing: 0.04em; }
.cores { display: flex; align-items: flex-end; gap: 3px; height: 28px; }
.cores span { flex: 1; border-radius: 2px; background: var(--tint); opacity: 0.75; transition: height 0.6s; }
.core-group.e .cores span { opacity: 0.45; }
.chip {
  padding: 2px 8px;
  border-radius: 999px;
  font-size: 11px;
  white-space: nowrap;
  background: var(--ok-bg);
  color: var(--ok-fg);
}
.chip.fair { background: var(--fair-bg); color: var(--fair-fg); }
.chip.warning { background: var(--warn-bg); color: var(--warn-fg); }
.chip.critical { background: var(--bad-bg); color: var(--bad-fg); }
.wifi { display: inline-flex; align-items: flex-end; gap: 2px; height: 12px; }
.wifi i { width: 3px; border-radius: 1px; background: rgba(var(--ink), 0.2); }
.wifi i.on { background: var(--tint); }
.battery-row { display: flex; align-items: center; gap: 12px; }
.battery {
  position: relative;
  width: 44px;
  height: 20px;
  padding: 2px;
  border: 1.5px solid rgba(var(--ink), 0.5);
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
  background: rgba(var(--ink), 0.5);
}
.battery span { display: block; height: 100%; border-radius: 3px; background: var(--tint); }
.battery.low span { background: #ff453a; }
.np { display: flex; align-items: center; gap: 12px; min-width: 0; margin: 2px 0 4px; }
.np-art { flex: none; width: 64px; height: 64px; border-radius: 10px; overflow: hidden; display: grid; place-items: center; background: rgba(var(--ink), 0.08); box-shadow: 0 4px 14px rgba(0, 0, 0, 0.3); }
.np-art.video { width: 96px; height: 54px; }
.card.compact .np-art { width: 48px; height: 48px; border-radius: 8px; }
.card.compact .np-art.video { width: 72px; height: 40px; }
.np-art img { width: 100%; height: 100%; object-fit: cover; display: block; }
.np-art svg { width: 46%; height: 46%; fill: none; stroke: rgba(var(--ink), 0.5); stroke-width: 1.6; stroke-linecap: round; stroke-linejoin: round; }
.np-text { min-width: 0; flex: 1; display: flex; flex-direction: column; gap: 2px; }
.np-title { font-size: 17px; font-weight: 500; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.card.compact .np-title { font-size: 15px; }
.np-text .sub { min-width: 0; }
.np-seek { padding: 5px 0; margin: -5px 0; }
.np-seek:not(.live) { cursor: pointer; }
.np-seek .bar span { transition: width 1s linear; }
.np-controls { display: flex; justify-content: center; align-items: center; gap: 18px; margin-top: auto; }
.np-controls button { all: unset; cursor: pointer; display: grid; place-items: center; width: 30px; height: 30px; border-radius: 50%; color: var(--fg); opacity: 0.85; }
.np-controls button:hover { opacity: 1; background: rgba(var(--ink), 0.1); }
.np-controls button.main { width: 36px; height: 36px; background: rgba(var(--ink), 0.12); }
.np-controls svg { width: 16px; height: 16px; fill: currentColor; }
.np-controls .main svg { width: 18px; height: 18px; }
</style>
