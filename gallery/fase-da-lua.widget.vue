<widget>
{
  "name": "Fase da lua",
  "description": "A lua de hoje desenhada, com a próxima lua cheia",
  "icon": "moonphase.waxing.gibbous",
  "open": "app:com.apple.weather",
  "size": { "default": [1, 1], "min": [1, 1], "max": [2, 2] },
  "options": {},
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const SINODICO = 29.530588853
const REFERENCIA = Date.UTC(2000, 0, 6, 18, 14) // uma lua nova conhecida
const agora = ref(Date.now())
let timer
onMounted(() => { timer = setInterval(() => { agora.value = Date.now() }, 10 * 60 * 1000) })
onUnmounted(() => clearInterval(timer))

const idade = computed(() => ((((agora.value - REFERENCIA) / 86400000) % SINODICO) + SINODICO) % SINODICO)
const fracao = computed(() => idade.value / SINODICO) // 0 nova, 0,5 cheia
const iluminada = computed(() => Math.round(((1 - Math.cos(2 * Math.PI * fracao.value)) / 2) * 100))
const NOMES = ['Lua nova', 'Crescente', 'Quarto crescente', 'Crescente gibosa', 'Lua cheia', 'Minguante gibosa', 'Quarto minguante', 'Minguante']
const nome = computed(() => NOMES[Math.round(fracao.value * 8) % 8])
const sul = computed(() => ((props.context && props.context.settings.latitude) || 0) < 0)

// Contorno da parte iluminada: semicírculo do lado aceso + elipse do terminador.
const caminho = computed(() => {
  const f = fracao.value
  const crescente = f < 0.5
  const k = Math.cos(2 * Math.PI * f) // 1 nova, -1 cheia
  const rx = Math.abs(k) * 40
  const ladoAceso = crescente ? 1 : 0
  const terminador = (crescente ? k <= 0 : k > 0) ? 1 : 0 // varre pelo lado escuro (fina) ou pelo aceso (gibosa)
  return `M50 10 A40 40 0 0 ${ladoAceso} 50 90 A${rx} 40 0 0 ${terminador} 50 10 Z`
})
const proximaCheia = computed(() => {
  const faltam = ((0.5 - fracao.value + 1) % 1) * SINODICO
  return props.format.date(new Date(agora.value + faltam * 86400000), 'short')
})
</script>

<template>
  <div class="card">
    <svg viewBox="0 0 100 100" :class="{ sul }" role="img" :aria-label="nome">
      <circle cx="50" cy="50" r="40" class="sombra" />
      <path :d="caminho" class="luz" />
    </svg>
    <div class="texto">
      <b>{{ nome }}</b>
      <span>{{ iluminada }}% iluminada</span>
      <span v-if="size.rows > 1">Cheia em {{ proximaCheia }}</span>
    </div>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 6px; padding: 10px; }
svg { width: min(58cqh, 80cqw); height: min(58cqh, 80cqw); }
svg.sul { transform: scaleX(-1); }
.sombra { fill: rgba(255, 255, 255, 0.08); stroke: rgba(255, 255, 255, 0.15); }
.luz { fill: #f2efe4; }
.texto { display: flex; flex-direction: column; align-items: center; gap: 1px; text-align: center; }
b { font-size: min(11cqh, 14px); font-weight: 600; }
span { font-size: min(9cqh, 12px); opacity: 0.7; }
</style>
