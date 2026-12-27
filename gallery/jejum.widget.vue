<widget>
{
  "name": "Jejum",
  "description": "Há quanto tempo você está em jejum, quanto falta, e a janela para comer, do openNutrition",
  "icon": "moon.stars",
  "size": { "default": [2, 2], "min": [1, 1], "max": [2, 2] },
  "options": {
    "conta": { "type": "text", "label": "Conta", "account": "opennutrition", "group": "Conexão", "help": "Uma conta de Ajustes › Contas." }
  },
  "network": true,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<template>
  <div v-if="aviso" class="card" :class="{ larga: baixo && !mini, mini }">
    <header v-if="!baixo"><strong>Jejum</strong></header>
    <svg class="sinal" viewBox="0 0 20 20" aria-hidden="true"><path :d="aviso.icone" /></svg>
    <div class="miolo">
      <div class="titulo">{{ aviso.titulo }}</div>
      <p v-if="!mini">{{ aviso.texto }}</p>
    </div>
  </div>
  <div v-else-if="mini" class="card mini">
    <div class="anel a1" role="img" :aria-label="j.rotulo">
        <svg viewBox="0 0 100 100" aria-hidden="true"><circle class="trilho" cx="50" cy="50" r="46" /><circle v-if="j.parte > 0" cx="50" cy="50" r="46" pathLength="100" :stroke="j.cor" :stroke-dasharray="`${Math.min(1, j.parte) * 100} 100`" /></svg>
        <div><strong>{{ j.curto }}</strong><small>{{ j.pequeno }}</small></div>
      </div>
  </div>
  <div v-else-if="baixo" class="card larga">
    <div class="anel a2" role="img" :aria-label="j.rotulo">
        <svg viewBox="0 0 100 100" aria-hidden="true"><circle class="trilho" cx="50" cy="50" r="46" /><circle v-if="j.parte > 0" cx="50" cy="50" r="46" pathLength="100" :stroke="j.cor" :stroke-dasharray="`${Math.min(1, j.parte) * 100} 100`" /></svg>
        <div><svg class="lua" viewBox="0 0 20 20" aria-hidden="true"><path d="M16.5 11.8A7 7 0 1 1 8.2 3.5a5.6 5.6 0 0 0 8.3 8.3z" /></svg></div>
      </div>
    <div class="miolo">
      <div class="corta">{{ semRede ? 'sem conexão' : j.nome }}</div>
      <div class="valor">{{ j.valor }}</div>
      <div class="corta">{{ j.fim }}</div>
    </div>
  </div>
  <div v-else class="card">
    <header><strong>Jejum</strong><span>{{ semRede ? 'sem conexão' : j.topo }}</span></header>
    <div class="centro">
      <div class="anel a3" role="img" :aria-label="j.rotulo">
        <svg viewBox="0 0 100 100" aria-hidden="true"><circle class="trilho" cx="50" cy="50" r="46" /><circle v-if="j.parte > 0" cx="50" cy="50" r="46" pathLength="100" :stroke="j.cor" :stroke-dasharray="`${Math.min(1, j.parte) * 100} 100`" /></svg>
        <div><span class="tempo">{{ j.valor }}</span><small>{{ j.legenda }}</small></div>
      </div>
    </div>
    <div class="linha"><span>{{ j.inicio }}</span><b>{{ j.fim }}</b></div>
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, ref, shallowRef, watch } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])
const largo = computed(() => props.size.cols > 2)
const baixo = computed(() => props.size.rows < 2)
const mini = computed(() => baixo.value && props.size.cols < 2)
const servico = computed(() => 'openNutrition')
const conta = computed(() => String(props.options.conta || '').trim())

// ---- Conexão (o mesmo bloco nos widgets de openGym e openNutrition): o app chama o servidor com o token da conta ----
const CINCO_MIN = 5 * 60 * 1000
const dados = shallowRef(null)
const erro = ref('')
const agora = ref(Date.now())
let rodada = 0
let timer
let relogio

function falha(tipo) {
  const e = new Error(tipo)
  e.tipo = tipo
  return e
}
async function pedir(id, caminho) {
  if (!window.deskweb || typeof window.deskweb.fetch !== 'function') throw falha('versao')
  let r
  try {
    r = await window.deskweb.fetch(id, caminho)
  } catch (e) {
    throw falha({ 'account-missing': 'conta', 'too-large': 'grande' }[e && e.code] || 'rede')
  }
  if (r.status === 401 || r.status === 403) throw falha('token')
  if (!r.ok) throw falha('rede')
  return r.json().catch(() => { throw falha('rede') })
}
// Trata os próprios erros: nunca rejeita, por isso é chamada com void.
async function atualizar() {
  clearTimeout(timer)
  const esta = ++rodada
  if (!conta.value) {
    dados.value = null
    erro.value = 'conta'
    return
  }
  try {
    const novos = await buscar(conta.value)
    if (esta !== rodada) return
    dados.value = novos
    erro.value = ''
  } catch (e) {
    if (esta !== rodada) return
    erro.value = e.tipo || 'rede'
    if (erro.value !== 'rede') dados.value = null // sem rede, os últimos números continuam à vista
  }
  timer = setTimeout(atualizar, CINCO_MIN)
}
onMounted(() => {
  void atualizar()
  relogio = setInterval(() => { agora.value = Date.now() }, 30 * 1000)
})
onUnmounted(() => {
  rodada++
  clearTimeout(timer)
  clearInterval(relogio)
})
watch(conta, () => {
  dados.value = null
  erro.value = ''
  void atualizar()
})

const ICONES = {
  chave: 'M10.5 13a3.5 3.5 0 1 1-7 0a3.5 3.5 0 0 1 7 0zM9.5 10.5l6.5-6.5M13 7l2.5 2.5',
  alerta: 'M10 3.5L17.5 16.5h-15zM10 8.5v3.5M10 14.3h.01',
  nuvem: 'M4 4l12 12M6 8.2a3.7 3.7 0 0 0 .3 7.3h7.2M9 5.3a4.6 4.6 0 0 1 5.9 4a3.2 3.2 0 0 1 2 4.7',
}
const servidor = computed(() => {
  const endereco = ((props.context && props.context.accounts) || {})[conta.value]
  try {
    return new URL(endereco).hostname
  } catch (e) {
    return 'da conta' // versão do app que não informa o endereço
  }
})
const AVISOS = {
  conta: () => ({ icone: ICONES.chave, titulo: 'Escolha uma conta', texto: `Cadastre o ${servico.value} em Ajustes › Contas e escolha a conta nas opções do widget.` }),
  token: () => ({ icone: ICONES.alerta, titulo: 'O token não vale mais', texto: `Crie outro no ${servico.value} e troque em Ajustes › Contas.` }),
  rede: () => ({ icone: ICONES.nuvem, titulo: 'Sem resposta', texto: `O servidor ${servidor.value} não respondeu. Tento de novo em 5 minutos.` }),
  grande: () => ({ icone: ICONES.alerta, titulo: 'Dados demais', texto: 'O histórico passou de 5 MB, o máximo que o DeskWeb baixa.' }),
  versao: () => ({ icone: ICONES.alerta, titulo: 'Atualize o DeskWeb', texto: 'Este widget precisa das contas de openGym e openNutrition.' }),
}
const aviso = computed(() => {
  if (dados.value) return falta.value
  return erro.value ? AVISOS[erro.value]() : { icone: 'M10 5v5l3 2M17 10a7 7 0 1 1-14 0a7 7 0 0 1 14 0z', titulo: 'Carregando…', texto: '' }
})
const semRede = computed(() => erro.value === 'rede')

const doisDigitos = (n) => String(n).padStart(2, '0')
const isoDe = (data) => `${data.getFullYear()}-${doisDigitos(data.getMonth() + 1)}-${doisDigitos(data.getDate())}`
// Ao meio-dia, para o horário de verão nunca mudar o dia.
const dataDe = (iso) => new Date(`${iso}T12:00:00`)
function somaDias(iso, n) {
  const d = dataDe(iso)
  d.setDate(d.getDate() + n)
  return isoDe(d)
}
const hoje = computed(() => isoDe(new Date(agora.value)))
const numero = (n, casas = 0) => n.toLocaleString(props.format.locale, { maximumFractionDigits: casas, minimumFractionDigits: casas })

const resumo = (id, de, ate) => pedir(id, `/api/v1/integration/summary?from=${de}&to=${ate}`)
const buscar = async (id) => ({ jejum: (await resumo(id, hoje.value, hoje.value)).fasting || null })
const falta = computed(() => (dados.value.jejum ? null
  : { icone: ICONES.alerta, titulo: 'Jejum desligado', texto: 'Ligue o timer de jejum no openNutrition.' }))

const HORA = 60 * 60 * 1000
const partes = (ms) => { const m = Math.max(0, Math.floor(ms / 60000)); return [Math.floor(m / 60), m % 60] }
const tempo = (ms) => { const [h, m] = partes(ms); return h ? `${h} h ${doisDigitos(m)}` : `${m} min` }
const curto = (ms) => { const [h, m] = partes(ms); return `${h}:${doisDigitos(m)}` }
const hora = (ms) => props.format.time(new Date(ms))
const ms = (texto) => Date.parse(texto || '') || 0

// Em jejum, a janela para comer, ou nenhum dos dois (a janela já fechou, ou nunca houve um jejum).
const j = computed(() => {
  const f = dados.value.jejum
  const meta = Number(f.goalHours) || 0
  const inicio = ms(f.startedAt)
  const ultimo = f.last ? `último: ${tempo(ms(f.last.end) - ms(f.last.start))}` : ''
  if (inicio) {
    const passou = Math.max(0, agora.value - inicio)
    const fim = inicio + meta * HORA
    const resta = Math.ceil((fim - agora.value) / 60000) * 60000
    const bateu = resta <= 0
    return { nome: bateu ? 'Meta batida' : 'Jejum', topo: `meta ${meta} h`, cor: '#cbb2ff', parte: meta ? passou / (meta * HORA) : 0,
      valor: tempo(passou), curto: curto(passou), pequeno: `de ${meta} h`, legenda: bateu ? 'meta batida' : `faltam ${tempo(resta)}`,
      inicio: `desde ${hora(inicio)}`, fim: `${bateu ? 'desde' : 'até'} ${hora(fim)}`, rotulo: `Jejum: ${tempo(passou)} de ${meta} h` }
  }
  const janela = f.window || {}
  const resta = Math.ceil((ms(janela.closesAt) - agora.value) / 60000) * 60000
  if (resta > 0) {
    return { nome: 'Janela aberta', topo: 'janela aberta', cor: '#ffb566', parte: resta / (ms(janela.closesAt) - ms(janela.opensAt)),
      valor: tempo(resta), curto: curto(resta), pequeno: 'p/ comer', legenda: 'para comer', inicio: ultimo, fim: `fecha às ${hora(ms(janela.closesAt))}`,
      rotulo: `Janela para comer: faltam ${tempo(resta)}` }
  }
  return { nome: 'Sem jejum', topo: `meta ${meta} h`, cor: '#cbb2ff', parte: 0, valor: `${meta} h`, curto: `${meta} h`, pequeno: 'meta', legenda: 'sem jejum agora',
    inicio: ultimo, fim: janela.closesAt ? 'janela fechada' : '', rotulo: `Sem jejum agora, meta de ${meta} h` }
})
</script>

<style>
.card { position: relative; display: flex; flex-direction: column; font-size: 13px; line-height: 18px; }
.larga { flex-direction: row; align-items: center; gap: 14px; }
.card.mini { align-items: center; justify-content: center; padding: 10px; }
header { display: flex; flex: none; justify-content: space-between; gap: 8px; white-space: nowrap; }
header span { min-width: 0; overflow: hidden; text-overflow: ellipsis; }
header span, p { opacity: 0.92; }
strong, b { font-weight: 600; }
p { margin: 0; }
svg { display: block; flex: none; fill: none; stroke: currentColor; stroke-width: 1.6; stroke-linecap: round; stroke-linejoin: round; }
.miolo { min-width: 0; }
.miolo p { margin-top: 2px; }
.titulo { font-size: min(17px, 7cqw); line-height: 22px; font-weight: 600; }
.sinal { width: min(40px, 17cqh); height: min(40px, 17cqh); margin: min(16px, 6cqh) 0 min(12px, 4cqh); stroke-width: 1.3; }
.larga .sinal { width: 34px; height: 34px; margin: 0; }
.mini .sinal { width: 32px; height: 32px; margin: 0 0 6px; }
.mini .titulo { font-size: 12px; line-height: 15px; text-align: center; }
.corta { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.pe { margin-top: auto; }
.anel { position: relative; flex: none; display: grid; place-items: center; text-align: center; font-variant-numeric: tabular-nums; }
.anel svg { position: absolute; inset: 0; width: 100%; height: 100%; transform: rotate(-90deg); stroke-width: 8; }
.anel .trilho { stroke: rgba(255, 255, 255, 0.16); }
.anel small { display: block; font-size: 11px; line-height: 14px; }

.a1 { width: min(92px, 78cqh); height: min(92px, 78cqh); }
.a1 strong { font-size: 19px; line-height: 22px; }
.a2 { width: min(84px, 72cqh); height: min(84px, 72cqh); }
.a2 .lua { position: static; width: 28px; height: 28px; margin: auto; transform: none; stroke-width: 1.6; }
.a3 { width: min(144px, 58cqh); height: min(144px, 58cqh); }
.a3 small { font-size: 12px; line-height: 16px; }
.valor { font-size: min(24px, 10cqw); line-height: 30px; font-weight: 500; white-space: nowrap; }
.tempo { display: block; font-size: min(26px, 11cqh); line-height: 32px; white-space: nowrap; }
.centro { flex: 1; min-height: 0; display: grid; place-items: center; }
.linha { display: flex; justify-content: space-between; gap: 8px; white-space: nowrap; }
</style>
