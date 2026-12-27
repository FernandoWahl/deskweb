<widget>
{
  "name": "Peso",
  "description": "Seu peso, a tendência de 30 dias e quanto falta para a meta, do openGym ou do openNutrition",
  "icon": "scalemass",
  "size": { "default": [2, 2], "min": [1, 1], "max": [3, 2] },
  "options": {
    "conta": { "type": "text", "label": "Conta do openGym", "account": "opengym", "group": "Conexão", "help": "Uma conta de Ajustes › Contas. O token precisa de See em Body weight. Mostra também a meta." },
    "contaNutricao": { "type": "text", "label": "Conta do openNutrition", "account": "opennutrition", "group": "Conexão", "help": "Usada quando não há uma do openGym. O openNutrition não manda a meta." }
  },
  "network": true,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<template>
  <div v-if="aviso" class="card" :class="{ larga: baixo && !mini, mini }">
    <header v-if="!baixo"><strong>Peso</strong></header>
    <svg class="sinal" viewBox="0 0 20 20" aria-hidden="true"><path :d="aviso.icone" /></svg>
    <div class="miolo">
      <div class="titulo">{{ aviso.titulo }}</div>
      <p v-if="!mini">{{ aviso.texto }}</p>
    </div>
  </div>
  <div v-else-if="mini" class="card um">
    <strong>Peso</strong>
    <div class="pe"><div class="grande">{{ numero(atual.kg, 1) }}</div><div class="nota">{{ mudou === null ? quando : `${sinal(mudou)} no mês` }}</div></div>
  </div>
  <div v-else-if="baixo" class="card">
    <header><strong>Peso</strong><span>{{ topo }}</span></header>
    <div class="base">
      <div><div class="valor">{{ peso(atual.kg) }}</div><div class="nota">{{ mudou === null ? quando : `${sinal(mudou)} no mês` }}</div></div>
      <svg v-if="grafico" class="linha" :viewBox="`0 0 ${grafico.w} ${grafico.h}`" role="img" :aria-label="rotulo"><circle v-for="p in grafico.pontos.slice(0, -1)" :key="p.x" :cx="p.x" :cy="p.y" r="2" /><polyline :points="grafico.media" /><circle class="fim" :cx="grafico.fim.x" :cy="grafico.fim.y" r="4" /></svg>
    </div>
  </div>
  <div v-else class="card">
    <header><strong>Peso</strong><span>{{ largo && !semRede ? '30 dias' : topo }}</span></header>
    <div class="cima">
      <div><div class="enorme">{{ peso(atual.kg) }}</div><div>{{ largo || mudou === null ? quando : `${sinal(mudou)} ${unidade} em 30 dias` }}</div></div>
      <div v-if="largo" class="direita"><div v-if="mudou !== null" class="delta">{{ sinal(mudou) }} {{ unidade }}</div><div>{{ caminho }}</div></div>
    </div>
    <div class="pe"><svg v-if="grafico" class="linha" :viewBox="`0 0 ${grafico.w} ${grafico.h}`" role="img" :aria-label="rotulo"><circle v-for="p in grafico.pontos.slice(0, -1)" :key="p.x" :cx="p.x" :cy="p.y" r="2" /><polyline :points="grafico.media" /><circle class="fim" :cx="grafico.fim.x" :cy="grafico.fim.y" r="4" /></svg></div>
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, ref, shallowRef, watch } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])
const largo = computed(() => props.size.cols > 2)
const baixo = computed(() => props.size.rows < 2)
const mini = computed(() => baixo.value && props.size.cols < 2)
// Com as duas contas, vale a do openGym, que também manda a meta.
const doGym = computed(() => Boolean(String(props.options.conta || '').trim()))
const servico = computed(() => (doGym.value || !props.options.contaNutricao ? 'openGym' : 'openNutrition'))
const conta = computed(() => String(props.options.conta || props.options.contaNutricao || '').trim())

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
  conta: () => ({ icone: ICONES.chave, titulo: 'Escolha uma conta', texto: `Cadastre o openGym ou o openNutrition em Ajustes › Contas e escolha a conta nas opções do widget.` }),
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

// ---- openGym: o documento inteiro só é baixado de novo quando a revisão muda ----
let guardado = null
async function doOpenGym(id) {
  if (guardado && guardado.id === id) {
    const r = await pedir(id, '/api/token/data/rev')
    if (r.rev === guardado.rev && r.wid === guardado.wid) return guardado.estado
  }
  const d = await pedir(id, '/api/token/data')
  guardado = { id, rev: d.rev, wid: d.wid, estado: d.state || { vazio: true } }
  return guardado.estado
}
// Uma categoria desligada no token não vem no documento.
const semPermissao = (chaves, nomes) => (!dados.value.vazio && chaves.some((c) => dados.value[c] === undefined)
  ? { icone: ICONES.alerta, titulo: 'Falta permissão', texto: `Marque See em ${nomes} no token do openGym.` } : null)
async function buscar(id) {
  if (doGym.value) return doOpenGym(id)
  const r = await pedir(id, `/api/v1/integration/summary?from=${somaDias(hoje.value, -90)}&to=${hoje.value}`)
  return { unit: 'kg', bodyweight: (r.bodyWeights || []).map((p) => ({ d: p.date, w: p.weightKg })) }
}
const unidade = computed(() => dados.value.unit || 'kg')
const pesagens = computed(() => (dados.value.bodyweight || []).filter((p) => p.d && Number(p.w) > 0)
  .map((p) => ({ d: p.d, kg: Number(p.w) })).sort((a, b) => a.d.localeCompare(b.d)))
const falta = computed(() => semPermissao(['bodyweight'], 'Body weight') || (pesagens.value.length ? null
  : { icone: ICONES.alerta, titulo: 'Sem pesagens', texto: `Registre o peso no ${servico.value} para ver a tendência.` }))

const atual = computed(() => pesagens.value[pesagens.value.length - 1])
const mes = computed(() => pesagens.value.filter((p) => p.d >= somaDias(hoje.value, -30)))
const mudou = computed(() => (mes.value.length > 1 ? atual.value.kg - mes.value[0].kg : null))
const peso = (v) => `${numero(v, 1)} ${unidade.value}`
const sinal = (v) => `${Math.abs(v) < 0.05 ? '' : v < 0 ? '−' : '+'}${numero(Math.abs(v), 1)}`
const meta = computed(() => Number(dados.value.targetW) || 0)
const semDecimal = (v) => numero(v, Number.isInteger(v) ? 0 : 1)
const topo = computed(() => (semRede.value ? 'sem conexão' : meta.value ? `meta ${semDecimal(meta.value)} ${unidade.value}` : '30 dias'))
const caminho = computed(() => {
  if (!meta.value) return ''
  const resta = Math.abs(meta.value - atual.value.kg)
  return resta < 0.05 ? 'na meta' : `faltam ${peso(resta)} para ${semDecimal(meta.value)}`
})
const quando = computed(() => {
  if (atual.value.d === hoje.value) return 'hoje'
  if (atual.value.d === somaDias(hoje.value, -1)) return 'ontem'
  return dataDe(atual.value.d).toLocaleDateString('pt-BR', { day: 'numeric', month: 'short' }).replace('.', '')
})
// Pontos: as pesagens. Linha: a média de até cinco vizinhas, que mostra a tendência sem o sobe e desce do dia.
const grafico = computed(() => {
  const ps = mes.value
  if (ps.length < 2) return null
  const w = baixo.value ? 118 : largo.value ? 350 : 218
  const h = baixo.value ? 52 : largo.value ? 112 : 104
  const dia = (iso) => dataDe(iso).getTime()
  const [de, ate] = [dia(ps[0].d), dia(ps[ps.length - 1].d)]
  const kgs = ps.map((p) => p.kg)
  const [min, max] = [Math.min(...kgs), Math.max(...kgs)]
  const x = (iso) => 5 + (dia(iso) - de) / (ate - de) * (w - 10)
  const y = (kg) => (max === min ? h / 2 : 5 + (max - kg) / (max - min) * (h - 10))
  const media = ps.map((p, i) => {
    const perto = kgs.slice(Math.max(0, i - 2), i + 3)
    return `${x(p.d).toFixed(1)},${y(perto.reduce((a, b) => a + b, 0) / perto.length).toFixed(1)}`
  }).join(' ')
  const pontos = ps.map((p) => ({ x: x(p.d), y: y(p.kg) }))
  return { w, h, media, pontos, fim: pontos[pontos.length - 1] }
})
const rotulo = computed(() => `Peso em 30 dias, de ${peso(mes.value[0].kg)} para ${peso(atual.value.kg)}`)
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
.um { padding: 12px 13px; }
.grande { font-size: min(30px, 25cqw); line-height: 34px; }
.nota { font-size: 12px; line-height: 16px; white-space: nowrap; }
.valor { font-size: 24px; line-height: 30px; white-space: nowrap; }
.enorme { font-size: min(38px, 15cqh); line-height: 1.2; font-weight: 300; white-space: nowrap; }
.grande, .valor, .enorme, .delta { font-variant-numeric: tabular-nums; }
.base { flex: 1; min-height: 0; display: flex; align-items: flex-end; justify-content: space-between; gap: 14px; }
.base .linha { flex: 1; min-width: 0; width: auto; height: min(52px, 43cqh); }
.cima { display: flex; justify-content: space-between; align-items: flex-end; gap: 10px; margin-top: min(8px, 3cqh); }
.direita { text-align: right; white-space: nowrap; }
.delta { font-size: 18px; line-height: 24px; font-weight: 500; }
.linha { width: 100%; height: auto; max-height: 45cqh; stroke: none; }
.linha circle { fill: rgba(255, 255, 255, 0.6); }
.linha .fim { fill: #fff; }
.linha polyline { stroke: #7cc4ff; stroke-width: 2.5; }
</style>
