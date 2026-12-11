<widget>
{
  "name": "Meu widget",
  "description": "Um widget em branco para começar",
  "icon": "square.dashed",
  "size": { "default": [2, 2], "min": [1, 1], "max": [6, 4] },
  "options": {
    "texto": { "type": "text", "label": "Texto", "default": "Olá" }
  },
  "network": false
}
</widget>

<!--
  Um widget do DeskWeb é um componente Vue 3 num arquivo só. Guia completo: DeskWeb › Ajustes › Guia de widgets.
  - <widget>: configuração em JSON (nome, ícone do SF Symbols, tamanhos em quadros [colunas, linhas], opções).
    Tipos de opção: text, number, toggle, choice, date, color. Elas aparecem em "Opções…" nos Ajustes.
  - <script setup>: só JavaScript e só imports de 'vue'.
  - Props: size { cols, rows, width, height }, options, system (Monitoramento) e context (tela, ajustes, clima).
  - <style>: fica dentro do Shadow DOM do widget. A classe .card já vem pronta (fundo de vidro).
    Use cqw/cqh para o texto acompanhar o tamanho.
-->

<script setup>
const props = defineProps(['size', 'options', 'system', 'context', 'format'])
</script>

<template>
  <div class="card">
    <p>{{ options.texto }}</p>
    <small>{{ size.cols }} × {{ size.rows }} quadros</small>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; justify-content: center; align-items: center; gap: 4px; }
p { margin: 0; font-size: min(28cqh, 16cqw); font-weight: 300; }
small { opacity: 0.6; font-size: 12px; }
</style>
