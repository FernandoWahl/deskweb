<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { MoonPhase } from 'astronomy-engine'
import { phaseName } from './astro'
import { HOLIDAY_OVERRIDES } from './holidays'
import { SHOWERS } from './showers'
import { FESTIVE_EVENTS, RARE_EVENTS_BY_LANDSCAPE, SCENE_EFFECTS, TEST_PLACES, moonIlluminationForAngle, patchSearch, parseDebugOverrides, type RareEventId } from './debug'
import { DEFAULT_LANDSCAPE, LANDSCAPES, LANDSCAPE_TITLES, parseLandscape, type Landscape } from './landscapes'
import { SEASONS, parseSeason, type CityAgentState, type Season } from './life'
import MoonDisc from './MoonDisc.vue'
import { CLIMATES, CLIMATE_TITLES, parseClimate } from './weather'

const props = defineProps<{
  search: string
  /** Dentro de outro painel (Lab): sem janela própria, sem recolher e sem a escolha de paisagem. */
  embedded?: boolean
  /** Paisagem da cena quando ela não vem da query (no Lab, vem do papel de parede). */
  landscape?: Landscape | null
}>()

const emit = defineEmits<{
  updateSearch: [next: string]
  triggerRare: [kind: RareEventId]
}>()

const collapsed = ref(false)

const params = computed(() => new URLSearchParams(props.search))
const activeLandscape = computed<Landscape>(
  () => props.landscape ?? parseLandscape(params.value.get('landscape')) ?? DEFAULT_LANDSCAPE,
)
/** Efeitos da cena (qualquer paisagem) e depois os eventos raros da paisagem. */
const rareEvents = computed(() => [...SCENE_EFFECTS, ...FESTIVE_EVENTS, ...RARE_EVENTS_BY_LANDSCAPE[activeLandscape.value]])
const activeClimate = computed(() => parseClimate(params.value.get('weather')) ?? '')
/** Lugar de teste escolhido (pela latitude na URL); vazio = o lugar do app. */
const activePlace = computed(() => TEST_PLACES.find((p) => String(p.lat) === params.value.get('lat'))?.id ?? '')
function setPlace(id: string) {
  const place = TEST_PLACES.find((p) => p.id === id)
  apply(place ? { lat: String(place.lat), lon: String(place.lon), city: place.city } : { lat: null, lon: null, city: null })
}
const activeSeason = computed<Season | ''>(() => parseSeason(params.value.get('season')) ?? '')
const overrides = computed(() => parseDebugOverrides(props.search))

const textAllOff = computed(() => params.value.get('text') === '0')
const clockOn = computed(() => (params.value.get('clock') ?? (textAllOff.value ? '0' : '1')) !== '0')
const dateOn = computed(() => (params.value.get('date') ?? (textAllOff.value ? '0' : '1')) !== '0')
const placeOn = computed(() => (params.value.get('place') ?? (textAllOff.value ? '0' : '1')) !== '0')
const infoOn = computed(() => (params.value.get('info') ?? (textAllOff.value ? '0' : '1')) !== '0')
const sunPathOn = computed(() => params.value.get('sunpath') !== '0')
const analemmaOn = computed(() => params.value.get('analemma') === '1')
const allTextsHidden = computed(() => !clockOn.value && !dateOn.value && !placeOn.value && !infoOn.value)

const currentSpeed = computed(() => {
  const s = params.value.get('speed')
  if (s !== null) return Number.parseFloat(s)
  return params.value.has('at') ? 0 : 1
})

/** Minutos desde 00:00 para o slider de horário. */
const timeMinutes = computed(() => {
  const at = params.value.get('at')
  const d = at ? new Date(at) : new Date()
  const valid = Number.isNaN(d.getTime()) ? new Date() : d
  return valid.getHours() * 60 + valid.getMinutes()
})

const timeLabel = computed(() => {
  const total = timeMinutes.value
  const hh = String(Math.floor(total / 60)).padStart(2, '0')
  const mm = String(total % 60).padStart(2, '0')
  return params.value.has('at') ? `${hh}:${mm}` : `Agora (${hh}:${mm})`
})

function apply(patch: Record<string, string | null | undefined>) {
  emit('updateSearch', patchSearch(props.search, patch))
}

function setLandscape(id: Landscape) {
  apply({ landscape: id })
}

function setTimeMinutes(mins: number) {
  const hh = String(Math.floor(mins / 60)).padStart(2, '0')
  const mm = String(mins % 60).padStart(2, '0')
  const currentAt = params.value.get('at')
  const datePart = currentAt && /^\d{4}-\d{2}-\d{2}/.test(currentAt) ? currentAt.slice(0, 10) : todayISO()
  apply({ at: `${datePart}T${hh}:${mm}` })
}

function todayISO() {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

function setTimePreset(kind: 'now' | 'dawn' | 'day' | 'dusk' | 'night' | 'newyear' | 'christmas' | 'orion' | 'crux' | 'scorpius') {
  const day = todayISO()
  switch (kind) {
    case 'now':
      apply({ at: null, speed: null })
      break
    case 'dawn':
      apply({ at: `${day}T05:35` })
      break
    case 'day':
      apply({ at: `${day}T15:00` })
      break
    case 'dusk':
      apply({ at: `${day}T18:35` })
      break
    case 'night':
      apply({ at: `${day}T21:30` })
      break
    case 'newyear':
      apply({ at: `${new Date().getFullYear()}-12-31T23:58:30`, speed: '1' }) // o relógio anda: contagem e fogos
      break
    // Céu estrelado: noites de lua nova com uma constelação conhecida bem alta (São Paulo), linhas à mostra.
    case 'orion':
      apply({ at: '2027-01-07T23:30', moon: '0', constellations: 'always' })
      break
    case 'crux':
      apply({ at: '2027-05-06T21:00', moon: '0', constellations: 'always' })
      break
    case 'scorpius':
      apply({ at: '2027-07-04T22:00', moon: '0', constellations: 'always' })
      break
    case 'christmas':
      // Noite de Natal perto da meia-noite: o Papai Noel passa com certeza.
      apply({ at: `${new Date().getFullYear()}-12-24T23:35`, speed: '1' })
      break
  }
}

function setSpeed(speed: number) {
  if (speed === 1 && !params.value.has('at')) apply({ speed: null })
  else apply({ speed: String(speed) })
}

function toggleAllText() {
  if (allTextsHidden.value) {
    apply({ text: null, clock: null, date: null, place: null, info: null })
  } else {
    apply({ text: '0', clock: null, date: null, place: null, info: null })
  }
}

function toggleTextPart(key: 'clock' | 'date' | 'place' | 'info', current: boolean) {
  if (textAllOff.value) {
    // Expande text=0 nas partes individuais e liga só a clicada
    const base: Record<string, string | null> = {
      text: null,
      clock: '0',
      date: '0',
      place: '0',
      info: '0',
    }
    base[key] = '1'
    apply(base)
  } else {
    apply({ [key]: current ? '0' : null })
  }
}

const SEASON_LABELS: Record<Season, string> = {
  spring: 'Primavera',
  summer: 'Verão',
  autumn: 'Outono',
  winter: 'Inverno',
}

const MOON_PRESETS: { angle: number; label: string }[] = [
  { angle: 0, label: 'Nova' },
  { angle: 45, label: 'Cresc.' },
  { angle: 90, label: 'Q. Cresc.' },
  { angle: 135, label: 'Gib. Cr.' },
  { angle: 180, label: 'Cheia' },
  { angle: 225, label: 'Gib. Ming.' },
  { angle: 270, label: 'Q. Ming.' },
  { angle: 315, label: 'Ming.' },
]
const effectiveDate = computed(() => {
  const at = params.value.get('at')
  const d = at ? new Date(at) : new Date()
  return Number.isNaN(d.getTime()) ? new Date() : d
})
const currentMoonAngle = computed(() => overrides.value.moonPhase ?? MoonPhase(effectiveDate.value))
const currentMoonIllumination = computed(() => moonIlluminationForAngle(currentMoonAngle.value))
const currentMoonLabel = computed(() => {
  const pct = Math.round(currentMoonIllumination.value * 100)
  return `${phaseName(currentMoonAngle.value)} · ${pct}%`
})

const AGENT_OPTIONS: { value: CityAgentState | ''; label: string }[] = [
  { value: '', label: 'Inativo' },
  { value: 'waiting', label: 'Esperando' },
  { value: 'working', label: 'Trabalhando' },
]

const MAC_HINTS: Partial<Record<Landscape, { cpu?: string; traffic?: string; agents?: string }>> = {
  city: { cpu: 'janelas', traffic: 'trânsito', agents: 'estação e trem' },
  mountains: { cpu: 'cabana', agents: 'teleférico e trilha' },
  hills: { cpu: 'moinho e chaminé', traffic: 'estrada', agents: 'trator e celeiro' },
  dunes: { cpu: 'acampamento', agents: 'fogueira e lampião' },
  sea: { cpu: 'farol', traffic: 'barcos e navios', agents: 'píer e farol' },
  forest: { cpu: 'fogueira e chaminé', traffic: 'rádio, pássaros e vaga-lumes', agents: 'torre e cabana' },
  lake: { traffic: 'barcos, patos e vaga-lumes', agents: 'lampião do deck' },
  field: { cpu: 'catavento', traffic: 'andorinhas, sementes e vaga-lumes', agents: 'lampião da árvore' },
  station: { cpu: 'trem-bala e janelas', traffic: 'metrô e carga', agents: 'estação e sinais' },
  glacier: { cpu: 'janelas da base', traffic: 'antena e aurora', agents: 'farol da base' },
}
const macHints = computed(() => MAC_HINTS[activeLandscape.value] ?? null)

function onKeydown(e: KeyboardEvent) {
  if (props.embedded) return
  const tag = (e.target as HTMLElement | null)?.tagName
  if (tag === 'INPUT' || tag === 'SELECT' || tag === 'TEXTAREA') return
  if ((e.key === 'd' || e.key === 'D') && !e.metaKey && !e.ctrlKey && !e.altKey) {
    collapsed.value = !collapsed.value
  }
}

onMounted(() => window.addEventListener('keydown', onKeydown))
onBeforeUnmount(() => window.removeEventListener('keydown', onKeydown))
</script>

<template>
  <aside class="debug-root" :class="{ embedded }" @click.stop>
    <button
      v-if="collapsed && !embedded"
      type="button"
      class="debug-toggle"
      data-action="expand"
      title="Abrir menu de debug (tecla D)"
      @click="collapsed = false"
    >
      <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round">
        <line x1="4" y1="6" x2="20" y2="6" />
        <line x1="4" y1="12" x2="20" y2="12" />
        <line x1="4" y1="18" x2="20" y2="18" />
        <circle cx="9" cy="6" r="2" fill="currentColor" />
        <circle cx="15" cy="12" r="2" fill="currentColor" />
        <circle cx="10" cy="18" r="2" fill="currentColor" />
      </svg>
      <span>Debug</span>
      <kbd>D</kbd>
    </button>

    <div v-else class="debug-panel">
      <header v-if="!embedded" class="panel-head">
        <span class="panel-title">Debug da Cena</span>
        <button
          type="button"
          class="icon-btn"
          data-action="collapse"
          title="Recolher menu para ver tudo (tecla D)"
          @click="collapsed = true"
        >
          <span>Ocultar</span>
          <kbd>D</kbd>
        </button>
      </header>

      <!-- 1. Paisagem -->
      <section v-if="!embedded" class="group">
        <div class="group-head"><span>Paisagem</span></div>
        <div class="grid-3">
          <button
            v-for="id in LANDSCAPES"
            :key="id"
            type="button"
            class="chip-btn"
            :class="{ active: activeLandscape === id }"
            :data-landscape="id"
            @click="setLandscape(id)"
          >
            {{ LANDSCAPE_TITLES[id] }}
          </button>
        </div>
      </section>

      <!-- 2. Horário e Velocidade -->
      <section class="group">
        <div class="group-head">
          <label for="sky-debug-time">Horário</label>
          <strong class="mono">{{ timeLabel }}</strong>
        </div>
        <input
          id="sky-debug-time"
          type="range"
          class="slider"
          min="0"
          max="1435"
          step="5"
          :value="timeMinutes"
          @input="setTimeMinutes(Number(($event.target as HTMLInputElement).value))"
        />
        <div class="grid-3">
          <button type="button" class="chip-btn" :class="{ active: !params.has('at') }" @click="setTimePreset('now')">Agora</button>
          <button type="button" class="chip-btn" @click="setTimePreset('dawn')">Aurora</button>
          <button type="button" class="chip-btn" @click="setTimePreset('day')">Dia</button>
          <button type="button" class="chip-btn" @click="setTimePreset('dusk')">Pôr do sol</button>
          <button type="button" class="chip-btn" @click="setTimePreset('night')">Noite</button>
          <button type="button" class="chip-btn" @click="setTimePreset('newyear')">Réveillon</button>
          <button type="button" class="chip-btn" @click="setTimePreset('christmas')">Natal</button>
        </div>
        <div class="row-inline">
          <span class="sub-label">Velocidade</span>
          <div class="pills">
            <button
              v-for="sp in [0, 1, 60, 300, 1200]"
              :key="sp"
              type="button"
              class="mini-btn"
              :class="{ active: currentSpeed === sp }"
              @click="setSpeed(sp)"
            >
              {{ sp }}×
            </button>
          </div>
        </div>
      </section>

      <!-- 3. Clima e Estação -->
      <section class="group">
        <div class="group-head"><span>Clima &amp; Estação</span></div>
        <label class="sr-only" for="sky-debug-climate">Clima</label>
        <select
          id="sky-debug-climate"
          class="select"
          :value="activeClimate"
          @change="apply({ weather: ($event.target as HTMLSelectElement).value || null })"
        >
          <option value="">Sem clima forçado</option>
          <option v-for="c in CLIMATES" :key="c" :value="c">{{ CLIMATE_TITLES[c] }}</option>
        </select>
        <label class="sr-only" for="sky-debug-place">Lugar</label>
        <select id="sky-debug-place" class="select" :value="activePlace" @change="setPlace(($event.target as HTMLSelectElement).value)">
          <option value="">Lugar do app</option>
          <option v-for="p in TEST_PLACES" :key="p.id" :value="p.id">{{ p.city }} ({{ p.lat > 0 ? `${p.lat}° N` : `${-p.lat}° S` }})</option>
        </select>
        <label class="sr-only" for="sky-debug-holiday">Data comemorativa</label>
        <select
          id="sky-debug-holiday"
          class="select"
          :value="overrides.holiday === 'auto' ? '' : overrides.holiday"
          @change="apply({ holiday: ($event.target as HTMLSelectElement).value || null })"
        >
          <option value="">Datas pela data real</option>
          <option v-for="h in HOLIDAY_OVERRIDES" :key="h.id" :value="h.id">{{ h.label }}</option>
        </select>
        <label class="sr-only" for="sky-debug-constellations">Constelações</label>
        <select
          id="sky-debug-constellations"
          class="select"
          :value="overrides.constellations ?? ''"
          @change="apply({ constellations: ($event.target as HTMLSelectElement).value || null })"
        >
          <option value="">Constelações pela opção</option>
          <option value="never">Constelações: nunca</option>
          <option value="sometimes">Constelações: de vez em quando</option>
          <option value="interaction">Constelações: no modo interação</option>
          <option value="always">Constelações: sempre</option>
        </select>
        <div class="grid-3">
          <button type="button" class="chip-btn" @click="setTimePreset('orion')">Órion</button>
          <button type="button" class="chip-btn" @click="setTimePreset('crux')">Cruzeiro do Sul</button>
          <button type="button" class="chip-btn" @click="setTimePreset('scorpius')">Escorpião</button>
        </div>
        <div class="grid-3">
          <button
            type="button"
            class="chip-btn"
            :class="{ active: overrides.eclipse === 'solar' }"
            @click="apply(overrides.eclipse === 'solar' ? { eclipse: null } : { eclipse: 'solar', at: `${todayISO()}T12:00`, moon: null })"
          >
            Eclipse solar
          </button>
          <button
            type="button"
            class="chip-btn"
            :class="{ active: overrides.eclipse === 'lunar' }"
            @click="apply(overrides.eclipse === 'lunar' ? { eclipse: null } : { eclipse: 'lunar', at: `${todayISO()}T23:00`, moon: '180' })"
          >
            Eclipse lunar
          </button>
          <button
            type="button"
            class="chip-btn"
            :class="{ active: overrides.supermoon }"
            @click="apply(overrides.supermoon ? { supermoon: null } : { supermoon: '1', at: `${todayISO()}T23:00`, moon: '180' })"
          >
            Superlua
          </button>
          <button
            type="button"
            class="chip-btn"
            :class="{ active: overrides.iss }"
            @click="apply(overrides.iss ? { iss: null } : { iss: '1', at: `${todayISO()}T19:40` })"
          >
            ISS passando
          </button>
        </div>
        <label class="sr-only" for="sky-debug-shower">Chuva de meteoros</label>
        <select
          id="sky-debug-shower"
          class="select"
          :value="overrides.shower ?? ''"
          @change="apply({ shower: ($event.target as HTMLSelectElement).value || null, at: `${todayISO()}T23:30`, moon: '0' })"
        >
          <option value="">Chuva de meteoros pela data real</option>
          <option v-for="sh in SHOWERS" :key="sh.id" :value="sh.id">Chuva: {{ sh.name.pt }}</option>
        </select>
        <button type="button" class="chip-btn" @click="apply({ at: '2027-02-06T13:21', eclipse: null, moon: null })">
          Eclipse real de 06/02/2027 (78% em São Paulo)
        </button>
        <div class="grid-5">
          <button
            type="button"
            class="chip-btn"
            :class="{ active: activeSeason === '' }"
            @click="apply({ season: null })"
          >
            Auto
          </button>
          <button
            v-for="s in SEASONS"
            :key="s"
            type="button"
            class="chip-btn"
            :class="{ active: activeSeason === s }"
            @click="apply({ season: s })"
          >
            {{ SEASON_LABELS[s] }}
          </button>
        </div>
      </section>

      <!-- 3.5. Fase da Lua -->
      <section class="group" data-section="moon-sim">
        <div class="group-head">
          <span class="moon-head">
            <MoonDisc
              :size="14"
              :illumination="currentMoonIllumination"
              :phase-angle="currentMoonAngle"
              :latitude="-23.5"
              shadow="rgba(13,20,48,0.85)"
            />
            <label for="sky-debug-moon">Lua</label>
          </span>
          <span class="moon-status">
            <strong class="mono">{{ currentMoonLabel }}</strong>
            <button
              v-if="overrides.moonPhase !== null"
              type="button"
              class="clear-x"
              title="Voltar à fase real da data"
              @click="apply({ moon: null })"
            >
              ×
            </button>
          </span>
        </div>
        <input
          id="sky-debug-moon"
          type="range"
          class="slider"
          min="0"
          max="355"
          step="5"
          :value="Math.round(currentMoonAngle / 5) * 5"
          @input="apply({ moon: ($event.target as HTMLInputElement).value })"
        />
        <div class="grid-4">
          <button
            v-for="m in MOON_PRESETS"
            :key="m.angle"
            type="button"
            class="chip-btn"
            :class="{ active: overrides.moonPhase !== null && Math.abs(overrides.moonPhase - m.angle) < 10 }"
            :data-moon="m.angle"
            @click="apply({ moon: String(m.angle) })"
          >
            {{ m.label }}
          </button>
        </div>
      </section>

      <!-- 4. Simular Eventos Raros -->
      <section class="group">
        <div class="group-head">
          <span>Eventos raros</span>
          <button
            type="button"
            class="link-btn"
            :class="{ active: overrides.meteorsOften }"
            @click="apply({ meteors: overrides.meteorsOften ? null : 'often' })"
          >
            {{ overrides.meteorsOften ? 'Auto rápido: ON' : 'Auto rápido' }}
          </button>
        </div>
        <div class="grid-3">
          <button
            v-for="ev in rareEvents"
            :key="ev.id"
            type="button"
            class="chip-btn"
            :data-rare="ev.id"
            @click="emit('triggerRare', ev.id)"
          >
            {{ ev.label }}
          </button>
        </div>
      </section>

      <!-- 5. Informações e Elementos na Tela -->
      <section class="group">
        <div class="group-head">
          <span>Informações na tela</span>
          <button
            type="button"
            class="link-btn"
            data-action="toggle-all-text"
            @click="toggleAllText"
          >
            {{ allTextsHidden ? 'Mostrar textos' : 'Só desenho' }}
          </button>
        </div>
        <div class="grid-3">
          <button type="button" class="chip-btn" :class="{ active: clockOn }" @click="toggleTextPart('clock', clockOn)">Relógio</button>
          <button type="button" class="chip-btn" :class="{ active: dateOn }" @click="toggleTextPart('date', dateOn)">Data</button>
          <button type="button" class="chip-btn" :class="{ active: placeOn }" @click="toggleTextPart('place', placeOn)">Cidade</button>
          <button type="button" class="chip-btn" :class="{ active: infoOn }" @click="toggleTextPart('info', infoOn)">Faixa inf.</button>
          <button
            type="button"
            class="chip-btn"
            :class="{ active: sunPathOn }"
            @click="apply({ sunpath: sunPathOn ? '0' : null })"
          >
            Caminho do sol
          </button>
          <button
            type="button"
            class="chip-btn"
            :class="{ active: analemmaOn }"
            title="O sol nesta hora do relógio, semana a semana no ano: forma o 8"
            @click="apply({ analemma: analemmaOn ? null : '1' })"
          >
            Analema
          </button>
        </div>
      </section>

      <!-- 6. Simulador de Atividade do Mac (CPU, Rede e Agentes nas paisagens conectadas) -->
      <section v-if="macHints" class="group" data-section="mac-sim">
        <div class="group-head">
          <span>Atividade do Mac</span>
        </div>

        <template v-if="macHints.cpu">
          <div class="slider-row">
            <label for="sky-debug-cpu">CPU ({{ macHints.cpu }})</label>
            <strong class="mono">{{ overrides.cpu === null ? 'Auto' : `${Math.round(overrides.cpu)}%` }}</strong>
            <button v-if="overrides.cpu !== null" type="button" class="clear-x" title="Voltar ao automático" @click="apply({ cpu: null })">×</button>
          </div>
          <input
            id="sky-debug-cpu"
            type="range"
            class="slider"
            min="0"
            max="100"
            step="5"
            :value="overrides.cpu ?? 40"
            @input="apply({ cpu: ($event.target as HTMLInputElement).value })"
          />
        </template>

        <template v-if="macHints.traffic">
          <div class="slider-row">
            <label for="sky-debug-traffic">Rede ({{ macHints.traffic }})</label>
            <strong class="mono">{{ overrides.traffic === null ? 'Padrão' : `${Math.round(overrides.traffic * 100)}%` }}</strong>
            <button v-if="overrides.traffic !== null" type="button" class="clear-x" title="Voltar ao padrão" @click="apply({ traffic: null })">×</button>
          </div>
          <input
            id="sky-debug-traffic"
            type="range"
            class="slider"
            min="0"
            max="100"
            step="5"
            :value="Math.round((overrides.traffic ?? 0.25) * 100)"
            @input="apply({ traffic: (Number(($event.target as HTMLInputElement).value) / 100).toFixed(2) })"
          />
        </template>

        <div v-if="macHints.agents" class="row-inline">
          <span class="sub-label">Agentes ({{ macHints.agents }})</span>
          <div class="pills">
            <button
              v-for="ag in AGENT_OPTIONS"
              :key="ag.label"
              type="button"
              class="mini-btn"
              :class="{ active: (overrides.agents ?? '') === ag.value }"
              @click="apply({ agents: ag.value || null })"
            >
              {{ ag.label }}
            </button>
          </div>
        </div>
      </section>

      <footer class="panel-foot">
        <button
          type="button"
          class="reset-btn"
          @click="emit('updateSearch', embedded || activeLandscape === DEFAULT_LANDSCAPE ? '' : `?landscape=${activeLandscape}`)"
        >
          Resetar ajustes da cena
        </button>
      </footer>
    </div>
  </aside>
</template>

<style scoped>
/* Rótulo só para leitores de tela. */
.sr-only { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); white-space: nowrap; }
.debug-root {
  position: fixed;
  top: 14px;
  right: 14px;
  z-index: 60;
  font-family: Inter, -apple-system, BlinkMacSystemFont, sans-serif;
  color: #f3f6ff;
  user-select: none;
}

.debug-root.embedded {
  position: static;
}
.embedded .debug-panel {
  width: auto;
  max-height: none;
  overflow: visible;
  padding: 0;
  border: none;
  border-radius: 0;
  background: none;
  backdrop-filter: none;
  -webkit-backdrop-filter: none;
  box-shadow: none;
}

.debug-toggle {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  padding: 6px 11px;
  border-radius: 999px;
  border: 1px solid rgba(255, 255, 255, 0.18);
  background: rgba(12, 17, 30, 0.52);
  backdrop-filter: blur(14px);
  -webkit-backdrop-filter: blur(14px);
  color: #f3f6ff;
  font-size: 12px;
  font-weight: 500;
  cursor: pointer;
  opacity: 0.62;
  transition: opacity 0.18s ease, background 0.18s ease, transform 0.18s ease;
}
.debug-toggle:hover {
  opacity: 1;
  background: rgba(16, 23, 40, 0.82);
}

.debug-panel {
  width: 306px;
  max-height: calc(100vh - 28px);
  overflow-y: auto;
  padding: 12px;
  border-radius: 14px;
  border: 1px solid rgba(255, 255, 255, 0.16);
  background: rgba(11, 16, 28, 0.76);
  backdrop-filter: blur(20px);
  -webkit-backdrop-filter: blur(20px);
  box-shadow: 0 14px 38px rgba(0, 0, 0, 0.42);
  display: flex;
  flex-direction: column;
  gap: 10px;
}

.panel-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding-bottom: 6px;
  border-bottom: 1px solid rgba(255, 255, 255, 0.1);
}
.panel-title {
  font-size: 12px;
  font-weight: 600;
  letter-spacing: 0.03em;
  opacity: 0.92;
}

.icon-btn {
  display: inline-flex;
  align-items: center;
  gap: 5px;
  padding: 3px 8px;
  border-radius: 7px;
  border: 1px solid rgba(255, 255, 255, 0.14);
  background: rgba(255, 255, 255, 0.07);
  color: #e8eeff;
  font-size: 11px;
  cursor: pointer;
}
.icon-btn:hover {
  background: rgba(255, 255, 255, 0.15);
}

kbd {
  font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
  font-size: 10px;
  padding: 1px 4px;
  border-radius: 4px;
  background: rgba(255, 255, 255, 0.14);
  opacity: 0.85;
}

.group {
  display: flex;
  flex-direction: column;
  gap: 6px;
  padding-bottom: 9px;
  border-bottom: 1px solid rgba(255, 255, 255, 0.08);
}
.group-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  font-size: 11px;
  color: rgba(235, 242, 255, 0.72);
}
.mono {
  font-variant-numeric: tabular-nums;
  color: #ffffff;
  font-weight: 600;
}

.grid-4 {
  display: grid;
  grid-template-columns: repeat(4, 1fr);
  gap: 4px;
}
.grid-3 {
  display: grid;
  grid-template-columns: repeat(3, 1fr);
  gap: 4px;
}
.grid-5 {
  display: grid;
  grid-template-columns: repeat(5, 1fr);
  gap: 3px;
}

.chip-btn,
.mini-btn {
  padding: 5px 4px;
  border-radius: 7px;
  border: 1px solid rgba(255, 255, 255, 0.1);
  background: rgba(255, 255, 255, 0.05);
  color: rgba(240, 245, 255, 0.84);
  font-size: 11px;
  font-weight: 500;
  cursor: pointer;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
  transition: background 0.14s ease, border-color 0.14s ease, color 0.14s ease;
}
.chip-btn:hover,
.mini-btn:hover {
  background: rgba(255, 255, 255, 0.12);
}
.chip-btn.active,
.mini-btn.active {
  background: rgba(100, 210, 255, 0.24);
  border-color: rgba(100, 210, 255, 0.62);
  color: #ffffff;
}

.row-inline {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 6px;
}
.sub-label {
  font-size: 11px;
  opacity: 0.7;
}
.pills {
  display: flex;
  gap: 3px;
}
.mini-btn {
  padding: 3px 6px;
  font-size: 10.5px;
}

.slider-row {
  display: flex;
  align-items: center;
  gap: 6px;
  font-size: 11px;
  color: rgba(235, 242, 255, 0.78);
}
.slider-row span {
  flex: 1;
}
.clear-x {
  padding: 0 5px;
  border-radius: 4px;
  border: 0;
  background: rgba(255, 255, 255, 0.12);
  color: #fff;
  font-size: 11px;
  cursor: pointer;
}
.moon-head {
  display: inline-flex;
  align-items: center;
  gap: 6px;
}
.moon-status {
  display: inline-flex;
  align-items: center;
  gap: 4px;
}

.slider {
  width: 100%;
  height: 4px;
  accent-color: #64d2ff;
  cursor: pointer;
}

.select {
  width: 100%;
  padding: 5px 8px;
  border-radius: 7px;
  border: 1px solid rgba(255, 255, 255, 0.14);
  background: rgba(20, 28, 46, 0.9);
  color: #f3f6ff;
  font-size: 11.5px;
  outline: none;
}

.link-btn {
  padding: 2px 7px;
  border-radius: 6px;
  border: 1px solid rgba(100, 210, 255, 0.35);
  background: rgba(100, 210, 255, 0.13);
  color: #9ee4ff;
  font-size: 10.5px;
  font-weight: 500;
  cursor: pointer;
}
.link-btn:hover,
.link-btn.active {
  background: rgba(100, 210, 255, 0.28);
  border-color: rgba(100, 210, 255, 0.65);
  color: #ffffff;
}

.panel-foot {
  display: flex;
}
.reset-btn {
  width: 100%;
  padding: 5px 8px;
  border-radius: 7px;
  border: 1px solid rgba(255, 255, 255, 0.12);
  background: rgba(255, 255, 255, 0.05);
  color: rgba(240, 245, 255, 0.75);
  font-size: 11px;
  cursor: pointer;
}
.reset-btn:hover {
  background: rgba(255, 255, 255, 0.12);
  color: #ffffff;
}
</style>
