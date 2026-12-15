<widget>
{
  "name": "Nota fixa",
  "description": "Um lembrete na mesa, com a cor que você escolher",
  "icon": "note.text",
  "size": { "default": [2, 2], "min": [1, 1], "max": [6, 4] },
  "options": {
    "texto": { "type": "text", "label": "Texto", "multiline": true, "default": "Beber água / Alongar a cada hora", "placeholder": "Seu lembrete",
      "help": "Cada linha vira uma linha da nota (/ também quebra a linha)." },
    "cor": { "type": "color", "label": "Cor do papel", "default": "#ffd60a" },
    "tamanho": { "type": "choice", "label": "Letra", "default": "m", "choices": [
      { "value": "p", "label": "Pequena" }, { "value": "m", "label": "Média" }, { "value": "g", "label": "Grande" }
    ] }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const linhas = computed(() => String(props.options.texto || '').split(/[\n/]/).map((l) => l.trim()).filter(Boolean))
// Texto escuro ou claro conforme a cor do papel.
const tinta = computed(() => {
  const m = /^#?([0-9a-f]{6})$/i.exec(props.options.cor || '')
  if (!m) return '#1c1c1e'
  const n = Number.parseInt(m[1], 16)
  const luz = (0.299 * (n >> 16) + 0.587 * ((n >> 8) & 255) + 0.114 * (n & 255)) / 255
  return luz > 0.6 ? '#1c1c1e' : '#ffffff'
})
const TAMANHO = { p: '13px', m: '17px', g: '24px' }
</script>

<template>
  <div class="card nota" :style="{ background: options.cor, color: tinta, fontSize: TAMANHO[options.tamanho] || '17px' }">
    <p v-for="(l, i) in linhas" :key="i">{{ l }}</p>
  </div>
</template>

<style>
.nota { display: flex; flex-direction: column; gap: 6px; border: 0; border-radius: 6px 6px 18px 6px; box-shadow: 0 8px 24px rgba(0, 0, 0, 0.3); backdrop-filter: none; -webkit-backdrop-filter: none; }
p { margin: 0; line-height: 1.3; font-weight: 500; overflow-wrap: anywhere; }
</style>
