<widget>
{
  "name": "Semana de treino",
  "description": "Treinos, tempo, volume e recordes da semana, comparados com as últimas 8, do openGym",
  "icon": "chart.bar.fill",
  "size": { "default": [2, 2], "min": [2, 1], "max": [3, 2] },
  "options": {
    "conta": { "type": "text", "label": "Conta", "account": "opengym", "group": "Conexão", "help": "Uma conta de Ajustes › Contas. O token precisa de See em Workouts e em Plans." }
  },
  "network": true,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<template>
  <div v-if="aviso" class="card" :class="{ larga: baixo && !mini, mini }">
    <header v-if="!baixo"><strong>Semana de treino</strong></header>
    <svg class="sinal" viewBox="0 0 20 20" aria-hidden="true"><path :d="aviso.icone" /></svg>
    <div class="miolo">
      <div class="titulo">{{ aviso.titulo }}</div>
      <p v-if="!mini">{{ aviso.texto }}</p>
    </div>
  </div>
  <div v-else-if="baixo" class="card">
    <header><strong>Semana de treino</strong><span v-if="semRede">sem conexão</span></header>
    <div class="base">
      <div><div class="grande">{{ placar }}</div><div class="nota">{{ volume(esta.vol) }}</div></div>
      <div class="colunas" role="img" :aria-label="rotulo"><i v-for="s in semanas" :key="s.de" :class="{ atual: s.atual }" :style="{ height: `${s.altura}%` }" /></div>
    </div>
  </div>
  <div v-else class="card">
    <header><strong>Semana de treino</strong><span>{{ semRede ? 'sem conexão' : largo ? `última: ${volume(semanas[6].vol)}` : duracao(esta.min) }}</span></header>
    <div v-if="largo" class="quatro">
      <div v-for="n in numeros" :key="n[1]"><div class="grande">{{ n[0] }}</div><div class="nota">{{ n[1] }}</div></div>
    </div>
    <template v-else>
      <div class="placar"><span>{{ placar }}</span> treinos</div>
      <div class="corta">{{ volume(esta.vol) }} levantados até agora</div>
    </template>
    <div class="pe">
      <div class="colunas" role="img" :aria-label="rotulo"><i v-for="s in semanas" :key="s.de" :class="{ atual: s.atual }" :style="{ height: `${s.altura}%` }" /></div>
      <div class="eixo"><span>há 7 semanas</span><span>esta semana</span></div>
    </div>
  </div>
</template>

<script setup>
import { computed, onMounted, onUnmounted, ref, shallowRef, watch } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])
const largo = computed(() => props.size.cols > 2)
const baixo = computed(() => props.size.rows < 2)
const mini = computed(() => baixo.value && props.size.cols < 2)
const servico = computed(() => 'openGym')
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

// ---- openGym: o documento inteiro só é baixado de novo quando a revisão muda ----
let guardado = null
async function buscar(id) {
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
// Sem Plans no token, o placar mostra só os treinos feitos.
const falta = computed(() => semPermissao(['workouts'], 'Workouts'))
const unidade = computed(() => dados.value.unit || 'kg')
const volume = (v) => (unidade.value === 'kg' && v >= 10000 ? `${numero(v / 1000, 1)} t` : `${numero(v)} ${unidade.value}`)
const minutos = (t) => (t.end > t.start ? Math.round((t.end - t.start) / 60000) : 0)
const duracao = (m) => (m < 60 ? `${m} min` : `${Math.floor(m / 60)} h ${doisDigitos(m % 60)}`)

// ---- Plano do openGym: qual rotina cai em cada dia (a API manda as peças, não a resposta) ----
const lista = (v) => (Array.isArray(v) ? v : v ? [v] : [])
const treinos = computed(() => lista(dados.value.workouts))
const rotinas = computed(() => new Map(lista(dados.value.routines).map((r) => [r.id, r])))
const nomeDe = (ids) => ids.map((id) => rotinas.value.get(id).name || 'Treino').join(' + ')
const idsDoTreino = (t) => [...lista(t.routineIds), t.routineId]
const conhecidas = (ids) => [...new Set(ids)].filter((id) => rotinas.value.has(id))

// A fila (rotação ou semana de um planejador): a primeira sessão ainda não feita é a de hoje.
const fila = computed(() => {
  const q = dados.value.queue
  const ids = conhecidas(lista(q && q.ids))
  if (!ids.length) return null
  const desde = Number(q.since) || 0
  const comeco = q.startsOn || isoDe(new Date(desde))
  const feita = (id) => treinos.value.some((t) => (desde > 0 && t.start >= desde && idsDoTreino(t).includes(id))
    || (q.strict !== true && t.d >= comeco && t.d <= hoje.value && String(t.name || '').split(' + ').includes(rotinas.value.get(id).name)))
  return { ids, faltam: ids.filter((id) => !feita(id)), dia: comeco > hoje.value ? comeco : hoje.value }
})
// A escolha feita para uma data: null = nenhuma, [] = descanso.
function escolha(iso) {
  const um = (dados.value.dayPlan || {})[iso]
  if (!um) return null
  if (um === 'rest') return []
  const varios = lista((dados.value.dayPlanIds || {})[iso])
  return conhecidas(varios[0] === um ? varios : [um])
}
const daSemana = (iso) => conhecidas(lista((dados.value.week || {})[dataDe(iso).getDay()]))
function plano(iso) {
  const f = fila.value
  const e = escolha(iso)
  if (e && !(f && e.length && e.every((id) => f.ids.includes(id)))) return e
  if (e) { // sessão da fila marcada para este dia
    const aberta = e.filter((id) => f.faltam.includes(id))
    if (aberta.length) return conhecidas([...aberta, ...daSemana(iso)])
  }
  if (!f || iso !== f.dia) return daSemana(iso)
  const marcadas = Object.keys(dados.value.dayPlan || {}).filter((d) => d >= hoje.value && d !== iso).flatMap((d) => escolha(d))
  return conhecidas([...f.faltam.filter((id) => !marcadas.includes(id)).slice(0, 1), ...daSemana(iso)])
}
const inicioDaSemana = computed(() => {
  const primeiro = ((props.format.firstWeekday || 1) - 1) % 7
  return somaDias(hoje.value, -((dataDe(hoje.value).getDay() - primeiro + 7) % 7))
})
const dias = computed(() => Array.from({ length: 7 }, (_, i) => {
  const iso = somaDias(inicioDaSemana.value, i)
  const planejado = plano(iso).length > 0
  const feito = treinos.value.some((t) => t.d === iso)
  return { iso, planejado, feito, hoje: iso === hoje.value,
    estado: feito ? 'feito' : planejado && iso === hoje.value ? 'agora' : planejado && iso > hoje.value ? 'plano' : 'folga',
    nome: dataDe(iso).toLocaleDateString('pt-BR', { weekday: 'short' }).replace('.', '') }
}))
const feitos = computed(() => dias.value.filter((d) => d.feito).length)
const placar = computed(() => {
  const meta = fila.value ? fila.value.ids.length + dias.value.filter((d) => daSemana(d.iso).length).length : dias.value.filter((d) => d.planejado).length
  return meta ? `${feitos.value} de ${Math.max(meta, feitos.value)}` : String(feitos.value)
})

const semanas = computed(() => {
  const s = Array.from({ length: 8 }, (_, i) => {
    const de = somaDias(inicioDaSemana.value, (i - 7) * 7)
    const ate = somaDias(de, 7)
    const ts = treinos.value.filter((t) => t.d >= de && t.d < ate)
    return { de, atual: i === 7, vol: ts.reduce((n, t) => n + (Number(t.vol) || 0), 0), min: ts.reduce((n, t) => n + minutos(t), 0), prs: ts.reduce((n, t) => n + lista(t.prs).length, 0) }
  })
  const teto = Math.max(1, ...s.map((x) => x.vol))
  return s.map((x) => ({ ...x, altura: Math.max(2, x.vol / teto * 100) }))
})
const esta = computed(() => semanas.value[7])
const numeros = computed(() => [[placar.value, 'treinos'], [duracao(esta.value.min), 'treinando'], [volume(esta.value.vol), 'levantados'], [String(esta.value.prs), esta.value.prs === 1 ? 'recorde' : 'recordes']])
const rotulo = computed(() => `Volume das últimas 8 semanas: ${semanas.value.map((s) => volume(s.vol)).join(', ')}`)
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
.grande { font-size: min(26px, 10cqw); line-height: 32px; white-space: nowrap; font-variant-numeric: tabular-nums; }
.nota { font-size: 12px; line-height: 16px; white-space: nowrap; }
.base { flex: 1; min-height: 0; display: flex; align-items: flex-end; gap: 16px; }
.base .colunas { flex: 1; height: min(48px, 40cqh); }
.quatro { display: flex; justify-content: space-between; gap: 10px; margin-top: min(10px, 4cqh); }
.quatro .grande { font-size: min(26px, 6.6cqw); }
.placar { margin-top: min(10px, 4cqh); white-space: nowrap; }
.placar span { font-size: min(38px, 15cqh); line-height: 1.16; font-weight: 300; font-variant-numeric: tabular-nums; margin-right: 4px; }
.colunas { display: flex; align-items: flex-end; gap: 5px; height: min(82px, 33cqh); }
.quatro + .pe .colunas { height: min(100px, 38cqh); }
.colunas i { flex: 1; min-width: 0; border-radius: 4px; background: rgba(124, 196, 255, 0.45); }
.colunas .atual { background: #7cc4ff; }
.eixo { display: flex; justify-content: space-between; margin-top: 6px; font-size: 11px; line-height: 14px; opacity: 0.92; }
</style>
