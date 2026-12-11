<widget>
{
  "name": "Clima",
  "description": "Temperatura e tempo agora, da cidade do Céu ao vivo",
  "icon": "cloud.sun",
  "size": { "default": [2, 1], "min": [1, 1], "max": [4, 2] },
  "options": {
    "sensacao": { "type": "toggle", "label": "Mostrar sensação térmica", "default": true }
  },
  "network": false
}
</widget>

<!--
  O clima vem do app (context.weather), que já busca na internet quando "Clima ao vivo" está ligado
  na Página padrão. Por isso o widget em si não precisa de rede.
-->

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const DESCRICAO = [
  [0, 'Céu limpo'], [3, 'Nublado'], [48, 'Neblina'], [57, 'Garoa'], [67, 'Chuva'],
  [77, 'Neve'], [82, 'Pancadas de chuva'], [86, 'Neve'], [99, 'Tempestade'],
]
const tempo = computed(() => props.context && props.context.weather)
// format.temperature converte para °F quando é o escolhido em Ajustes › Idioma e formatos.
const graus = (celsius) => (props.format ? props.format.temperature(celsius) : `${Math.round(celsius)}°`)
const cidade = computed(() => (props.context && props.context.settings.city) || '')
const descricao = computed(() => {
  if (!tempo.value) return ''
  const code = tempo.value.code
  if (code === 1 || code === 2) return 'Poucas nuvens'
  const item = DESCRICAO.find(([max]) => code <= max)
  return item ? item[1] : ''
})
</script>

<template>
  <div class="card">
    <template v-if="tempo">
      <b>{{ graus(tempo.temperature) }}</b>
      <div class="info">
        <span>{{ descricao }}</span>
        <small v-if="options.sensacao && tempo.apparent != null">Sensação {{ graus(tempo.apparent) }}</small>
        <small v-if="size.rows > 1 && cidade">{{ cidade }}</small>
      </div>
    </template>
    <p v-else>Ligue o Clima ao vivo na Página padrão.</p>
  </div>
</template>

<style>
.card { display: flex; align-items: center; gap: 12px; }
b { font-size: min(56cqh, 28cqw); font-weight: 200; line-height: 1; }
.info { display: flex; flex-direction: column; gap: 2px; }
span { font-size: 14px; }
small { font-size: 12px; opacity: 0.65; }
p { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
