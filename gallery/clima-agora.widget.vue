<widget>
{
  "name": "Clima agora",
  "description": "Temperatura, sensação, vento e o céu do seu lugar",
  "icon": "cloud.sun",
  "open": "app:com.apple.weather",
  "size": { "default": [2, 2], "min": [2, 1], "max": [3, 3] },
  "options": {},
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// O clima vem do app (Ajustes › Página padrão › Clima ao vivo): o widget não acessa a rede.
const tempo = computed(() => props.context && props.context.weather)
const cidade = computed(() => (props.context && props.context.settings.city) || '')
const CODIGOS = [
  [0, 'Céu limpo', 'sol'], [2, 'Poucas nuvens', 'nuvem-sol'], [3, 'Nublado', 'nuvem'], [48, 'Neblina', 'nuvem'],
  [57, 'Garoa', 'chuva'], [67, 'Chuva', 'chuva'], [77, 'Neve', 'neve'], [82, 'Pancadas de chuva', 'chuva'],
  [86, 'Neve', 'neve'], [99, 'Tempestade', 'raio'],
]
const ceu = computed(() => {
  const t = tempo.value
  if (!t) return null
  const [, nome, icone] = CODIGOS.find(([max]) => t.code <= max) || CODIGOS[CODIGOS.length - 1]
  return { nome, icone: !t.isDay && (icone === 'sol' || icone === 'nuvem-sol') ? 'lua' : icone }
})
const graus = (c) => props.format.temperature(c)
</script>

<template>
  <div class="card">
    <template v-if="tempo">
      <div class="topo">
        <b>{{ graus(tempo.temperature) }}</b>
        <svg viewBox="0 0 48 48" aria-hidden="true" class="icone">
          <g v-if="ceu.icone === 'sol' || ceu.icone === 'nuvem-sol'" class="sol"><circle cx="20" cy="18" r="8" /><path d="M20 4v4M20 28v4M6 18h4M30 18h4M10 8l3 3M27 25l3 3M10 28l3-3M27 11l3-3" /></g>
          <path v-if="ceu.icone === 'lua'" class="lua" d="M30 30a13 13 0 1 1-12-20 10 10 0 0 0 12 20z" />
          <path v-if="ceu.icone !== 'sol' && ceu.icone !== 'lua'" class="nuvem" d="M14 36h20a8 8 0 0 0 1-16 11 11 0 0 0-21 3 7 7 0 0 0 0 13z" />
          <path v-if="ceu.icone === 'chuva'" class="gota" d="M18 40l-2 5M26 40l-2 5M34 40l-2 5" />
          <path v-if="ceu.icone === 'neve'" class="gota" d="M18 42h.1M26 44h.1M34 42h.1" />
          <path v-if="ceu.icone === 'raio'" class="raio" d="M26 36l-4 6h6l-4 6" />
        </svg>
      </div>
      <span class="ceu">{{ ceu.nome }}</span>
      <div v-if="size.rows > 1" class="detalhes">
        <span v-if="tempo.apparent != null">Sensação {{ graus(tempo.apparent) }}</span>
        <span>Vento {{ format.wind(tempo.windSpeed) }}</span>
        <span v-if="cidade" class="cidade">{{ cidade }}</span>
      </div>
    </template>
    <p v-else>Ligue o Clima ao vivo em Ajustes › Página padrão.</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; justify-content: center; gap: 6px; }
.topo { display: flex; align-items: center; justify-content: space-between; }
b { font-size: min(38cqh, 30cqw); font-weight: 200; line-height: 1; }
.icone { width: min(38cqh, 30cqw); height: min(38cqh, 30cqw); fill: none; stroke-width: 2; stroke-linecap: round; }
.sol { stroke: #ffd60a; }
.lua { stroke: #e5e5ea; }
.nuvem { stroke: #f4f4f5; fill: rgba(20, 22, 28, 0.6); }
.gota { stroke: #64d2ff; stroke-width: 2.5; }
.raio { stroke: #ffd60a; }
.ceu { font-size: 14px; }
.detalhes { display: flex; flex-direction: column; gap: 2px; margin-top: auto; font-size: 12px; opacity: 0.7; }
.cidade { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
p { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
