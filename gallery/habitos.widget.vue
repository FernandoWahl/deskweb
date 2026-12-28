<widget>
{
  "name": "Hábitos",
  "description": "Marque o que fez hoje e veja a sequência de cada hábito",
  "icon": "checkmark.circle",
  "size": { "default": [3, 2], "min": [2, 2], "max": [4, 4] },
  "options": {
    "habito1": {"type": "text", "label": "Hábito 1", "default": "Treinar", "placeholder": "Nome", "group": "Hábito 1"},
    "dias1": {"type": "choice", "label": "Quando", "choices": [{"value": "todos", "label": "Todos os dias"}, {"value": "uteis", "label": "Dias úteis"}, {"value": "fds", "label": "Fim de semana"}], "default": "todos", "group": "Hábito 1", "help": "Dias de folga não quebram a sequência."},
    "habito2": {"type": "text", "label": "Hábito 2", "default": "Ler 20 minutos", "placeholder": "Nome", "group": "Hábito 2"},
    "dias2": {"type": "choice", "label": "Quando", "choices": [{"value": "todos", "label": "Todos os dias"}, {"value": "uteis", "label": "Dias úteis"}, {"value": "fds", "label": "Fim de semana"}], "default": "todos", "group": "Hábito 2"},
    "habito3": {"type": "text", "label": "Hábito 3", "default": "Meditar", "placeholder": "Nome", "group": "Hábito 3"},
    "dias3": {"type": "choice", "label": "Quando", "choices": [{"value": "todos", "label": "Todos os dias"}, {"value": "uteis", "label": "Dias úteis"}, {"value": "fds", "label": "Fim de semana"}], "default": "todos", "group": "Hábito 3"},
    "habito4": {"type": "text", "label": "Hábito 4", "default": "Estudar inglês", "placeholder": "Nome", "group": "Hábito 4"},
    "dias4": {"type": "choice", "label": "Quando", "choices": [{"value": "todos", "label": "Todos os dias"}, {"value": "uteis", "label": "Dias úteis"}, {"value": "fds", "label": "Fim de semana"}], "default": "uteis", "group": "Hábito 4"},
    "habito5": {"type": "text", "label": "Hábito 5", "default": "", "placeholder": "Nome", "group": "Hábito 5"},
    "dias5": {"type": "choice", "label": "Quando", "choices": [{"value": "todos", "label": "Todos os dias"}, {"value": "uteis", "label": "Dias úteis"}, {"value": "fds", "label": "Fim de semana"}], "default": "todos", "group": "Hábito 5"},
    "habito6": {"type": "text", "label": "Hábito 6", "default": "", "placeholder": "Nome", "group": "Hábito 6"},
    "dias6": {"type": "choice", "label": "Quando", "choices": [{"value": "todos", "label": "Todos os dias"}, {"value": "uteis", "label": "Dias úteis"}, {"value": "fds", "label": "Fim de semana"}], "default": "todos", "group": "Hábito 6"}
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// Os registros ficam no armazenamento da página do DeskWeb, e o começo da chave os põe no backup do app. A chave não muda
// entre versões do widget. Antes de gravar lê de novo: o mesmo widget pode estar em outra tela ou em outro perfil.
const chave = () => 'deskweb.registros.habitos'
const agora = ref(new Date())
const semEspaco = ref(false)

function ler() {
  let bruto = null
  try {
    bruto = localStorage.getItem(chave())
    const salvo = JSON.parse(bruto || '{}')
    if (salvo && typeof salvo === 'object' && !Array.isArray(salvo)) return salvo
  } catch (e) { /* ilegível: guarda uma cópia abaixo, antes que o próximo clique grave por cima */ }
  try { if (bruto) localStorage.setItem(`${chave()}.danificado`, bruto) } catch (e) { /* sem espaço */ }
  return {}
}
const dados = ref(ler())

function mudar(altera) {
  const novo = ler()
  altera(novo)
  try {
    localStorage.setItem(chave(), JSON.stringify(novo))
    semEspaco.value = false
    dados.value = novo
  } catch (e) {
    semEspaco.value = true
  }
}

function atualizar() {
  agora.value = new Date()
  dados.value = ler()
}
let timer
onMounted(() => { timer = setInterval(atualizar, 5000) }) // vira o dia e acompanha as outras telas
onUnmounted(() => clearInterval(timer))

const diaAntes = (n) => new Date(agora.value.getFullYear(), agora.value.getMonth(), agora.value.getDate() - n)
const doDia = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
const interativo = computed(() => !!(props.context && props.context.interactive))

// Cada dia guarda os nomes feitos: ["Ler", ...]. Trocar o nome começa uma sequência nova; voltar ao antigo a recupera.
const feitos = (origem, d) => (Array.isArray(origem[doDia(d)]) ? origem[doDia(d)] : [])
const deFolga = (quando, d) => {
  const fds = d.getDay() === 0 || d.getDay() === 6
  return quando === 'uteis' ? fds : quando === 'fds' ? !fds : false
}

function sequencia(nome, quando) {
  let n = feitos(dados.value, agora.value).includes(nome) ? 1 : 0
  for (let i = 1; ; i++) {
    const d = diaAntes(i)
    if (deFolga(quando, d)) continue
    if (!feitos(dados.value, d).includes(nome)) return n
    n++
  }
}

// Quantos dias anteriores cabem ao lado do nome: 6 no tamanho padrão, menos numa grade de quadros pequenos.
const largo = computed(() => props.size.cols > 2)
const anteriores = computed(() => [6, 5, 4, 3, 2, 1].slice(-Math.max(1, Math.floor((props.size.width - 198) / 22))))
const habitos = computed(() => {
  const nomes = new Set()
  return [1, 2, 3, 4, 5, 6].map((n) => ({ nome: String(props.options[`habito${n}`] || '').trim(), quando: props.options[`dias${n}`] }))
    .filter(({ nome }) => nome && !nomes.has(nome) && nomes.add(nome))
    .map(({ nome, quando }) => {
      const seguidos = sequencia(nome, quando)
      const folga = deFolga(quando, agora.value)
      const jaFez = Object.values(dados.value).some((dia) => Array.isArray(dia) && dia.includes(nome))
      const dias = anteriores.value.map((i) => {
        const d = diaAntes(i)
        return feitos(dados.value, d).includes(nome) ? 'cheio' : deFolga(quando, d) ? 'folga' : ''
      })
      const texto = seguidos === 1 ? '1 dia' : seguidos ? `${seguidos} dias ${quando === 'uteis' ? 'úteis ' : ''}seguidos` : folga ? 'Folga hoje' : jaFez ? 'Recomece hoje' : 'Comece hoje'
      return { nome, folga, dias, texto, breve: seguidos ? (seguidos === 1 ? '1 dia' : `${seguidos} dias`) : '', feito: feitos(dados.value, agora.value).includes(nome) }
    })
})
const letras = computed(() => anteriores.value.map((n) => diaAntes(n).toLocaleDateString(props.format.locale, { weekday: 'narrow' })))
const deHoje = computed(() => habitos.value.filter((h) => !h.folga || h.feito))
const junto = computed(() => (props.size.height - 46) / Math.max(1, habitos.value.length) < 40)

function marcar(nome) {
  agora.value = new Date()
  mudar((d) => {
    const dia = feitos(d, agora.value)
    d[doDia(agora.value)] = dia.includes(nome) ? dia.filter((n) => n !== nome) : [...dia, nome]
  })
}
</script>

<template>
  <div class="card" :class="{ junto }">
    <header>
      <strong>Hábitos</strong>
      <span v-if="largo" class="semana" aria-hidden="true"><i v-for="(l, i) in letras" :key="i">{{ l }}</i><b>Hoje</b></span>
      <span v-else-if="deHoje.length">{{ deHoje.filter((h) => h.feito).length }} de {{ deHoje.length }}</span>
    </header>
    <div v-for="h in habitos" :key="h.nome" class="habito">
      <span class="texto"><span class="nome">{{ h.nome }}</span><small>{{ junto ? h.breve : h.texto }}</small></span>
      <span v-if="largo" class="semana" aria-hidden="true"><i v-for="(d, i) in h.dias" :key="i"><u :class="d" /></i></span>
      <span v-if="h.folga && !h.feito" class="hoje" title="Folga hoje"><u class="folga" /></span>
      <button v-else type="button" class="hoje" :class="{ feito: h.feito }" :aria-label="`${h.nome}, hoje`" :aria-pressed="h.feito" :disabled="!interativo" @click="marcar(h.nome)">
        <span class="bola"><svg viewBox="0 0 14 14" aria-hidden="true"><path d="M3 7.3 5.9 10 11 4.3" /></svg></span>
      </button>
    </div>
    <p v-if="!habitos.length" class="vazio">Escreva os hábitos em Opções.</p>
    <p v-if="semEspaco" class="erro">Sem espaço para guardar</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; font-size: 13px; line-height: 18px; }
header { flex: none; display: flex; align-items: center; justify-content: space-between; gap: 8px; margin-bottom: 4px; }
strong { font-weight: 600; }
.nome, small { display: block; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.nome { font-size: 14px; font-weight: 500; }
small { font-size: 12px; line-height: 16px; opacity: 0.9; }
.junto .texto { display: flex; align-items: baseline; gap: 8px; }
.junto small { flex: none; }
.texto { flex: 1; min-width: 0; }
.bola { flex: none; box-sizing: border-box; display: grid; place-items: center; width: 24px; height: 24px; border-radius: 50%; border: 2px solid rgba(255, 255, 255, 0.75); }
.feito .bola { border: 0; background: #30d158; }
.bola svg { display: none; width: 14px; height: 14px; fill: none; stroke: #06270f; stroke-width: 2.2; stroke-linecap: round; stroke-linejoin: round; }
.feito .bola svg { display: block; }
.vazio { margin: auto; text-align: center; opacity: 0.9; }
.erro { margin: 0; color: #ff8a70; font-size: 12px; }
button { font: inherit; color: inherit; border: 0; background: none; padding: 0; text-align: left; cursor: pointer; }
button:disabled { cursor: inherit; }
button:focus-visible { outline: 2px solid #60cdff; outline-offset: 2px; border-radius: 8px; }
button:not(:disabled):hover .bola { filter: brightness(1.2); }
.card { padding-right: 8px; }
.habito { flex: 1 1 0; min-height: 0; max-height: 60px; display: flex; align-items: center; }
.junto .texto { padding-right: 8px; }
header > span:not(.semana) { padding-right: 8px; opacity: 0.9; }
.semana { flex: none; display: flex; align-items: center; font-size: 12px; }
.semana i { width: 22px; display: grid; place-items: center; font-style: normal; opacity: 0.9; }
.semana b, .hoje { flex: none; width: 44px; text-align: center; font-weight: 600; }
.hoje .bola { width: auto; height: min(24px, 90%); aspect-ratio: 1; }
.hoje { height: min(44px, 100%); display: grid; place-items: center; }
u { box-sizing: border-box; width: 13px; height: 13px; border-radius: 50%; border: 1.5px solid rgba(255, 255, 255, 0.6); }
u.cheio { border: 0; background: #30d158; }
u.folga { width: 8px; height: 2px; border: 0; border-radius: 1px; background: rgba(255, 255, 255, 0.55); }
</style>
