<widget>
{
  "name": "Sobre este computador",
  "description": "Nome, chip, versão do sistema, modelo e há quanto tempo está ligado",
  "icon": "laptopcomputer",
  "open": "app:com.apple.SystemProfiler",
  "size": { "default": [2, 1], "min": [2, 1], "max": [3, 2] },
  "options": {},
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const mac = computed(() => props.system && props.system.system)

/** No Windows a versão já vem com o nome. */
const sistema = computed(() => (/^\d/.test(mac.value.osVersion) ? `macOS ${mac.value.osVersion}` : mac.value.osVersion))

function duracao(segundos) {
  const min = Math.floor((segundos || 0) / 60)
  const h = Math.floor(min / 60)
  const d = Math.floor(h / 24)
  if (d > 0) return h % 24 ? `${d} d ${h % 24} h` : `${d} d`
  if (h > 0) return `${h} h ${min % 60} min`
  return `${min} min`
}

const ligadoDesde = computed(() => {
  const m = mac.value
  if (!m || !m.bootTime) return ''
  const locale = (props.format && props.format.locale) || 'pt-BR'
  return new Intl.DateTimeFormat(locale, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }).format(new Date(m.bootTime))
})
</script>

<template>
  <div class="card">
    <template v-if="mac">
      <div class="topo">
        <svg viewBox="0 0 24 24" aria-hidden="true">
          <rect x="4" y="5" width="16" height="11" rx="1.6" />
          <path d="M2 19h20" />
        </svg>
        <div class="nome">
          <b>{{ mac.hostname }}</b>
          <small>{{ mac.chip }} · {{ sistema }}</small>
        </div>
      </div>
      <ul>
        <li><span>Ligado há</span><b>{{ duracao(mac.uptime) }}</b></li>
        <li v-if="size.rows > 1 && ligadoDesde"><span>Desde</span><b>{{ ligadoDesde }}</b></li>
        <li v-if="size.rows > 1"><span>Modelo</span><b>{{ mac.model }}</b></li>
      </ul>
    </template>
    <p v-else class="vazio">Ligue Sistema em Ajustes › Monitoramento.</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; justify-content: center; gap: 8px; }
.topo { display: flex; align-items: center; gap: 10px; min-width: 0; }
svg { flex: none; width: min(40cqh, 32px); height: min(40cqh, 32px); fill: none; stroke: currentColor; stroke-width: 1.6; stroke-linecap: round; opacity: 0.85; }
.nome { display: flex; flex-direction: column; min-width: 0; }
.nome b { font-size: min(24cqh, 19px); font-weight: 500; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.nome small { font-size: 11px; opacity: 0.6; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
ul { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 3px; font-size: 11px; }
li { display: flex; justify-content: space-between; gap: 10px; }
li span { opacity: 0.6; }
li b { font-weight: 500; font-variant-numeric: tabular-nums; white-space: nowrap; }
.vazio { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
