<widget>
{
  "name": "Relógio mundial",
  "description": "Até quatro cidades, com dia e noite e a diferença de horas",
  "icon": "globe.americas",
  "open": "app:com.apple.clock",
  "size": { "default": [2, 2], "min": [2, 1], "max": [4, 2] },
  "options": {
    "cidade1": { "type": "choice", "label": "Cidade 1", "default": "America/New_York", "choices": [
      { "value": "", "label": "Nenhuma" }, { "value": "America/Sao_Paulo", "label": "São Paulo" }, { "value": "America/Manaus", "label": "Manaus" },
      { "value": "America/Buenos_Aires", "label": "Buenos Aires" }, { "value": "America/Mexico_City", "label": "Cidade do México" },
      { "value": "America/New_York", "label": "Nova York" }, { "value": "America/Chicago", "label": "Chicago" }, { "value": "America/Los_Angeles", "label": "Los Angeles" },
      { "value": "Europe/Lisbon", "label": "Lisboa" }, { "value": "Europe/London", "label": "Londres" }, { "value": "Europe/Madrid", "label": "Madri" },
      { "value": "Europe/Paris", "label": "Paris" }, { "value": "Europe/Berlin", "label": "Berlim" }, { "value": "Europe/Moscow", "label": "Moscou" },
      { "value": "Asia/Dubai", "label": "Dubai" }, { "value": "Asia/Kolkata", "label": "Nova Délhi" }, { "value": "Asia/Singapore", "label": "Singapura" },
      { "value": "Asia/Shanghai", "label": "Xangai" }, { "value": "Asia/Tokyo", "label": "Tóquio" }, { "value": "Australia/Sydney", "label": "Sydney" },
      { "value": "Pacific/Auckland", "label": "Auckland" }, { "value": "UTC", "label": "UTC" }
    ] },
    "cidade2": { "type": "choice", "label": "Cidade 2", "default": "Europe/London", "choices": [
      { "value": "", "label": "Nenhuma" }, { "value": "America/Sao_Paulo", "label": "São Paulo" }, { "value": "America/Manaus", "label": "Manaus" },
      { "value": "America/Buenos_Aires", "label": "Buenos Aires" }, { "value": "America/Mexico_City", "label": "Cidade do México" },
      { "value": "America/New_York", "label": "Nova York" }, { "value": "America/Chicago", "label": "Chicago" }, { "value": "America/Los_Angeles", "label": "Los Angeles" },
      { "value": "Europe/Lisbon", "label": "Lisboa" }, { "value": "Europe/London", "label": "Londres" }, { "value": "Europe/Madrid", "label": "Madri" },
      { "value": "Europe/Paris", "label": "Paris" }, { "value": "Europe/Berlin", "label": "Berlim" }, { "value": "Europe/Moscow", "label": "Moscou" },
      { "value": "Asia/Dubai", "label": "Dubai" }, { "value": "Asia/Kolkata", "label": "Nova Délhi" }, { "value": "Asia/Singapore", "label": "Singapura" },
      { "value": "Asia/Shanghai", "label": "Xangai" }, { "value": "Asia/Tokyo", "label": "Tóquio" }, { "value": "Australia/Sydney", "label": "Sydney" },
      { "value": "Pacific/Auckland", "label": "Auckland" }, { "value": "UTC", "label": "UTC" }
    ] },
    "cidade3": { "type": "choice", "label": "Cidade 3", "default": "Asia/Tokyo", "choices": [
      { "value": "", "label": "Nenhuma" }, { "value": "America/Sao_Paulo", "label": "São Paulo" }, { "value": "America/Manaus", "label": "Manaus" },
      { "value": "America/Buenos_Aires", "label": "Buenos Aires" }, { "value": "America/Mexico_City", "label": "Cidade do México" },
      { "value": "America/New_York", "label": "Nova York" }, { "value": "America/Chicago", "label": "Chicago" }, { "value": "America/Los_Angeles", "label": "Los Angeles" },
      { "value": "Europe/Lisbon", "label": "Lisboa" }, { "value": "Europe/London", "label": "Londres" }, { "value": "Europe/Madrid", "label": "Madri" },
      { "value": "Europe/Paris", "label": "Paris" }, { "value": "Europe/Berlin", "label": "Berlim" }, { "value": "Europe/Moscow", "label": "Moscou" },
      { "value": "Asia/Dubai", "label": "Dubai" }, { "value": "Asia/Kolkata", "label": "Nova Délhi" }, { "value": "Asia/Singapore", "label": "Singapura" },
      { "value": "Asia/Shanghai", "label": "Xangai" }, { "value": "Asia/Tokyo", "label": "Tóquio" }, { "value": "Australia/Sydney", "label": "Sydney" },
      { "value": "Pacific/Auckland", "label": "Auckland" }, { "value": "UTC", "label": "UTC" }
    ] },
    "cidade4": { "type": "choice", "label": "Cidade 4", "default": "", "choices": [
      { "value": "", "label": "Nenhuma" }, { "value": "America/Sao_Paulo", "label": "São Paulo" }, { "value": "America/Manaus", "label": "Manaus" },
      { "value": "America/Buenos_Aires", "label": "Buenos Aires" }, { "value": "America/Mexico_City", "label": "Cidade do México" },
      { "value": "America/New_York", "label": "Nova York" }, { "value": "America/Chicago", "label": "Chicago" }, { "value": "America/Los_Angeles", "label": "Los Angeles" },
      { "value": "Europe/Lisbon", "label": "Lisboa" }, { "value": "Europe/London", "label": "Londres" }, { "value": "Europe/Madrid", "label": "Madri" },
      { "value": "Europe/Paris", "label": "Paris" }, { "value": "Europe/Berlin", "label": "Berlim" }, { "value": "Europe/Moscow", "label": "Moscou" },
      { "value": "Asia/Dubai", "label": "Dubai" }, { "value": "Asia/Kolkata", "label": "Nova Délhi" }, { "value": "Asia/Singapore", "label": "Singapura" },
      { "value": "Asia/Shanghai", "label": "Xangai" }, { "value": "Asia/Tokyo", "label": "Tóquio" }, { "value": "Australia/Sydney", "label": "Sydney" },
      { "value": "Pacific/Auckland", "label": "Auckland" }, { "value": "UTC", "label": "UTC" }
    ] }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const NOMES = {
  'America/Sao_Paulo': 'São Paulo', 'America/Manaus': 'Manaus', 'America/Buenos_Aires': 'Buenos Aires', 'America/Mexico_City': 'Cidade do México',
  'America/New_York': 'Nova York', 'America/Chicago': 'Chicago', 'America/Los_Angeles': 'Los Angeles', 'Europe/Lisbon': 'Lisboa',
  'Europe/London': 'Londres', 'Europe/Madrid': 'Madri', 'Europe/Paris': 'Paris', 'Europe/Berlin': 'Berlim', 'Europe/Moscow': 'Moscou',
  'Asia/Dubai': 'Dubai', 'Asia/Kolkata': 'Nova Délhi', 'Asia/Singapore': 'Singapura', 'Asia/Shanghai': 'Xangai', 'Asia/Tokyo': 'Tóquio',
  'Australia/Sydney': 'Sydney', 'Pacific/Auckland': 'Auckland', UTC: 'UTC',
}

const agora = ref(new Date())
let timer
onMounted(() => { timer = setInterval(() => { agora.value = new Date() }, 15 * 1000) })
onUnmounted(() => clearInterval(timer))

// Minutos de diferença entre um fuso e o do Mac, a partir das partes da data em cada um.
function minutosEm(zona, data) {
  const p = Object.fromEntries(new Intl.DateTimeFormat('en-US', { timeZone: zona, hourCycle: 'h23', year: 'numeric', month: 'numeric', day: 'numeric', hour: 'numeric', minute: 'numeric' })
    .formatToParts(data).map((x) => [x.type, Number(x.value)]))
  return Date.UTC(p.year, p.month - 1, p.day, p.hour, p.minute) / 60000
}

const cidades = computed(() => {
  const o = props.options
  const zonas = [o.cidade1, o.cidade2, o.cidade3, o.cidade4].filter(Boolean).slice(0, props.size.rows === 1 ? 2 : 4)
  const local = minutosEm(Intl.DateTimeFormat().resolvedOptions().timeZone, agora.value)
  return zonas.map((zona) => {
    const diferenca = (minutosEm(zona, agora.value) - local) / 60
    const hora = new Intl.DateTimeFormat(props.format.locale, { timeZone: zona, hour: 'numeric', minute: '2-digit', hourCycle: props.format.hourCycle }).format(agora.value)
    const h = new Date(agora.value.getTime() + diferenca * 3600000).getHours()
    const dia = diferenca === 0 ? '' : `${diferenca > 0 ? '+' : '−'}${Math.abs(diferenca)} h`
    return { zona, nome: NOMES[zona] || zona, hora, noite: h < 6 || h >= 19, dia }
  })
})
</script>

<template>
  <div class="card" :class="{ larga: size.cols > 2 }">
    <div v-for="c in cidades" :key="c.zona" class="cidade">
      <span class="ponto" :class="{ noite: c.noite }" />
      <div class="nome"><span>{{ c.nome }}</span><small>{{ c.dia || 'Mesmo horário' }}</small></div>
      <b>{{ c.hora }}</b>
    </div>
    <p v-if="!cidades.length">Escolha as cidades em Opções.</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; justify-content: space-evenly; gap: 4px; }
.card.larga { display: grid; grid-template-columns: 1fr 1fr; align-content: space-evenly; column-gap: 18px; }
.cidade { display: flex; align-items: center; gap: 8px; min-width: 0; }
.ponto { width: 8px; height: 8px; border-radius: 50%; background: #ffd60a; flex: none; }
.ponto.noite { background: #5e5ce6; }
.nome { display: flex; flex-direction: column; min-width: 0; flex: 1; }
.nome span { font-size: 13px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.nome small { font-size: 11px; opacity: 0.55; }
b { font-size: min(18px, 9cqw); font-weight: 400; font-variant-numeric: tabular-nums; white-space: nowrap; }
p { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
