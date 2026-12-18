<widget>
{
  "name": "Rede",
  "description": "Download e upload com gráfico, tipo de conexão, VPN, sinal do Wi-Fi e IP local",
  "icon": "arrow.up.arrow.down",
  "open": "x-apple.systempreferences:com.apple.Network-Settings.extension",
  "size": { "default": [2, 1], "min": [1, 1], "max": [4, 4] },
  "options": {
    "unidade": {
      "type": "choice",
      "label": "Unidade",
      "default": "bytes",
      "group": "Exibição",
      "choices": [
        { "value": "bytes", "label": "Bytes (MB/s)" },
        { "value": "bits", "label": "Bits (Mbps)" }
      ]
    },
    "grafico": {
      "type": "toggle",
      "label": "Mostrar gráfico",
      "default": true,
      "group": "Exibição",
      "help": "Aparece a partir de 3 colunas ou 2 linhas."
    },
    "detalhes": {
      "type": "toggle",
      "label": "Mostrar detalhes (sinal, link, IP e total)",
      "default": true,
      "group": "Exibição",
      "help": "Aparecem a partir de 2 linhas."
    },
    "ip": {
      "type": "toggle",
      "label": "Mostrar IP local",
      "default": true,
      "group": "Exibição",
      "help": "Desligue se costuma compartilhar a tela."
    }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed, ref, watch } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const PONTOS = 60
const W = 100
const H = 40
const TIPO = { wifi: 'Wi‑Fi', ethernet: 'Ethernet', cellular: 'Celular', other: 'Rede' }
const NIVEIS = ['Fraco', 'Razoável', 'Bom', 'Excelente']

// Arcos do Wi‑Fi, do menor para o maior: acendem conforme o sinal.
const ARCOS = ['M8.5 14.5a5 5 0 0 1 7 0', 'M5.5 11.5a9.2 9.2 0 0 1 13 0', 'M2.5 8.5a13.5 13.5 0 0 1 19 0']
const ICONES = {
  ethernet: ['M7 3h10v7a5 5 0 0 1-10 0z', 'M10 3v3', 'M14 3v3', 'M12 15v6'],
  cellular: ['M5 20v-3', 'M10 20v-7', 'M15 20v-11', 'M20 20v-15'],
  other: ['M12 3a9 9 0 1 0 0 18a9 9 0 1 0 0-18', 'M3 12h18', 'M12 3c3 3.2 3 14.8 0 18', 'M12 3c-3 3.2-3 14.8 0 18'],
  offline: [...ARCOS, 'M12 18.5h.01', 'M3 3l18 18'],
  cadeado: ['M6 11h12v9H6z', 'M8.5 11V8a3.5 3.5 0 0 1 7 0v3'],
  baixo: ['M12 5v14', 'M6 13l6 6 6-6'],
  cima: ['M12 19V5', 'M6 11l6-6 6 6'],
  sinal: [...ARCOS, 'M12 18.5h.01'],
  link: ['M4 16a8 8 0 0 1 16 0', 'M12 16l4-4'],
  ip: ['M4 5h16v11H4z', 'M9 20h6', 'M12 16v4'],
  total: ['M7 4v16', 'M3 16l4 4 4-4', 'M17 20V4', 'M13 8l4-4 4 4'],
}

const net = computed(() => props.system && props.system.network)

// Últimas leituras, para o gráfico (a página manda uma a cada poucos segundos).
const historico = ref([])
watch(net, (n) => {
  if (!n) return
  historico.value = [...historico.value, { d: Number(n.download) || 0, u: Number(n.upload) || 0 }].slice(-PONTOS)
}, { immediate: true })

const cols = computed(() => (props.size && props.size.cols) || 2)
const rows = computed(() => (props.size && props.size.rows) || 1)
// mini: 1×1 · linha: 1 linha e 2+ colunas · bloco: 2+ linhas (2×2, 1×2, 4×3...)
const layout = computed(() => {
  if (rows.value === 1) return cols.value === 1 ? 'mini' : 'linha'
  return 'bloco'
})
const estreito = computed(() => cols.value === 1 && rows.value > 1)
const mostraGrafico = computed(() => props.options.grafico !== false
  && (layout.value === 'bloco' || (layout.value === 'linha' && cols.value >= 3)))
const mostraDetalhes = computed(() => props.options.detalhes !== false && layout.value === 'bloco')

function numero(valor, casas = 0) {
  const locale = (props.format && props.format.locale) || 'pt-BR'
  return new Intl.NumberFormat(locale, { minimumFractionDigits: 0, maximumFractionDigits: casas }).format(valor)
}

function velocidade(bytes) {
  const bits = props.options.unidade === 'bits'
  let v = Math.max(0, Number(bytes) || 0) * (bits ? 8 : 1)
  const unidades = bits ? ['bps', 'Kbps', 'Mbps', 'Gbps'] : ['B/s', 'KB/s', 'MB/s', 'GB/s']
  let i = 0
  while (v >= 1000 && i < unidades.length - 1) { v /= 1000; i++ }
  return { valor: numero(v, v >= 100 || i === 0 ? 0 : 1), unidade: unidades[i] }
}

function total(bytes) {
  const unidades = ['B', 'KB', 'MB', 'GB', 'TB']
  let v = Math.max(0, Number(bytes) || 0)
  let i = 0
  while (v >= 1000 && i < unidades.length - 1) { v /= 1000; i++ }
  return `${numero(v, i >= 3 && v < 100 ? 1 : 0)} ${unidades[i]}`
}

const down = computed(() => velocidade(net.value ? net.value.download : 0))
const up = computed(() => velocidade(net.value ? net.value.upload : 0))

const conexao = computed(() => {
  const n = net.value
  if (!n || !n.online || n.type === 'none') return { icone: 'offline', nome: 'Sem conexão' }
  return { icone: TIPO[n.type] ? n.type : 'other', nome: TIPO[n.type] || 'Rede' }
})

// Sinal do Wi‑Fi pelo RSSI: -55 ou melhor é excelente, abaixo de -75 é fraco.
const sinal = computed(() => {
  const n = net.value
  const w = n && n.type === 'wifi' ? n.wifi : null
  if (!w || !w.rssi) return null
  const r = w.rssi
  const nivel = r >= -55 ? 3 : r >= -67 ? 2 : r >= -75 ? 1 : 0
  return { nivel, nome: NIVEIS[nivel], rssi: r, link: Number(w.txRate) || 0 }
})

const maximo = computed(() => Math.max(1, ...historico.value.map((p) => Math.max(p.d, p.u))))
function caminho(chave) {
  const h = historico.value
  if (h.length < 2) return ''
  return h.map((p, i) => {
    const x = (i / (h.length - 1)) * W
    const y = H - 1 - (p[chave] / maximo.value) * (H - 6)
    return `${i ? 'L' : 'M'}${x.toFixed(2)} ${y.toFixed(2)}`
  }).join(' ')
}
const linhaD = computed(() => caminho('d'))
const linhaU = computed(() => caminho('u'))
const areaD = computed(() => (linhaD.value ? `${linhaD.value} L${W} ${H} L0 ${H} Z` : ''))
const pico = computed(() => velocidade(Math.max(0, ...historico.value.map((p) => p.d))))

const detalhes = computed(() => {
  const n = net.value
  if (!n) return []
  const lista = []
  const s = sinal.value
  if (s) lista.push({ icone: 'sinal', rotulo: 'Sinal', valor: `${s.nome} · ${s.rssi} dBm` })
  if (s && s.link > 0) lista.push({ icone: 'link', rotulo: 'Link', valor: `${numero(s.link)} Mbps` })
  if (props.options.ip !== false && n.localIP) lista.push({ icone: 'ip', rotulo: 'IP local', valor: n.localIP })
  if (n.totalDownload || n.totalUpload) {
    lista.push({ icone: 'total', rotulo: 'Total', valor: `↓ ${total(n.totalDownload)}  ↑ ${total(n.totalUpload)}` })
  }
  const limite = rows.value >= 3 || cols.value >= 4 ? 4 : cols.value >= 2 ? 2 : 1
  return lista.slice(0, limite)
})
</script>

<template>
  <div class="card" :class="[layout, { estreito, offline: conexao.icone === 'offline' }]">
    <template v-if="net">
      <header class="cab">
        <span class="conexao" :class="conexao.icone" :title="conexao.nome">
          <svg v-if="conexao.icone === 'wifi'" class="ico" viewBox="0 0 24 24" aria-hidden="true">
            <path v-for="(d, i) in ARCOS" :key="i" :d="d" :class="{ apagado: sinal && i >= sinal.nivel }" />
            <circle cx="12" cy="18.5" r="1.5" class="ponto" />
          </svg>
          <svg v-else class="ico" viewBox="0 0 24 24" aria-hidden="true">
            <path v-for="(d, i) in ICONES[conexao.icone]" :key="i" :d="d" />
          </svg>
        </span>
        <span v-if="layout !== 'mini' && !estreito" class="nome">{{ conexao.nome }}</span>
        <span class="selos">
          <span v-if="net.vpn" class="selo vpn" title="VPN ligada">
            <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><path v-for="(d, i) in ICONES.cadeado" :key="i" :d="d" /></svg>
            <template v-if="layout !== 'mini'">VPN</template>
          </span>
          <span v-if="net.expensive && layout !== 'mini'" class="selo" title="Conexão limitada (hotspot)">Hotspot</span>
          <span v-if="net.constrained && layout !== 'mini'" class="selo" title="Modo de dados baixos">Dados baixos</span>
        </span>
      </header>

      <div class="corpo">
        <div class="velocidades">
          <div class="vel down" title="Download">
            <span class="seta"><svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><path v-for="(d, i) in ICONES.baixo" :key="i" :d="d" /></svg></span>
            <span class="num">{{ down.valor }}</span><span class="un">{{ down.unidade }}</span>
          </div>
          <div class="vel up" title="Upload">
            <span class="seta"><svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><path v-for="(d, i) in ICONES.cima" :key="i" :d="d" /></svg></span>
            <span class="num">{{ up.valor }}</span><span class="un">{{ up.unidade }}</span>
          </div>
        </div>

        <div v-if="mostraGrafico" class="grafico">
          <svg :viewBox="`0 0 ${W} ${H}`" preserveAspectRatio="none" aria-hidden="true">
            <path v-if="areaD" :d="areaD" class="area" />
            <path v-if="linhaD" :d="linhaD" class="l-d" />
            <path v-if="linhaU" :d="linhaU" class="l-u" />
          </svg>
          <span v-if="historico.length > 1" class="pico">pico {{ pico.valor }} {{ pico.unidade }}</span>
        </div>
      </div>

      <ul v-if="mostraDetalhes && detalhes.length" class="detalhes" :class="{ 'sem-rotulo': cols <= 2 }">
        <li v-for="d in detalhes" :key="d.rotulo" :title="`${d.rotulo}: ${d.valor}`">
          <svg class="ico" viewBox="0 0 24 24" aria-hidden="true"><path v-for="(p, i) in ICONES[d.icone]" :key="i" :d="p" /></svg>
          <span class="rot">{{ d.rotulo }}</span>
          <b>{{ d.valor }}</b>
        </li>
      </ul>
    </template>
    <p v-else class="aviso">Ligue Rede em Ajustes › Monitoramento.</p>
  </div>
</template>

<style>
.card { display: flex; flex-direction: column; gap: 6px; height: 100%; min-height: 0; overflow: hidden; }

.cab { display: flex; align-items: center; gap: 6px; font-size: 11px; min-width: 0; }
.conexao { flex: none; width: 20px; height: 20px; border-radius: 6px; display: grid; place-items: center; background: rgba(100, 210, 255, 0.18); color: #64d2ff; }
.conexao.ethernet { background: rgba(48, 209, 88, 0.18); color: #30d158; }
.conexao.cellular { background: rgba(255, 214, 10, 0.18); color: #ffd60a; }
.conexao.other { background: rgba(255, 255, 255, 0.14); color: rgba(255, 255, 255, 0.85); }
.conexao.offline { background: rgba(255, 69, 58, 0.18); color: #ff453a; }
.nome { font-weight: 600; opacity: 0.85; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.selos { margin-left: auto; display: flex; gap: 4px; flex: none; }
.selo { display: inline-flex; align-items: center; gap: 3px; font-size: 10px; font-weight: 600; padding: 2px 6px; border-radius: 99px; background: rgba(255, 255, 255, 0.12); white-space: nowrap; }
.selo.vpn { background: rgba(191, 90, 242, 0.22); color: #da8fff; }
.selo .ico { width: 10px; height: 10px; }

.ico { width: 14px; height: 14px; flex: none; fill: none; stroke: currentColor; stroke-width: 2; stroke-linecap: round; stroke-linejoin: round; }
.ico .apagado { opacity: 0.28; }
.ico .ponto { fill: currentColor; stroke: none; }

.corpo { flex: 1; min-height: 0; display: flex; flex-direction: column; gap: 6px; }
.velocidades { display: flex; gap: 14px; min-width: 0; }
.vel { display: flex; align-items: baseline; gap: 4px; min-width: 0; white-space: nowrap; font-variant-numeric: tabular-nums; }
.seta { align-self: center; flex: none; width: 18px; height: 18px; border-radius: 50%; display: grid; place-items: center; }
.seta .ico { width: 11px; height: 11px; stroke-width: 2.6; }
.down .seta { background: rgba(100, 210, 255, 0.2); color: #64d2ff; }
.up .seta { background: rgba(255, 159, 10, 0.2); color: #ff9f0a; }
.num { font-size: var(--num); font-weight: 300; line-height: 1; }
.un { font-size: calc(var(--num) * 0.42); opacity: 0.6; }

.grafico { position: relative; flex: 1; min-height: 22px; min-width: 0; }
.grafico svg { position: absolute; inset: 0; width: 100%; height: 100%; }
.area { fill: rgba(100, 210, 255, 0.16); }
.l-d, .l-u { fill: none; stroke-width: 1.6; stroke-linejoin: round; vector-effect: non-scaling-stroke; }
.l-d { stroke: #64d2ff; }
.l-u { stroke: #ff9f0a; }
.pico { position: absolute; top: 0; right: 0; font-size: 10px; opacity: 0.55; font-variant-numeric: tabular-nums; }

.detalhes { list-style: none; margin: 0; padding: 0; display: grid; grid-template-columns: repeat(auto-fill, minmax(150px, 1fr)); gap: 3px 12px; font-size: 11px; }
.detalhes li { display: flex; align-items: center; gap: 5px; min-width: 0; }
.detalhes .ico { width: 12px; height: 12px; opacity: 0.6; }
.detalhes .rot { opacity: 0.6; white-space: nowrap; }
.detalhes b { font-weight: 500; margin-left: auto; min-width: 0; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.detalhes.sem-rotulo { grid-template-columns: 1fr; }
.detalhes.sem-rotulo .rot { display: none; }
.detalhes.sem-rotulo b { margin-left: 0; }

/* 1×1: ícones e as duas velocidades empilhadas. */
.mini { justify-content: space-between; --num: min(30cqh, 28cqw); }
.mini .velocidades { flex-direction: column; gap: 5px; }
.mini .up { --num: min(20cqh, 19cqw); }
.mini .seta { width: 15px; height: 15px; }
.mini .seta .ico { width: 9px; height: 9px; }

/* Uma linha: velocidades à esquerda e, com espaço, o gráfico à direita. */
.linha { --num: min(38cqh, 12cqw); }
.linha .corpo { flex-direction: row; align-items: center; gap: 12px; }
.linha .grafico { align-self: stretch; }

/* 2+ linhas (inclusive o quadrado 2×2). */
.bloco { --num: min(15cqh, 11cqw); }
.estreito { --num: min(12cqh, 22cqw); }
.estreito .velocidades { flex-direction: column; gap: 4px; }

.offline .num { opacity: 0.4; }
.aviso { margin: 0; font-size: 12px; opacity: 0.7; }
</style>
