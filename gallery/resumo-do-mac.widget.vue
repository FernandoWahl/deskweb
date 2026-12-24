<widget>
{
  "name": "Resumo do computador",
  "description": "CPU, memória, bateria e armazenamento em gráficos circulares",
  "icon": "circle.grid.2x2",
  "open": "app:com.apple.ActivityMonitor",
  "size": { "default": [2, 2], "min": [2, 1], "max": [4, 4] },
  "options": {
    "estilo": {
      "type": "choice",
      "label": "Estilo",
      "default": "grade",
      "group": "Exibição",
      "choices": [
        { "value": "grade", "label": "Quatro círculos" },
        { "value": "aneis", "label": "Anéis concêntricos" }
      ]
    },
    "detalhes": {
      "type": "toggle",
      "label": "Mostrar detalhes (GB, carga e uso)",
      "default": true,
      "group": "Exibição"
    },
    "ocultar_sem_bateria": {
      "type": "toggle",
      "label": "Ocultar bateria em computador de mesa",
      "default": false,
      "group": "Exibição",
      "help": "Em Mac mini, iMac, PC de mesa e outros sem bateria, esconde o círculo de bateria."
    },
    "alerta_disco": {
      "type": "number",
      "label": "Alerta de armazenamento abaixo de",
      "unit": "GB",
      "default": 20,
      "min": 5,
      "max": 500,
      "step": 5,
      "group": "Alertas",
      "help": "Deixa o gráfico de armazenamento vermelho quando sobrar menos espaço livre."
    }
  },
  "network": false,
  "author": "Fernando Wahl",
  "github": "FernandoWahl"
}
</widget>

<script setup>
import { computed } from 'vue'

const props = defineProps(['size', 'options', 'system', 'context', 'format'])

const GIB = 1024 ** 3
const GB = 1000 ** 3
const TB = 1000 ** 4
const R = 40
const CIRC = 2 * Math.PI * R
const RAIOS_ANEIS = [48, 38, 28, 18]

const limitar = (n) => Math.min(100, Math.max(0, Number.isFinite(n) ? n : 0))

function numero(valor, casas = 0) {
  const locale = (props.format && props.format.locale) || 'pt-BR'
  return new Intl.NumberFormat(locale, {
    minimumFractionDigits: 0,
    maximumFractionDigits: casas,
  }).format(valor)
}

function gbMemoria(bytes) {
  const v = bytes / GIB
  return numero(v, v >= 10 ? 0 : 1)
}

function espacoDisco(bytes) {
  if (bytes >= TB) return `${numero(bytes / TB, 1)} TB`
  return `${numero(Math.round(bytes / GB))} GB`
}

function duracao(minutos) {
  const h = Math.floor(minutos / 60)
  const m = Math.round(minutos % 60)
  return h > 0 ? `${h}h ${m}m` : `${m} min`
}

const cols = computed(() => (props.size && props.size.cols) || 2)
const rows = computed(() => (props.size && props.size.rows) || 2)
const emLinha = computed(() => rows.value === 1)
const compacto = computed(() => emLinha.value && cols.value <= 2)
const largo = computed(() => rows.value >= 2 && cols.value >= 3)
const mostrarDetalhes = computed(() => !(props.options && props.options.detalhes === false))
const conc = computed(() => props.options && props.options.estilo === 'aneis')

const algumLigado = computed(() => {
  const s = props.system
  return Boolean(s && (s.cpu || s.memory || s.power || s.disk))
})

const metricas = computed(() => {
  const s = props.system || {}
  const lista = []

  // 1. CPU
  const c = s.cpu
  if (c) {
    const pct = limitar(c.usage)
    const quente = c.thermal === 'critical' || pct >= 90
    const atencao = c.thermal === 'serious' || pct >= 75
    const cor = quente ? '#ff6961' : atencao ? '#ffd60a' : '#0a84ff'
    const u = Math.round(c.user || 0)
    const sys = Math.round(c.system || 0)
    lista.push({
      id: 'cpu',
      nome: 'CPU',
      curto: 'CPU',
      ativo: true,
      pct,
      centro: `${Math.round(pct)}%`,
      cor,
      // O Windows não separa apps e sistema.
      detalhe: c.user == null ? `${c.count} núcleos` : largo.value ? `Apps ${u}% · Sist. ${sys}%` : `Apps ${u}%`,
    })
  } else {
    lista.push({ id: 'cpu', nome: 'CPU', curto: 'CPU', ativo: false, pct: 0, centro: '—', cor: '#0a84ff', detalhe: 'Desligado' })
  }

  // 2. Memória
  const m = s.memory
  if (m && m.total > 0) {
    const pct = limitar((m.used / m.total) * 100)
    const critico = m.pressure === 'critical' || pct >= 92
    const alerta = m.pressure === 'warning' || pct >= 80
    const cor = critico ? '#ff6961' : alerta ? '#ffd60a' : '#64d2ff'
    lista.push({
      id: 'memoria',
      nome: 'Memória',
      curto: 'RAM',
      ativo: true,
      pct,
      centro: `${Math.round(pct)}%`,
      cor,
      detalhe: largo.value ? `${gbMemoria(m.used)} de ${gbMemoria(m.total)} GB` : `${gbMemoria(m.used)}/${gbMemoria(m.total)} GB`,
    })
  } else {
    lista.push({ id: 'memoria', nome: 'Memória', curto: 'RAM', ativo: false, pct: 0, centro: '—', cor: '#64d2ff', detalhe: 'Desligado' })
  }

  // 3. Bateria / Energia
  const p = s.power
  const ocultarSemBat = Boolean(props.options && props.options.ocultar_sem_bateria)
  if (!(p && !p.hasBattery && ocultarSemBat)) {
    if (p && p.hasBattery) {
      const pct = limitar(p.percent || 0)
      const cor = p.charging ? '#30d158' : pct <= 20 ? '#ff6961' : pct <= 40 ? '#ffd60a' : '#30d158'
      let detalhe = 'Na bateria'
      if (p.charging) detalhe = p.timeRemaining > 0 && largo.value ? `⚡ ${duracao(p.timeRemaining)}` : 'Carregando'
      else if (p.pluggedIn) detalhe = 'Na tomada'
      else if (p.timeRemaining > 0) detalhe = duracao(p.timeRemaining)
      lista.push({
        id: 'bateria',
        nome: 'Bateria',
        curto: 'Bat.',
        ativo: true,
        pct,
        centro: `${Math.round(pct)}%`,
        cor,
        detalhe,
      })
    } else if (p) {
      lista.push({
        id: 'bateria',
        nome: 'Energia',
        curto: 'AC',
        ativo: true,
        pct: 100,
        centro: 'AC',
        cor: '#30d158',
        detalhe: 'Na tomada',
      })
    } else {
      lista.push({ id: 'bateria', nome: 'Bateria', curto: 'Bat.', ativo: false, pct: 0, centro: '—', cor: '#30d158', detalhe: 'Desligado' })
    }
  }

  // 4. Armazenamento
  const d = s.disk
  if (d && d.total > 0) {
    const usado = d.used != null ? d.used : Math.max(0, d.total - d.free)
    const pct = limitar((usado / d.total) * 100)
    const limite = (Number(props.options && props.options.alerta_disco) || 20) * GB
    const cor = d.free < limite || pct >= 95 ? '#ff6961' : pct >= 85 ? '#ffd60a' : '#bf5af2'
    lista.push({
      id: 'disco',
      nome: largo.value ? 'Armazenamento' : 'Disco',
      curto: 'Disco',
      ativo: true,
      pct,
      centro: `${Math.round(pct)}%`,
      cor,
      detalhe: largo.value ? `${espacoDisco(d.free)} livres de ${espacoDisco(d.total)}` : `${espacoDisco(d.free)} livres`,
    })
  } else {
    lista.push({
      id: 'disco',
      nome: largo.value ? 'Armazenamento' : 'Disco',
      curto: 'Disco',
      ativo: false,
      pct: 0,
      centro: '—',
      cor: '#bf5af2',
      detalhe: 'Desligado',
    })
  }

  return lista
})

const aneis = computed(() =>
  metricas.value.map((item, i) => {
    const r = RAIOS_ANEIS[i] || 18
    const c = 2 * Math.PI * r
    return { ...item, r, c, offset: c * (1 - item.pct / 100) }
  }),
)
// Um clique num mostrador abre o app ou o ajuste dele; fora deles vale o "open" do manifesto.
const ABRE = {
  cpu: 'com.apple.ActivityMonitor',
  memoria: 'com.apple.ActivityMonitor',
  bateria: 'com.apple.Battery-Settings.extension',
  disco: 'com.apple.DiskUtility',
}
function abrirMetrica(id) {
  const api = window.deskweb
  if (ABRE[id] && api && typeof api.openApp === 'function') api.openApp(ABRE[id])
}
</script>

<template>
  <div
    class="card resumo"
    :class="{ linha: emLinha, compacto, largo, concentricos: conc }"
    :style="{ '--n': metricas.length }"
  >
    <template v-if="algumLigado">
      <template v-if="conc">
        <div class="alvo">
          <svg viewBox="0 0 112 112" aria-hidden="true">
            <g v-for="a in aneis" :key="a.id">
              <circle cx="56" cy="56" :r="a.r" class="trilha anel-conc" :style="{ stroke: a.cor }" />
              <circle
                v-if="a.ativo && a.pct > 0"
                cx="56"
                cy="56"
                :r="a.r"
                class="arco anel-conc"
                :stroke="a.cor"
                :stroke-dasharray="a.c"
                :stroke-dashoffset="a.offset"
              />
            </g>
          </svg>
        </div>
        <ul class="legenda">
          <li v-for="m in metricas" :key="m.id" :class="{ inativo: !m.ativo }" @click.stop="abrirMetrica(m.id)">
            <i :style="{ background: m.cor }" />
            <div class="texto">
              <div class="topo">
                <span class="rotulo">{{ compacto ? m.curto : m.nome }}</span>
                <b>{{ m.centro }}</b>
              </div>
              <small v-if="mostrarDetalhes && (!emLinha || cols >= 3)">{{ m.detalhe }}</small>
            </div>
          </li>
        </ul>
      </template>

      <div v-else class="grade">
        <div v-for="m in metricas" :key="m.id" class="celula" :class="{ inativo: !m.ativo }" @click.stop="abrirMetrica(m.id)">
          <div class="grafico">
            <svg viewBox="0 0 100 100" aria-hidden="true">
              <circle cx="50" cy="50" :r="R" class="trilha" />
              <circle
                v-if="m.ativo && m.pct > 0"
                cx="50"
                cy="50"
                :r="R"
                class="arco"
                :stroke="m.cor"
                :stroke-dasharray="CIRC"
                :stroke-dashoffset="CIRC * (1 - m.pct / 100)"
              />
            </svg>
            <b class="valor">{{ m.centro }}</b>
          </div>
          <div class="meta">
            <span class="nome">{{ compacto ? m.curto : m.nome }}</span>
            <small v-if="mostrarDetalhes && (!emLinha || cols >= 3)">{{ m.detalhe }}</small>
          </div>
        </div>
      </div>
    </template>

    <p v-else class="vazio">Ligue CPU, Memória, Disco e Energia em Ajustes › Monitoramento.</p>
  </div>
</template>

<style>
.resumo {
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 12px 14px;
}
.resumo.compacto {
  padding: 8px 10px;
}

/* ——— Modo 1: Quatro gráficos circulares ——— */
.grade {
  width: 100%;
  height: 100%;
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  grid-template-rows: repeat(2, minmax(0, 1fr));
  gap: 8px 10px;
  align-items: center;
}
.resumo.linha .grade {
  grid-template-columns: repeat(var(--n, 4), minmax(0, 1fr));
  grid-template-rows: 1fr;
  gap: 6px;
}
.resumo.largo .grade {
  gap: 10px 14px;
}

.celula {
  min-width: 0;
  min-height: 0;
  height: 100%;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 4px;
}
.celula.inativo {
  opacity: 0.45;
}
.resumo.largo .celula {
  flex-direction: row;
  justify-content: flex-start;
  gap: 12px;
  padding: 6px 10px;
  border-radius: 12px;
  background: rgba(255, 255, 255, 0.035);
}

.grafico {
  position: relative;
  width: min(29cqh, 34cqw);
  aspect-ratio: 1;
  flex: none;
  display: grid;
  place-items: center;
}
.resumo.linha .grafico {
  width: min(56cqh, calc((100cqw - 24px) / var(--n, 4) - 4px));
}
.resumo.largo .grafico {
  width: min(34cqh, 20cqw);
}

svg {
  width: 100%;
  height: 100%;
  transform: rotate(-90deg);
  overflow: visible;
}
circle {
  fill: none;
  stroke-width: 8.5;
}
.trilha {
  stroke: rgba(255, 255, 255, 0.11);
}
.arco {
  stroke-linecap: round;
  transition: stroke-dashoffset 0.5s ease, stroke 0.3s ease;
}

.valor {
  position: absolute;
  font-size: clamp(10px, min(8.5cqh, 9.5cqw), 22px);
  font-weight: 500;
  line-height: 1;
  letter-spacing: -0.02em;
  font-variant-numeric: tabular-nums;
}
.resumo.linha .valor {
  font-size: clamp(9px, min(16cqh, 6.2cqw), 17px);
}
.resumo.largo .valor {
  font-size: clamp(12px, min(9cqh, 5.2cqw), 22px);
}

.meta {
  min-width: 0;
  max-width: 100%;
  display: flex;
  flex-direction: column;
  align-items: center;
  text-align: center;
  gap: 1px;
}
.resumo.largo .meta {
  align-items: flex-start;
  text-align: left;
  gap: 3px;
  flex: 1;
}

.nome {
  max-width: 100%;
  font-size: clamp(10px, min(5.2cqh, 6cqw), 14px);
  font-weight: 500;
  color: rgba(255, 255, 255, 0.88);
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.resumo.linha .nome {
  font-size: clamp(9px, min(11cqh, 4.8cqw), 12px);
}
.resumo.largo .nome {
  font-size: clamp(12px, min(5.8cqh, 3.8cqw), 15px);
}

.meta small {
  max-width: 100%;
  font-size: clamp(9px, min(4.3cqh, 5cqw), 12px);
  color: rgba(255, 255, 255, 0.56);
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.resumo.linha .meta small {
  font-size: clamp(9px, min(9.5cqh, 3.4cqw), 11px);
}
.resumo.largo .meta small {
  font-size: clamp(11px, min(4.8cqh, 3.2cqw), 13px);
}

/* ——— Modo 2: Anéis concêntricos ——— */
.resumo.concentricos {
  gap: 12px;
  justify-content: space-between;
}
.resumo.concentricos:not(.linha):not(.largo) {
  flex-direction: column;
  gap: 8px;
}
.alvo {
  flex: none;
  width: min(48cqh, 48cqw);
  aspect-ratio: 1;
}
.resumo.concentricos.linha .alvo {
  width: min(78cqh, 34cqw);
}
.resumo.concentricos.largo .alvo {
  width: min(74cqh, 40cqw);
}
.anel-conc {
  stroke-width: 6.8;
}
.trilha.anel-conc {
  opacity: 0.18;
}

.legenda {
  list-style: none;
  margin: 0;
  padding: 0;
  flex: 1;
  width: 100%;
  min-width: 0;
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 5px 10px;
  align-content: center;
}
.resumo.concentricos.largo .legenda {
  grid-template-columns: 1fr;
  gap: 7px;
}
.legenda li {
  min-width: 0;
  display: flex;
  align-items: center;
  gap: 6px;
}
.legenda li.inativo {
  opacity: 0.45;
}
.legenda i {
  width: 7px;
  height: 7px;
  border-radius: 50%;
  flex: none;
}
.legenda .texto {
  flex: 1;
  min-width: 0;
  display: flex;
  flex-direction: column;
  gap: 1px;
}
.legenda .topo {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 4px;
  font-size: clamp(10px, min(5cqh, 5.2cqw), 13px);
}
.legenda .rotulo {
  color: rgba(255, 255, 255, 0.78);
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.legenda b {
  font-weight: 600;
  font-variant-numeric: tabular-nums;
}
.legenda small {
  font-size: clamp(9px, min(4.2cqh, 3.6cqw), 11px);
  color: rgba(255, 255, 255, 0.54);
  font-variant-numeric: tabular-nums;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}

.vazio {
  margin: 0;
  font-size: 12px;
  line-height: 1.4;
  color: rgba(255, 255, 255, 0.6);
  text-align: center;
}
</style>
