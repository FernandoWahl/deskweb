<widget>
{
  "name": "Nutrição",
  "description": "Calorias, proteína e fibra de hoje contra a meta, com os últimos 7 dias, do openNutrition",
  "icon": "fork.knife",
  "size": { "default": [2, 2], "min": [1, 1], "max": [3, 2] },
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
    <header v-if="!baixo"><strong>Nutrição</strong></header>
    <svg class="sinal" viewBox="0 0 20 20" aria-hidden="true"><path :d="aviso.icone" /></svg>
    <div class="miolo">
      <div class="titulo">{{ aviso.titulo }}</div>
      <p v-if="!mini">{{ aviso.texto }}</p>
    </div>
  </div>
  <div v-else-if="mini" class="card mini">
    <div class="anel a1" role="img" :aria-label="rotulo">
        <svg viewBox="0 0 100 100" aria-hidden="true"><circle class="trilho" cx="50" cy="50" r="46" /><circle v-if="parte > 0" cx="50" cy="50" r="46" pathLength="100" :stroke="'#ffb566'" :stroke-dasharray="`${Math.min(1, parte) * 100} 100`" /></svg>
        <div><strong>{{ numero(dia.energy) }}</strong><small>kcal</small></div>
      </div>
  </div>
  <div v-else-if="baixo" class="card larga">
    <div class="anel a2" role="img" :aria-label="rotulo">
        <svg viewBox="0 0 100 100" aria-hidden="true"><circle class="trilho" cx="50" cy="50" r="46" /><circle v-if="parte > 0" cx="50" cy="50" r="46" pathLength="100" :stroke="'#ffb566'" :stroke-dasharray="`${Math.min(1, parte) * 100} 100`" /></svg>
        <div><strong>{{ dia.metas.energy ? `${Math.round(parte * 100)}%` : 'hoje' }}</strong></div>
      </div>
    <div class="miolo">
      <div>{{ saldo.antes }}</div>
      <div class="valor">{{ saldo.valor }}</div>
      <div class="corta">Proteína {{ numero(dia.protein) }}{{ dia.metas.protein ? `/${numero(dia.metas.protein)}` : '' }} g</div>
    </div>
  </div>
  <div v-else class="card">
    <header><strong>Nutrição</strong><span>{{ estado }}</span></header>
    <div class="cima">
      <div class="anel a3" role="img" :aria-label="rotulo">
        <svg viewBox="0 0 100 100" aria-hidden="true"><circle class="trilho" cx="50" cy="50" r="46" /><circle v-if="parte > 0" cx="50" cy="50" r="46" pathLength="100" :stroke="'#ffb566'" :stroke-dasharray="`${Math.min(1, parte) * 100} 100`" /></svg>
        <div><span class="kcal">{{ numero(dia.energy) }}</span><small>{{ legenda }}</small></div>
      </div>
      <div v-if="largo" class="lado cheio">
        <div class="barra">
          <div><span>Proteína</span><span><b>{{ numero(dia.protein) }}</b>{{ dia.metas.protein ? ` de ${numero(dia.metas.protein)}` : '' }} g</span></div>
          <i><i class="protein" :style="{ width: `${dia.metas.protein ? Math.min(100, dia.protein / dia.metas.protein * 100) : 0}%` }" /></i>
        </div>
        <div class="barra">
          <div><span>Fibra</span><span><b>{{ numero(dia.fibre) }}</b>{{ dia.metas.fibre ? ` de ${numero(dia.metas.fibre)}` : '' }} g</span></div>
          <i><i class="fibre" :style="{ width: `${dia.metas.fibre ? Math.min(100, dia.fibre / dia.metas.fibre * 100) : 0}%` }" /></i>
        </div>
        <div class="macros"><span>Carbo <b>{{ numero(dia.carbohydrate) }} g</b></span><span>Gordura <b>{{ numero(dia.fat) }} g</b></span></div>
      </div>
      <div v-else class="lado">
        <div class="macro"><span>Carbo</span><b>{{ numero(dia.carbohydrate) }} g</b></div>
        <div class="macro"><span>Gordura</span><b>{{ numero(dia.fat) }} g</b></div>
      </div>
    </div>
    <div v-if="largo" class="semana pe" role="img" :aria-label="rotuloSemana">
      <div v-for="d in semana" :key="d.data" :class="{ hoje: d.hoje }"><span class="coluna"><i :style="{ height: `${d.altura}%` }" /></span><small>{{ d.nome }}</small></div>
      <span v-if="dia.metas.energy" class="meta"><i :style="{ bottom: `${dia.metas.energy / teto * 100}%` }" /></span>
    </div>
    <div v-else class="barras pe">
        <div class="barra">
          <div><span>Proteína</span><span><b>{{ numero(dia.protein) }}</b>{{ dia.metas.protein ? ` de ${numero(dia.metas.protein)}` : '' }} g</span></div>
          <i><i class="protein" :style="{ width: `${dia.metas.protein ? Math.min(100, dia.protein / dia.metas.protein * 100) : 0}%` }" /></i>
        </div>
        <div class="barra">
          <div><span>Fibra</span><span><b>{{ numero(dia.fibre) }}</b>{{ dia.metas.fibre ? ` de ${numero(dia.metas.fibre)}` : '' }} g</span></div>
          <i><i class="fibre" :style="{ width: `${dia.metas.fibre ? Math.min(100, dia.fibre / dia.metas.fibre * 100) : 0}%` }" /></i>
        </div>
    </div>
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
const buscar = async (id) => ({ dias: (await resumo(id, somaDias(hoje.value, -6), hoje.value)).days || [] })
const falta = computed(() => null)

// Só os dias com registro vêm na resposta: sem o de hoje, zero, com a meta do último dia.
const dia = computed(() => {
  const dias = dados.value.dias
  const d = dias.find((x) => x.date === hoje.value) || {}
  const comMeta = d.targets ? d : [...dias].reverse().find((x) => x.targets) || {}
  const de = (k) => Number(d[k]) || 0
  return { energy: de('energy'), protein: de('protein'), carbohydrate: de('carbohydrate'), fat: de('fat'), fibre: de('fibre'),
    metas: comMeta.targets || {}, parcial: d.complete === false }
})
const parte = computed(() => (dia.value.metas.energy ? dia.value.energy / dia.value.metas.energy : 0))
const saldo = computed(() => {
  const meta = dia.value.metas.energy
  if (!meta) return { antes: 'Hoje', valor: `${numero(dia.value.energy)} kcal` }
  const resta = Math.round(meta - dia.value.energy)
  return { antes: resta >= 0 ? 'Faltam' : 'Passou', valor: `${numero(Math.abs(resta))} kcal` }
})
const estado = computed(() => {
  if (semRede.value) return 'sem conexão'
  if (dia.value.parcial) return 'parcial'
  if (!dia.value.metas.energy) return 'hoje'
  return `${saldo.value.antes.toLowerCase()} ${largo.value ? saldo.value.valor : saldo.value.valor.replace(' kcal', '')}`
})
// Com um alimento sem calorias no registro, o total é o mínimo do dia.
const legenda = computed(() => (dia.value.parcial ? 'kcal ou mais' : dia.value.metas.energy ? `de ${numero(dia.value.metas.energy)} kcal` : 'kcal'))
const rotulo = computed(() => `${dia.value.parcial ? 'Pelo menos ' : ''}${numero(dia.value.energy)}${dia.value.metas.energy ? ` de ${numero(dia.value.metas.energy)}` : ''} kcal`)
const teto = computed(() => Math.max(dia.value.metas.energy || 0, ...dados.value.dias.map((d) => Number(d.energy) || 0), 1) * 1.05)
const semana = computed(() => Array.from({ length: 7 }, (_, i) => {
  const data = somaDias(hoje.value, i - 6)
  const energia = Number((dados.value.dias.find((d) => d.date === data) || {}).energy) || 0
  return { data, energia, hoje: i === 6, altura: energia / teto.value * 100,
    nome: i === 6 ? 'hoje' : dataDe(data).toLocaleDateString('pt-BR', { weekday: 'short' }).replace('.', '') }
}))
const rotuloSemana = computed(() => `Calorias por dia: ${semana.value.map((d) => `${d.nome} ${numero(d.energia)}`).join(', ')}`)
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
.a2 strong { font-size: 18px; line-height: 22px; }
.a3 { width: min(108px, 49cqh); height: min(108px, 49cqh); }
.valor { font-size: min(24px, 10cqw); line-height: 30px; font-weight: 500; white-space: nowrap; }
.kcal { display: block; font-size: min(24px, 10cqh); line-height: 28px; font-weight: 500; }
.cima { display: flex; align-items: center; gap: 14px; margin-top: min(10px, 4cqh); }
.lado { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 6px; }
.cheio { margin-left: 6px; gap: min(9px, 3cqh); }
.macro, .barra div { display: flex; justify-content: space-between; gap: 6px; white-space: nowrap; font-variant-numeric: tabular-nums; }
.macros { display: flex; gap: 18px; white-space: nowrap; }
.barras { display: flex; flex-direction: column; gap: 8px; }
.barra > i { display: block; height: 6px; margin-top: 4px; border-radius: 3px; background: rgba(255, 255, 255, 0.16); overflow: hidden; }
.barra i i { display: block; height: 100%; border-radius: 3px; }
.protein { background: #7cc4ff; }
.fibre { background: #9be0a8; }
.semana { position: relative; display: flex; gap: 6px; }
.semana > div { flex: 1; min-width: 0; text-align: center; }
.semana small { display: block; margin-top: 4px; font-size: 11px; line-height: 14px; opacity: 0.92; }
.semana .hoje small { font-weight: 600; opacity: 1; }
.coluna { display: flex; align-items: flex-end; height: min(60px, 24cqh); }
.coluna i { width: 100%; border-radius: 4px; background: rgba(255, 181, 102, 0.5); }
.hoje .coluna i { background: #ffb566; }
.meta { position: absolute; inset: 0 0 auto; height: min(60px, 24cqh); }
.meta i { position: absolute; left: 0; right: 0; border-top: 1.5px dashed rgba(255, 255, 255, 0.75); }
</style>
