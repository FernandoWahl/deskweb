<widget>
{
  "name": "Lista curta",
  "description": "Até seis itens; comece um item com x para riscar",
  "icon": "checklist",
  "size": { "default": [2, 2], "min": [2, 1], "max": [4, 4] },
  "options": {
    "titulo": { "type": "text", "label": "Título", "default": "Hoje" },
    "item1": { "type": "text", "label": "Item 1", "default": "x Responder e-mails" },
    "item2": { "type": "text", "label": "Item 2", "default": "Revisar a apresentação" },
    "item3": { "type": "text", "label": "Item 3", "default": "Ligar para o banco" },
    "item4": { "type": "text", "label": "Item 4", "default": "" },
    "item5": { "type": "text", "label": "Item 5", "default": "" },
    "item6": { "type": "text", "label": "Item 6", "default": "" }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// O papel de parede não recebe cliques: para marcar como feito, comece o item com "x " em Opções.
const itens = computed(() => [1, 2, 3, 4, 5, 6]
  .map((n) => String(props.options[`item${n}`] || '').trim())
  .filter(Boolean)
  .map((texto) => (/^x\s+/i.test(texto) ? { texto: texto.replace(/^x\s+/i, ''), feito: true } : { texto, feito: false })))
const feitos = computed(() => itens.value.filter((i) => i.feito).length)
</script>

<template>
  <div class="card">
    <header><span>{{ options.titulo }}</span><small v-if="itens.length">{{ feitos }}/{{ itens.length }}</small></header>
    <ul>
      <li v-for="(item, i) in itens" :key="i" :class="{ feito: item.feito }">
        <svg viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="6.5" /><path v-if="item.feito" d="M5 8.2l2 2 4-4.4" /></svg>
        <span>{{ item.texto }}</span>
      </li>
    </ul>
    <p v-if="!itens.length">Escreva os itens em Opções.</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; gap: 8px; }
header { display: flex; justify-content: space-between; align-items: baseline; font-size: 13px; font-weight: 600; }
header small { font-weight: 400; opacity: 0.6; font-variant-numeric: tabular-nums; }
ul { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 6px; overflow: hidden; }
li { display: flex; align-items: center; gap: 8px; font-size: 13px; }
li span { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
svg { width: 15px; height: 15px; flex: none; fill: none; stroke: rgba(255, 255, 255, 0.55); stroke-width: 1.4; stroke-linecap: round; stroke-linejoin: round; }
.feito svg { stroke: #30d158; }
.feito span { text-decoration: line-through; opacity: 0.5; }
p { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
