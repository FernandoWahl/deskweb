<script setup lang="ts">
import { fmt } from '../i18n/format'
import { t } from '../i18n/messages'
import { computed } from 'vue'
import type { SystemSnapshot } from '../deskweb/types'
import { formatBytes, formatDuration, formatPercent, formatRate } from '../deskweb/format'
import PanelSpark from './PanelSpark.vue'
import { GROUP_TINTS, groupTitle, series, wifiBars, type PanelGroup, type Sample } from './panel'

const props = defineProps<{
  group: PanelGroup
  snapshot: SystemSnapshot
  history: Sample[]
  charts: boolean
  alert?: string
  /** Já chegou alguma leitura (para separar "aguardando" de "coleta desligada"). */
  received: boolean
  compact?: boolean
}>()

const tint = computed(() => (props.alert ? '#ff9f0a' : GROUP_TINTS[props.group]))
const cpu = computed(() => props.snapshot.cpu)
const memory = computed(() => props.snapshot.memory)
const network = computed(() => props.snapshot.network)
const disk = computed(() => props.snapshot.disk)
const power = computed(() => props.snapshot.power)
const gpu = computed(() => props.snapshot.gpu)
const system = computed(() => props.snapshot.system)
const activity = computed(() => props.snapshot.activity)
const docker = computed(() => props.snapshot.docker)
const present = computed(() => props.snapshot[props.group] != null)

const PRESSURE: Record<string, string> = { normal: 'Pressão normal', warning: 'Sob pressão', critical: 'Pressão crítica' }
const THERMAL: Record<string, string> = { fair: 'Morno', serious: 'Quente', critical: 'Muito quente' }
const CONNECTION: Record<string, string> = { wifi: 'Wi-Fi', ethernet: 'Cabo', cellular: 'Celular', other: 'Conectado', none: 'Sem rede' }

const memoryPercent = computed(() => (memory.value && memory.value.total > 0 ? (memory.value.used / memory.value.total) * 100 : 0))
const diskPercent = computed(() => (disk.value && disk.value.total > 0 ? (disk.value.used / disk.value.total) * 100 : 0))
const cores = computed(() => {
  const c = cpu.value
  if (!c) return ''
  const split = c.performanceCores && c.efficiencyCores ? ` (${c.performanceCores}P + ${c.efficiencyCores}E)` : ''
  return t('{count} núcleos{split}', { count: c.count, split })
})
const thermal = computed(() => {
  const text = THERMAL[cpu.value?.thermal ?? '']
  return text ? t(text) : ''
})
const pressure = computed(() => {
  const p = memory.value?.pressure
  if (!p) return ''
  return PRESSURE[p] ? t(PRESSURE[p]!) : p
})
const load = computed(() => {
  const value = cpu.value?.load?.[0]
  return value == null ? '—' : fmt().number(value, { maximumFractionDigits: 2 })
})
const bars = computed(() => wifiBars(network.value?.wifi?.rssi))
const netLine = computed(() => {
  const n = network.value
  if (!n) return ''
  if (!n.online) return t('Sem conexão')
  return [CONNECTION[n.type] ? t(CONNECTION[n.type]!) : n.type, n.localIP, n.vpn ? 'VPN' : ''].filter(Boolean).join(' · ')
})
const powerLine = computed(() => {
  const p = power.value
  if (!p) return ''
  if (!p.hasBattery) return t('Sem bateria · na tomada')
  const time = p.timeRemaining != null && p.timeRemaining > 0 ? formatDuration(p.timeRemaining * 60) : ''
  if (p.charging) return time ? t('Carregando · {time} até completar', { time }) : t('Carregando')
  if (p.pluggedIn) return t('Na tomada')
  return time ? t('Na bateria · {time} restantes', { time }) : t('Na bateria')
})
const idle = computed(() => {
  const a = activity.value
  if (!a) return ''
  return a.idle < 60 ? t('Em uso agora') : t('Sem uso há {time}', { time: formatDuration(a.idle) })
})
/** Até 3 containers que mais gastam CPU. */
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
const volume = computed(() => {
  const a = activity.value
  if (a?.volume == null) return ''
  return a.muted ? t('Mudo') : t('Volume {n}%', { n: a.volume })
})
</script>

<template>
  <article class="card" :class="{ alert: !!alert, compact }" :style="{ '--tint': tint }">
    <header>
      <span class="dot" />
      <span class="title">{{ groupTitle(group) }}</span>
      <span v-if="alert" class="badge">{{ alert }}</span>
    </header>

    <p v-if="!present" class="empty">
      {{ t(received ? 'Coleta desligada no Monitoramento' : 'Aguardando dados…') }}
    </p>

    <template v-else-if="group === 'cpu' && cpu">
      <div class="big">{{ Math.round(cpu.usage) }}<small class="unit">%</small> <small>{{ t('uso total') }}</small></div>
      <PanelSpark v-if="charts" :values="series(history, 'cpu')" :color="tint" :max="100" />
      <div v-if="!compact" class="cores">
        <span v-for="(core, i) in cpu.cores" :key="i" :style="{ height: `${Math.max(8, core)}%` }" />
      </div>
      <div v-if="cpu.user != null" class="kv"><span>{{ t('Apps · sistema') }}</span><b>{{ formatPercent(cpu.user) }} · {{ formatPercent(cpu.system) }}</b></div>
      <div v-if="!compact" class="kv"><span>{{ cores }}</span><b v-if="cpu.load">{{ t('carga {load}', { load }) }}<template v-if="thermal"> · {{ thermal }}</template></b></div>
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
          <span v-if="!alert && pressure" class="chip" :class="memory.pressure">● {{ pressure }}</span>
        </div>
      </div>
      <div v-if="memory.app != null" class="kv"><span>{{ t('Apps') }}</span><b>{{ formatBytes(memory.app) }}</b></div>
      <div v-if="memory.wired != null" class="kv"><span>{{ t('Fixa · comprimida') }}</span><b>{{ formatBytes(memory.wired) }} · {{ formatBytes(memory.compressed) }}</b></div>
      <div v-if="!compact" class="kv"><span>{{ t('Swap') }}</span><b>{{ t('{used} de {total}', { used: formatBytes(memory.swapUsed), total: formatBytes(memory.swapTotal, 0) }) }}</b></div>
    </template>

    <template v-else-if="group === 'network' && network">
      <div class="rates">
        <div><span class="caption">{{ t('↓ Download') }}</span><div class="big mid">{{ formatRate(network.download) }}</div></div>
        <div><span class="caption">{{ t('↑ Upload') }}</span><div class="big mid">{{ formatRate(network.upload) }}</div></div>
      </div>
      <PanelSpark v-if="charts" :values="series(history, 'down')" :second="series(history, 'up')" :color="tint" />
      <div class="sub">
        <span v-if="network.type === 'wifi' && network.online" class="wifi" :title="`${network.wifi?.rssi ?? ''} dBm`">
          <i v-for="n in 4" :key="n" :class="{ on: n <= bars }" :style="{ height: `${n * 25}%` }" />
        </span>
        {{ netLine }}<template v-if="network.wifi && network.type === 'wifi'"> · {{ network.wifi.rssi }} dBm</template>
      </div>
    </template>

    <template v-else-if="group === 'disk' && disk">
      <div class="big">{{ formatBytes(disk.free, 0) }} <small>{{ t('livres de {total}', { total: formatBytes(disk.total, 0) }) }}</small></div>
      <div class="bar"><span :style="{ width: `${diskPercent}%` }" /></div>
      <div class="meta">{{ t('Leitura {read} · Escrita {write}', { read: formatRate(disk.read), write: formatRate(disk.write) }) }}</div>
      <PanelSpark v-if="charts" :values="series(history, 'read')" :second="series(history, 'write')" :color="tint" />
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
      <PanelSpark v-if="charts && gpu.usage != null" :values="series(history, 'gpu')" :color="tint" :max="100" />
    </template>

    <template v-else-if="group === 'system' && system">
      <div class="big name">{{ system.hostname }}</div>
      <div class="sub">macOS {{ system.osVersion }} · {{ system.chip }}</div>
      <div class="meta">{{ t('{model} · ligado há {time}', { model: system.model, time: formatDuration(system.uptime) }) }}</div>
    </template>

    <template v-else-if="group === 'activity' && activity">
      <div class="big name">{{ activity.frontApp ?? '—' }}</div>
      <div class="sub">{{ idle }}</div>
      <div v-if="volume" class="meta">{{ volume }}</div>
    </template>

    <template v-else-if="group === 'docker' && docker">
      <template v-if="docker.available">
        <div class="big">{{ docker.running }} <small>{{ t('de {total} rodando', { total: docker.total }) }}</small></div>
        <PanelSpark v-if="charts" :values="series(history, 'docker')" :color="tint" />
        <div class="kv"><span>{{ t('CPU · memória') }}</span><b>{{ formatPercent(docker.cpu) }} · {{ dockerMemory }}</b></div>
        <div v-if="!compact && docker.storage" class="kv">
          <span>{{ t('{n} imagens · disco', { n: docker.images }) }}</span>
          <b>{{ formatBytes(docker.storage.total, 0) }}</b>
        </div>
        <div v-for="c in compact ? [] : dockerTop" :key="c.id" class="kv">
          <span class="ellipsis">{{ c.name }}</span><b>{{ formatPercent(c.cpu) }} · {{ formatBytes(c.memory ?? 0) }}</b>
        </div>
      </template>
      <p v-else class="empty">{{ t('Docker parado ou não encontrado') }}</p>
    </template>
  </article>
</template>

<style scoped>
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
.card.compact :deep(.spark) { height: 28px; }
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
.ellipsis { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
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
