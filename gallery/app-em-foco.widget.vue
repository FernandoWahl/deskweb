<widget>
{
  "name": "App em foco",
  "description": "O app em primeiro plano e há quanto tempo o teclado e o mouse estão parados",
  "icon": "macwindow",
  "size": { "default": [2, 1], "min": [1, 1], "max": [4, 2] },
  "options": {
    "ocioso": {
      "type": "number",
      "label": "Ocioso a partir de (min)",
      "default": 5,
      "min": 1,
      "max": 60,
      "step": 1,
      "help": "Depois desse tempo sem teclado e mouse, o widget mostra que você saiu."
    }
  },
  "open": "app:com.apple.ActivityMonitor",
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const activity = computed(() => props.system && props.system.activity)
const limite = computed(() => Math.max(1, Number(props.options && props.options.ocioso) || 5) * 60)
const ausente = computed(() => !!activity.value && activity.value.idle >= limite.value)

function duracao(segundos) {
  const s = Math.max(0, Math.round(segundos))
  if (s < 60) return `${s} s`
  const min = Math.floor(s / 60)
  if (min < 60) return `${min} min`
  const h = Math.floor(min / 60)
  return min % 60 ? `${h} h ${min % 60} min` : `${h} h`
}

const estado = computed(() => {
  const a = activity.value
  if (!a) return ''
  if (a.idle < 60) return 'Em uso agora'
  return ausente.value ? `Ausente há ${duracao(a.idle)}` : `Parado há ${duracao(a.idle)}`
})
// Um clique traz o app de volta para a frente; sem saber qual, vale o "open" (Monitor de Atividade).
function abrirApp(evento) {
  const id = activity.value && activity.value.frontAppId
  const api = window.deskweb
  if (!id || id === 'me.fwahl.deskweb' || !api || typeof api.openApp !== 'function') return
  evento.stopPropagation()
  api.openApp(id)
}
const inicial = computed(() => {
  const nome = (activity.value && activity.value.frontApp) || ''
  return nome.trim().charAt(0).toUpperCase() || '?'
})
</script>

<template>
  <div class="card" :class="{ ausente, alto: size.rows > 1 }" @click="abrirApp">
    <template v-if="activity">
      <div class="linha">
        <span class="icone">{{ inicial }}</span>
        <div class="texto">
          <small>Em foco</small>
          <b>{{ activity.frontApp || '—' }}</b>
        </div>
      </div>
      <p class="estado"><i />{{ estado }}</p>
      <p v-if="size.rows > 1 && activity.frontAppId" class="id">{{ activity.frontAppId }}</p>
    </template>
    <p v-else class="vazio">Ligue Uso em Ajustes › Monitoramento.</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; justify-content: center; gap: 8px; }
.linha { display: flex; align-items: center; gap: 10px; min-width: 0; }
.icone {
  flex: none;
  display: grid;
  place-items: center;
  width: min(42cqh, 34px);
  height: min(42cqh, 34px);
  border-radius: 9px;
  background: linear-gradient(160deg, #64d2ff, #0a84ff);
  font-weight: 600;
  font-size: min(22cqh, 17px);
}
.texto { display: flex; flex-direction: column; min-width: 0; }
.texto small { font-size: 11px; text-transform: uppercase; letter-spacing: 0.06em; opacity: 0.6; }
.texto b { font-size: min(26cqh, 22px); font-weight: 500; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.estado { display: flex; align-items: center; gap: 6px; margin: 0; font-size: 12px; opacity: 0.8; }
.estado i { width: 7px; height: 7px; border-radius: 50%; background: #30d158; }
.ausente .estado i { background: #ffd60a; }
.ausente .icone { filter: grayscale(0.7); opacity: 0.7; }
.id { margin: 0; font-size: 11px; opacity: 0.45; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.vazio { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
