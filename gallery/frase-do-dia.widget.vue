<widget>
{
  "name": "Frase do dia",
  "description": "Um provérbio popular por dia, que muda à meia-noite",
  "icon": "quote.opening",
  "size": { "default": [4, 1], "min": [2, 1], "max": [6, 2] },
  "options": {
    "alinhar": { "type": "choice", "label": "Alinhamento", "default": "left", "choices": [
      { "value": "left", "label": "Esquerda" }, { "value": "center", "label": "Centro" }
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

// Provérbios de domínio público. Para trocar, edite esta lista (o arquivo é seu depois de instalado).
const FRASES = [
  'Devagar se vai ao longe.', 'Água mole em pedra dura, tanto bate até que fura.', 'Quem planta colhe.',
  'De grão em grão, a galinha enche o papo.', 'A pressa é inimiga da perfeição.', 'Quem não arrisca não petisca.',
  'Mais vale um pássaro na mão do que dois voando.', 'Cada um dá o que tem.', 'Depois da tempestade vem a bonança.',
  'Quem espera sempre alcança.', 'Não deixe para amanhã o que pode fazer hoje.', 'Uma andorinha só não faz verão.',
  'Quem tem boca vai a Roma.', 'O hábito faz o monge.', 'Em boca fechada não entra mosquito.',
  'A união faz a força.', 'Pouco a pouco se vai ao longe.', 'Antes tarde do que nunca.',
  'Quem semeia vento colhe tempestade.', 'Melhor prevenir do que remediar.', 'Ninguém nasce sabendo.',
  'O seguro morreu de velho.', 'Há males que vêm para bem.', 'Quem procura acha.',
  'Uma mão lava a outra.', 'Pensar não ocupa lugar.', 'O saber não ocupa lugar.',
  'Quem conta um conto aumenta um ponto.', 'Não há mal que sempre dure.', 'Cão que ladra não morde.',
  'O que os olhos não veem o coração não sente.', 'Quem ri por último ri melhor.', 'Gato escaldado tem medo de água fria.',
  'Nem tudo que reluz é ouro.', 'A ocasião faz o ladrão.', 'Quem não tem cão caça com gato.',
]
const hoje = ref(new Date())
let timer
onMounted(() => { timer = setInterval(() => { hoje.value = new Date() }, 10 * 60 * 1000) })
onUnmounted(() => clearInterval(timer))
const frase = computed(() => {
  const d = hoje.value
  const dia = Math.floor((Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()) - Date.UTC(d.getFullYear(), 0, 0)) / 86400000)
  return FRASES[(dia + d.getFullYear() * 7) % FRASES.length]
})
</script>

<template>
  <div class="card" :style="{ textAlign: options.alinhar }">
    <q>{{ frase }}</q>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; justify-content: center; }
q { font-size: min(30cqh, 20px); font-weight: 300; line-height: 1.3; font-style: italic; quotes: '“' '”'; }
</style>
