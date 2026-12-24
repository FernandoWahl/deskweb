<script setup lang="ts">
import { computed } from 'vue'
import { formatBytes, formatDuration, formatPercent, formatRate } from '../deskweb/format'
import { t } from '../i18n/messages'
import CalendarSection from './CalendarSection.vue'
import type { Model } from './model'
import SegmentedControl from './SegmentedControl.vue'

const props = defineProps<{ model: Model }>()
const metrics = computed(() => props.model.draft.value!.metrics)

const GROUPS = [
  { id: 'cpu', icon: '\uE950', title: 'CPU', summary: 'Uso total e por núcleo' },
  { id: 'memory', icon: '\uE964', title: 'Memória', summary: 'Usada, total e swap' },
  { id: 'network', icon: '\uE839', title: 'Rede', summary: 'Download, upload, online, tipo de conexão, VPN, IP local e sinal do Wi-Fi' },
  { id: 'disk', icon: '\uEDA2', title: 'Disco', summary: 'Espaço por volume e leitura/escrita' },
  { id: 'power', icon: '\uE83F', title: 'Energia', summary: 'Bateria, carregando, tomada, tempo restante e economia de bateria' },
  { id: 'gpu', icon: '\uE790', title: 'GPU', summary: 'Uso da GPU' },
  { id: 'system', icon: '\uE770', title: 'Sistema', summary: 'Nome do computador, Windows, modelo, processador, tempo ligado e aparência' },
  { id: 'activity', icon: '\uE962', title: 'Uso', summary: 'App em primeiro plano, tempo sem uso, volume e mudo' },
  { id: 'docker', icon: '\uE7B8', title: 'Docker', summary: 'Containers, imagens, CPU e memória dos containers, saúde e espaço em disco, pela API local do Docker' },
]
const INTERVALS = [1, 2, 5, 10, 30].map((s) => ({ value: s, label: `${s} s` }))

const live = computed<Record<string, string | undefined>>(() => {
  const s = props.model.status.value?.system
  if (!s) return {}
  return {
    cpu: s.cpu && formatPercent(s.cpu.usage),
    memory: s.memory && `${formatBytes(s.memory.used)} / ${formatBytes(s.memory.total, 0)}`,
    network: s.network && `↓ ${formatRate(s.network.download)} · ↑ ${formatRate(s.network.upload)}`,
    disk: s.disk && t('{free} livres de {total}', { free: formatBytes(s.disk.free), total: formatBytes(s.disk.total, 0) }),
    power: s.power && (s.power.hasBattery ? `${s.power.percent ?? '?'}%` : t('Sem bateria')),
    gpu: s.gpu && formatPercent(s.gpu.usage),
    system: s.system && `${s.system.osVersion} · ${formatDuration(s.system.uptime)}`,
    activity: s.activity && `${s.activity.frontApp ?? '—'} · ${s.activity.volume ?? '?'}%`,
    docker: s.docker && (s.docker.available ? t('{running} de {total} rodando', { running: s.docker.running, total: s.docker.total }) : t('Docker parado ou não instalado')),
  }
})

function set(ids: string[], on: boolean) {
  const others = metrics.value.groups.filter((g) => !ids.includes(g))
  metrics.value.groups = on ? [...others, ...ids] : others
}

const status = computed(() => props.model.status.value)
/** O que está gravado; o interruptor é o rascunho. */
const listening = computed(() => props.model.overview.value!.settings.metrics.nowPlaying && status.value?.enabled)
const playing = computed(() => {
  const now = status.value?.nowPlaying.latest
  if (!now?.title) return t('agora: nada tocando')
  const who = [now.artist, now.app?.name].filter(Boolean).join(' · ')
  return t('agora: {title} — {who} ({state})', { title: now.title, who, state: now.playing ? t('tocando') : t('em pausa') })
})
const all = GROUPS.map((g) => g.id)
</script>

<template>
  <div class="stack">
    <p class="intro">{{ t('Dados do computador por grupo, usados pelo Painel do sistema.') }}</p>
    <section>
      <h3>{{ t('Atualização') }}</h3>
      <div class="card list">
        <div class="row">
          <span>{{ t('Coletar a cada') }}</span>
          <SegmentedControl v-model="metrics.interval" :label="t('Coletar a cada')" :choices="INTERVALS" />
        </div>
      </div>
    </section>
    <section>
      <div class="heading">
        <h3>{{ t('Grupos') }}</h3>
        <span>
          <button type="button" @click="set(all, true)">{{ t('Ligar todos') }}</button>
          <button type="button" @click="set(all, false)">{{ t('Desligar todos') }}</button>
        </span>
      </div>
      <div class="card list">
        <div v-for="g in GROUPS" :key="g.id" class="row group">
          <span class="icon" aria-hidden="true">{{ g.icon }}</span>
          <div class="label">
            <label :for="`group-${g.id}`">{{ t(g.title) }}</label>
            <small>{{ t(g.summary) }}</small>
            <small v-if="live[g.id]" class="live">{{ live[g.id] }}</small>
          </div>
          <input :id="`group-${g.id}`" type="checkbox" role="switch" :checked="metrics.groups.includes(g.id)" @change="set([g.id], ($event.target as HTMLInputElement).checked)" />
        </div>
      </div>
    </section>
    <section>
      <h3>{{ t('Tocando agora') }}</h3>
      <div class="card list">
        <div class="row group">
          <span class="icon" aria-hidden="true">{{ '\uE768' }}</span>
          <div class="label">
            <label for="now-playing">{{ t('Tocando agora') }}</label>
            <small>{{ t('Música ou vídeo de qualquer app (Spotify, YouTube no navegador, Media Player…), com capa, minutagem e os controles de tocar, pausar, avançar e ir para um ponto.') }}</small>
            <small v-if="metrics.nowPlaying && !listening">{{ t('Clique em Salvar para começar.') }}</small>
            <small v-else-if="listening && status?.nowPlaying.error" class="error">{{ status.nowPlaying.error }}</small>
            <small v-else-if="listening" class="live">{{ playing }}</small>
          </div>
          <input id="now-playing" v-model="metrics.nowPlaying" type="checkbox" role="switch" />
        </div>
      </div>
      <small class="note">{{ t('Vai só para a página padrão, em window.deskweb.nowPlaying: páginas por URL não recebem. O DeskWeb lê os mesmos controles de mídia que o Windows mostra junto do volume.') }}</small>
    </section>
    <CalendarSection v-model="metrics.calendar" :saved="model.overview.value!.settings.metrics.calendar" />
  </div>
</template>

<style scoped>
.heading { display: flex; justify-content: space-between; align-items: end; margin-bottom: 8px; }
.heading h3 { margin: 0; }
.heading span { display: flex; gap: 6px; }
.group .icon { font-size: 18px; color: var(--accent); }
.group .label { flex: 1; }
.group label { font-weight: 600; }
.live { font-family: 'Cascadia Mono', Consolas, monospace; }
</style>
