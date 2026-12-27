<widget>
{
  "name": "Remédios",
  "description": "As doses do dia: um clique marca, e a que passou da hora fica em destaque",
  "icon": "pills",
  "size": { "default": [2, 2], "min": [2, 2], "max": [4, 4] },
  "options": {
    "dose1": {"type": "text", "label": "Dose 1", "default": "Vitamina D", "placeholder": "Nome", "group": "Dose 1"},
    "hora1": {"type": "text", "label": "Horário", "default": "08:00", "format": "time", "placeholder": "08:00", "group": "Dose 1"},
    "dose2": {"type": "text", "label": "Dose 2", "default": "Ômega 3", "placeholder": "Nome", "group": "Dose 2"},
    "hora2": {"type": "text", "label": "Horário", "default": "12:30", "format": "time", "placeholder": "12:30", "group": "Dose 2"},
    "dose3": {"type": "text", "label": "Dose 3", "default": "Magnésio", "placeholder": "Nome", "group": "Dose 3"},
    "hora3": {"type": "text", "label": "Horário", "default": "22:00", "format": "time", "placeholder": "22:00", "group": "Dose 3"},
    "dose4": {"type": "text", "label": "Dose 4", "default": "", "placeholder": "Nome", "group": "Dose 4"},
    "hora4": {"type": "text", "label": "Horário", "default": "20:00", "format": "time", "placeholder": "20:00", "group": "Dose 4"}
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

// Os registros ficam no armazenamento da página do DeskWeb, só neste computador e fora do backup do app. A chave não muda
// entre versões do widget. Antes de gravar lê de novo: o mesmo widget pode estar em outra tela ou em outro perfil.
const chave = () => 'deskweb.registros.remedios'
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
const hora = (ms) => props.format.time(new Date(ms))

// Cada dia guarda { "nome#vez": momento em ms }. O horário fica fora da chave: mudar a hora da dose não desmarca a de hoje.
const marcas = (origem) => {
  const dia = origem[doDia(agora.value)]
  return dia && typeof dia === 'object' && !Array.isArray(dia) ? dia : {}
}
const doses = computed(() => {
  const vezes = {}
  const minuto = agora.value.getHours() * 60 + agora.value.getMinutes()
  return [1, 2, 3, 4].map((n) => ({ nome: String(props.options[`dose${n}`] || '').trim(), hora: String(props.options[`hora${n}`] || '') }))
    .filter((d) => d.nome)
    .map(({ nome, hora: marcada }) => {
      vezes[nome] = (vezes[nome] || 0) + 1
      const id = `${nome}#${vezes[nome]}`
      const m = /^(\d{1,2}):(\d{2})$/.exec(marcada)
      const as = m ? hora(new Date(2026, 0, 1, Number(m[1]), Number(m[2])).getTime()) : ''
      const tomada = marcas(dados.value)[id]
      const feito = Number.isFinite(tomada)
      const atrasada = !feito && !!m && minuto > Number(m[1]) * 60 + Number(m[2])
      return { id, nome, feito, atrasada, quando: feito ? `tomado às ${hora(tomada)}` : !as ? 'hoje' : atrasada ? `atrasado, ${as}` : `às ${as}` }
    })
})
const feitas = computed(() => doses.value.filter((d) => d.feito).length)
const junto = computed(() => (props.size.height - 50) / Math.max(1, doses.value.length) < 40)

function marcar(id) {
  agora.value = new Date()
  mudar((d) => {
    const dia = { ...marcas(d) }
    if (id in dia) delete dia[id]
    else dia[id] = agora.value.getTime()
    d[doDia(agora.value)] = dia
  })
}
</script>

<template>
  <div class="card" :class="{ junto }">
    <header><strong>Remédios</strong><span v-if="doses.length">{{ feitas }} de {{ doses.length }}</span></header>
    <button v-for="d in doses" :key="d.id" type="button" class="dose" :class="{ feito: d.feito, atrasada: d.atrasada }" :aria-pressed="d.feito" :disabled="!interativo" @click="marcar(d.id)">
      <span class="bola"><svg viewBox="0 0 14 14" aria-hidden="true"><path d="M3 7.3 5.9 10 11 4.3" /></svg></span>
      <span class="texto"><span class="nome">{{ d.nome }}</span><small>{{ d.quando }}</small></span>
    </button>
    <p v-if="!doses.length" class="vazio">Escreva as doses em Opções.</p>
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
.dose { flex: 1 1 0; min-height: 0; max-height: 60px; display: flex; align-items: center; gap: 12px; }
.atrasada small { color: #ffb566; opacity: 1; }
.atrasada .bola { border-color: #ffb566; }
</style>
