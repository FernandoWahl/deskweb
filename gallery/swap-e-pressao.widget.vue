<widget>
{
  "name": "Swap e pressão",
  "description": "Pressão de memória com o swap usado e a memória comprimida, para ver quando o Mac começa a engasgar",
  "icon": "gauge.with.needle",
  "open": "app:com.apple.ActivityMonitor",
  "size": { "default": [2, 1], "min": [1, 1], "max": [3, 2] },
  "options": {},
  "network": false,
  "platform": "mac",
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const GB = 1024 ** 3
const PRESSAO = {
  normal: { nome: 'Normal', cor: '#30d158', nivel: 1, dica: 'Memória de sobra' },
  warning: { nome: 'Alta', cor: '#ffd60a', nivel: 2, dica: 'O Mac já está comprimindo e usando swap' },
  critical: { nome: 'Crítica', cor: '#ff453a', nivel: 3, dica: 'Feche apps: o Mac vai ficar lento' },
}

const mem = computed(() => props.system && props.system.memory)
const pressao = computed(() => (mem.value && PRESSAO[mem.value.pressure]) || { nome: '—', cor: '#8e8e93', nivel: 0, dica: '' })
const gb = (bytes) => {
  const v = (bytes || 0) / GB
  const locale = (props.format && props.format.locale) || 'pt-BR'
  return new Intl.NumberFormat(locale, { maximumFractionDigits: v >= 10 ? 0 : 1 }).format(v)
}
const swapPct = computed(() => (mem.value && mem.value.swapTotal > 0 ? (mem.value.swapUsed / mem.value.swapTotal) * 100 : 0))
</script>

<template>
  <div class="card" :style="{ '--cor': pressao.cor }">
    <template v-if="mem">
      <div class="topo">
        <span class="medidor" aria-hidden="true">
          <i v-for="n in 3" :key="n" :class="{ on: n <= pressao.nivel }" />
        </span>
        <small>Pressão</small>
        <b>{{ pressao.nome }}</b>
      </div>
      <div class="detalhes">
        <div class="linha"><span>Swap</span><b>{{ mem.swapTotal > 0 ? `${gb(mem.swapUsed)} de ${gb(mem.swapTotal)} GB` : 'sem uso' }}</b></div>
        <div class="barra"><i :style="{ width: `${swapPct}%` }" /></div>
        <div class="linha"><span>Comprimida</span><b>{{ gb(mem.compressed) }} GB</b></div>
      </div>
      <p v-if="size.rows > 1" class="dica">{{ pressao.dica }}</p>
    </template>
    <p v-else class="vazio">Ligue Memória em Ajustes › Monitoramento.</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; justify-content: center; gap: 8px; }
.topo { display: flex; align-items: center; gap: 8px; min-width: 0; }
.topo small { font-size: 11px; text-transform: uppercase; letter-spacing: 0.06em; opacity: 0.6; }
.topo b { margin-left: auto; font-size: min(20cqh, 18px); font-weight: 500; color: var(--cor); white-space: nowrap; }
.medidor { display: flex; align-items: flex-end; gap: 3px; height: min(18cqh, 16px); }
.medidor i { width: 7px; border-radius: 2px; background: rgba(255, 255, 255, 0.15); }
.medidor i:nth-child(1) { height: 40%; }
.medidor i:nth-child(2) { height: 70%; }
.medidor i:nth-child(3) { height: 100%; }
.medidor i.on { background: var(--cor); }
.detalhes { display: flex; flex-direction: column; gap: 4px; min-width: 0; font-size: 11px; }
.linha { display: flex; justify-content: space-between; gap: 8px; }
.linha span { opacity: 0.6; }
.linha b { font-weight: 500; font-variant-numeric: tabular-nums; white-space: nowrap; }
.barra { height: 4px; border-radius: 2px; background: rgba(255, 255, 255, 0.12); overflow: hidden; }
.barra i { display: block; height: 100%; background: var(--cor); }
.dica { margin: 0; font-size: 11px; opacity: 0.6; }
.vazio { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
