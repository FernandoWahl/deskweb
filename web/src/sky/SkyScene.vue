<script setup lang="ts">
import { currentFormat, fmt } from '../i18n/format'
import { t } from '../i18n/messages'
import { computed, onBeforeUnmount, ref, shallowRef, watch } from 'vue'
import { useDeskweb } from '../deskweb/useDeskweb'
import { analemmaPositions, computeSky, phaseName, sunDayPath, sunPositionAt, type Location } from './astro'
import { arcFor } from './geometry'
import StarrySky from './StarrySky.vue'
import { limitingMagnitude, milkyWayStrength, projectPlanets, projectStars, showConstellations, starArc, type ConstellationMode } from './starfield'
import {
  eclipseDarkness,
  eclipsedSunAltitude,
  isSupermoon,
  lunarEclipseAt,
  moonDistanceKm,
  moonScale,
  solarEclipseAt,
  type LunarEclipse,
  type SolarEclipse,
} from './eclipses'
import { SHOWERS, showerSky } from './showers'
import IssPass, { type IssWhere } from './IssPass.vue'
import { forcedMoonTime, moonPlacement, sunPlacement, tracePath, tracePoints } from './skypath'
import { blendFor, resolveColors } from './scene'
import { contextNote, formatClock, formatDate, momentLabel } from './text'
import MoonDisc from './MoonDisc.vue'
import { useScenePace } from './pace'
import { moonVisibility, moonlightLevel, moonlit } from './moonlight'
import ShootingStars from './ShootingStars.vue'
import SkyLandscape, { type Reflection, type StarGlint } from './SkyLandscape.vue'
import { BOX, DEFAULT_LANDSCAPE, LAKE_SHORE, SEA_HORIZON, silhouettes, type Landscape } from './landscapes'
import { createClock, isSimulated, type Simulation } from './clock'
import { moonIlluminationForAngle, type RareEventTrigger } from './debug'
import { mixHex } from './scene'
import LandLife from './LandLife.vue'
import SkyLife from './SkyLife.vue'
import { festiveFor, inBrazil, type HolidayOverride } from './holidays'
import SkyWeather from './SkyWeather.vue'
import ValleyMist from './ValleyMist.vue'
import { valleyMist } from './mist'
import { gustyWind, useGust } from './gust'
import DunesLife from './DunesLife.vue'
import SeaLife from './SeaLife.vue'
import ForestLife from './ForestLife.vue'
import LakeLife from './LakeLife.vue'
import FieldLife from './FieldLife.vue'
import StationLife from './StationLife.vue'
import GlacierLife from './GlacierLife.vue'
import AuroraSky from './AuroraSky.vue'
import { auroraIntensity, auroraVisibility, useAurora } from './aurora'
import DesertSky from './DesertSky.vue'
import { desertCover, desertSky, desertWeather } from './desert'
import { FIREFLIES_BY_SEASON, agentActivity, momentsFor, networkTrafficLevel, seasonFor, type CityAgentState, type Season } from './life'
import { classifyWeather, weatherSummary } from './weather'
import ForecastTimeline from './ForecastTimeline.vue'
import { snapshotAt, timelineDays, timelineHours } from './forecast'
import type { WeatherSnapshot } from '../deskweb/types'

const props = withDefaults(
  defineProps<{
    location: Location
    simulation: Simulation
    /** Faixa inferior com nascer, pôr, lua e nota. */
    info?: boolean
    /** Distância da faixa até a borda inferior (px). */
    infoBottom?: number
    /** Etiqueta de tela e mesa; null esconde. */
    contextLabel?: string | null
    /** Hora, data e cidade no alto. */
    showClock?: boolean
    showDate?: boolean
    showPlace?: boolean
    /** Estrelas cadentes frequentes, para testar o efeito. */
    meteorsOften?: boolean
    /** Paisagem do rodapé: montanhas, mar, cidade... */
    landscape?: Landscape
    /** Pontilhado do caminho do sol. */
    sunPath?: boolean
    /** Debug: o 8 do sol nesta hora do relógio ao longo do ano. */
    analemma?: boolean
    /** Tempo atual; `forced` quando veio de `?weather=`. */
    weather?: { snapshot: WeatherSnapshot; forced: boolean } | null
    weatherEffects?: boolean
    weatherInfo?: boolean
    /** Estação forçada (`?season=`); senão, pela data e latitude. */
    season?: Season | null
    /** Overrides do modo debug (CPU, tráfego, agentes e chamada manual do trem). */
    cpuOverride?: number | null
    trafficOverride?: number | null
    agentsOverride?: CityAgentState | null
    moonPhaseOverride?: number | null
    rareEvent?: RareEventTrigger | null
    /** Datas comemorativas (Natal, Réveillon...): opção do papel de parede, ligada por padrão. */
    holidays?: boolean
    /** Debug da Cena (`?holiday=`): força uma data ou nenhuma. */
    holidayOverride?: HolidayOverride | null
    /** No modo interação, troca a nota do rodapé por um botão que abre a régua da previsão de 7 dias. */
    forecastTimeline?: boolean
    /** Linhas e nomes das constelações: nunca, só no modo interação (padrão) ou sempre. */
    constellations?: ConstellationMode
    /** Debug da Cena: eclipse total agora, chuva de meteoros no pico e superlua. */
    eclipseOverride?: 'solar' | 'lunar' | null
    showerOverride?: string | null
    supermoonOverride?: boolean
    /** Debug da Cena: passagem de mentira da ISS. */
    issDemo?: boolean
  }>(),
  {
    info: true,
    infoBottom: 90,
    contextLabel: null,
    showClock: true,
    showDate: true,
    showPlace: true,
    meteorsOften: false,
    landscape: DEFAULT_LANDSCAPE,
    sunPath: true,
    analemma: false,
    weather: null,
    weatherEffects: true,
    weatherInfo: true,
    season: null,
    cpuOverride: null,
    trafficOverride: null,
    agentsOverride: null,
    moonPhaseOverride: null,
    rareEvent: null,
    holidays: true,
    holidayOverride: null,
    forecastTimeline: false,
    constellations: 'interaction',
    eclipseOverride: null,
    showerOverride: null,
    supermoonOverride: false,
    issDemo: false,
  },
)

/** Recálculo do céu: o sol anda ~0,25° por minuto, então 10 s já fica contínuo. */
const SKY_INTERVAL = 10_000

let clock = createClock(props.simulation)
const now = ref(clock())
const sky = shallowRef(computeSky(now.value, props.location))
/** Instante do último cálculo do céu: as estrelas andam junto com o sol e a lua. */
const skyTime = shallowRef(now.value)
function refreshSky() {
  skyTime.value = sceneTime()
  sky.value = computeSky(skyTime.value, props.location)
}
const size = ref({ width: window.innerWidth, height: window.innerHeight })

const sceneEl = ref<HTMLElement | null>(null)
useScenePace(sceneEl)

let lastSky = Date.now()
let timer = 0
function startTimer() {
  window.clearInterval(timer)
  const fast = props.simulation.speed > 1
  timer = window.setInterval(() => {
    now.value = clock()
    if (fast || Date.now() - lastSky >= SKY_INTERVAL) {
      refreshSky()
      lastSky = Date.now()
    }
  }, fast ? 200 : 1000)
}
startTimer()

// Simulação trocada no menu de debug ou cidade trocada nos Ajustes: recalcula na hora, sem recarregar.
// Fontes separadas: os papéis de parede mandam `{ start: null, speed: 1 }` novo a cada render, e uma lista nova
// a cada leitura contaria como mudança (refazia o relógio a cada métrica do Mac).
watch(
  [() => props.simulation.start?.getTime() ?? null, () => props.simulation.speed],
  () => {
    clock = createClock(props.simulation)
    now.value = clock()
    refreshSky()
    lastSky = Date.now()
    startTimer()
  },
)
watch(
  [() => props.location.lat, () => props.location.lon],
  () => {
    refreshSky()
    lastSky = Date.now()
  },
)
const onResize = () => (size.value = { width: window.innerWidth, height: window.innerHeight })
window.addEventListener('resize', onResize)

onBeforeUnmount(() => {
  window.clearInterval(timer)
  window.removeEventListener('resize', onResize)
})

const { context, system } = useDeskweb()
/** Música ou vídeo tocando no Mac (Ajustes › Monitoramento › Tocando agora): notas saem das casas e dos prédios. */
const music = computed(() => context.value?.nowPlaying?.playing === true)

// ——— Previsão na régua (só onde o papel de parede pede, e só no modo interação) ———
const forecastHours = computed(() =>
  props.forecastTimeline && props.weather && !props.weather.forced ? timelineHours(props.weather.snapshot) : [],
)
const forecastDays = computed(() => timelineDays(forecastHours.value, props.weather?.snapshot.daily))
const canForecast = computed(() => context.value?.interactive === true && props.info && forecastHours.value.length > 1)
const timelineOpen = ref(false)
/** Hora escolhida na régua; 0 é a hora em curso, que vale como "agora". */
const forecastIndex = ref(0)
const previewHour = computed(() =>
  timelineOpen.value && forecastIndex.value > 0 ? (forecastHours.value[forecastIndex.value] ?? null) : null,
)
/** Hora que a cena desenha: a escolhida na régua ou a do relógio. */
function sceneTime(): Date {
  return previewHour.value?.date ?? now.value
}
function toggleTimeline() {
  timelineOpen.value = !timelineOpen.value
  if (!timelineOpen.value) forecastIndex.value = 0
}
/** Com a régua aberta, os widgets somem (WidgetLayer.vue): a cena fica livre. A camada deles é outra, por isso a classe. */
const showWidgets = (shown: boolean) => document.documentElement.classList.toggle('deskweb-forecast-open', !shown)
watch(timelineOpen, (open) => showWidgets(!open))
onBeforeUnmount(() => showWidgets(true))
// Saiu do modo interação (ou a previsão sumiu): fecha a régua e a cena volta para agora.
watch(canForecast, (ok) => {
  if (!ok) {
    timelineOpen.value = false
    forecastIndex.value = 0
  }
})
watch(
  () => previewHour.value?.time ?? null,
  () => {
    refreshSky()
    lastSky = Date.now()
  },
)
const paused = computed(() => system.value.power?.lowPowerMode === true)
/** Em reunião com "Menos movimento": sem raios, rajadas, estrelas cadentes e OVNI, e o vento vira brisa. */
const calm = computed(() => context.value?.calm === true)
const trainSignal = ref(0)
const bulletSignal = ref(0)
const metroSignal = ref(0)
const freightSignal = ref(0)
/** Cliques na casa do Campo (cada um avança as luzes: automático, todas acesas, apagadas). */
const fieldHouseSignal = ref(0)

/**
 * Eclipse solar visto daqui: só procura com o sol acima do horizonte e a lua nova (a busca são duas
 * posições topocêntricas). O céu escurece pela fração coberta.
 */
const solarEclipse = computed<SolarEclipse | null>(() => {
  if (props.eclipseOverride === 'solar') return { coverage: 1, moonRadius: 1.04, right: 0.06, up: -0.04 }
  const a = sky.value.moonPhaseAngle
  if (sky.value.sunAltitude < -1 || (a > 4 && a < 356)) return null
  return solarEclipseAt(skyTime.value, props.location)
})
const eclipseDark = computed(() => eclipseDarkness(solarEclipse.value?.coverage ?? 0))
const blend = computed(() => blendFor(eclipsedSunAltitude(sky.value.sunAltitude, eclipseDark.value), sky.value.morning))
/** Eclipse lunar agora (lua avermelhada). */
const lunarEclipse = computed<LunarEclipse | null>(() =>
  props.eclipseOverride === 'lunar' ? { red: 1, dim: 0.72, kind: 'total' } : lunarEclipseAt(skyTime.value),
)
/** Distância real da lua: o disco cresce perto do perigeu (superlua). */
const moonDistance = computed(() => (props.supermoonOverride ? 356_500 : moonDistanceKm(skyTime.value)))
const supermoon = computed(() => isSupermoon(props.supermoonOverride ? 1 : moonIllumination.value, moonDistance.value))
/** Chuva de meteoros com o radiante na tela (forçada pelo Debug: no pico, radiante no alto). */
const shower = computed(() => {
  if (props.showerOverride) {
    const s = SHOWERS.find((x) => x.id === props.showerOverride)
    if (s) return { activity: { shower: s, level: 1, peak: true }, rate: 6, radiant: { x: size.value.width * 0.62, y: size.value.height * 0.12 }, radiantAltitude: 70 }
  }
  return showerSky(skyTime.value, props.location, starArc(arc.value))
})
const colors = computed(() => resolveColors(blend.value))
const arc = computed(() => arcFor(size.value.width, size.value.height))
const moonPhaseAngle = computed(() => props.moonPhaseOverride ?? sky.value.moonPhaseAngle)
const moonIllumination = computed(() =>
  props.moonPhaseOverride != null ? moonIlluminationForAngle(props.moonPhaseOverride) : sky.value.moonIllumination,
)
// Sol no caminho real (altura e direção de verdade); esmaece se passa baixo atrás de quem olha (sol da meia-noite).
const sunPlace = computed(() => sunPlacement(sky.value, props.location.lat, arc.value))
const sunPoint = computed(() => sunPlace.value.point)
/** Caminho pontilhado: o do dia de hoje, calculado uma vez por dia (ou ao trocar de lugar ou de tamanho). */
const dayKey = computed(() => now.value.toDateString())
const sunTrail = computed(() => {
  void dayKey.value
  return tracePath(sunDayPath(now.value, props.location), props.location.lat, arc.value)
})
/** Analema (debug): o sol nesta hora do relógio, semana a semana no ano; recalcula a cada minuto. */
const analemmaKey = computed(() => (props.analemma ? `${now.value.getFullYear()} ${now.value.getHours()}:${now.value.getMinutes()}` : ''))
const analemmaDots = computed(() => {
  if (!analemmaKey.value) return []
  return tracePoints(analemmaPositions(now.value, props.location), props.location.lat, arc.value)
})
// Lua no caminho real (altura e direção de verdade). Com a fase forçada no debug e a lua abaixo do
// horizonte, ela fica num ponto fixo (40° de altura, um pouco à direita) para continuar visível.
// Com a fase forçada no debug, a lua anda como uma lua daquela fase andaria (atrasada em relação ao sol).
const moonSky = computed(() =>
  props.moonPhaseOverride == null
    ? sky.value
    : { ...sky.value, moon: sunPositionAt(forcedMoonTime(now.value, props.moonPhaseOverride), props.location) },
)
const moonPlace = computed(() => moonPlacement(moonSky.value, props.location.lat, arc.value))
const moonPoint = computed(() => moonPlace.value.point)
/** Estrelas cadentes só com a noite fechada (estrelas no brilho máximo). */
// Lua: com o brilho todo à noite (halo, reflexo); de dia, se estiver no céu, pálida e sem o lado escuro.
const moonSeen = computed(() => moonVisibility(sky.value.sunAltitude, moonIllumination.value))
const moonOpacity = computed(() => moonSeen.value.night * veil.value * moonPlace.value.visible)
const moonDiscOpacity = computed(() => moonSeen.value.disc * veil.value * moonPlace.value.visible)
/** Luar (0 a 1): lua cheia no alto clareia a paisagem e abre o caminho de luz na água. */
/** Estrela mais fraca que aparece e força da Via Láctea: paisagem (poluição luminosa), luar e crepúsculo. */
const starLimit = computed(() => limitingMagnitude(props.landscape, moonLight.value, colors.value.stars))
const milkyWay = computed(() => milkyWayStrength(props.landscape, moonLight.value, colors.value.stars))
const constellationLines = computed(() => showConstellations(props.constellations, context.value?.interactive === true))
/**
 * Estrelas e planetas mais brilhantes refletidos na água do Mar e do Lago: um traço curto abaixo da linha
 * d'água, mais perto da margem quanto mais baixo o astro. O vento quebra o reflexo.
 */
const starGlints = computed<StarGlint[]>(() => {
  const water = props.landscape === 'sea' ? SEA_HORIZON : props.landscape === 'lake' ? LAKE_SHORE : null
  const vis = colors.value.stars * (1 - cloudCover.value) * (1 - 0.7 * wind.value)
  if (water === null || vis < 0.05) return []
  const sArc = starArc(arc.value)
  const points = [
    ...projectStars(skyTime.value, props.location, sArc, Math.min(starLimit.value, 2.3)),
    ...projectPlanets(skyTime.value, props.location, sArc, starLimit.value),
  ]
  const { width, height } = size.value
  const waterY = height - BOX.height + water
  return points.flatMap((p) => {
    const y = water + 5 + (waterY - p.y) * 0.3
    if (p.y >= waterY || y > BOX.height - 10) return []
    return [{ x: (p.x * BOX.width) / width, y, w: p.r * 3, opacity: p.alpha * vis * 0.55, color: p.color }]
  })
})
// No eclipse lunar a lua entra na sombra da Terra: o luar quase some.
const moonLight = computed(
  () =>
    moonlightLevel(moonOpacity.value, moonIllumination.value, moonSky.value.moon.altitude) *
    (1 - Math.min(1, (lunarEclipse.value?.dim ?? 0) * 1.3)),
)

// ——— Clima ———
const weatherScene = computed(() => {
  if (!props.weather) return null
  const preview = previewHour.value
  const snapshot = preview ? snapshotAt(props.weather.snapshot, preview) : props.weather.snapshot
  const hour = (preview?.date ?? now.value).getHours()
  return classifyWeather(snapshot, { sunAltitude: sky.value.sunAltitude, hour }, props.weather.forced)
})
/** Efeitos na cena: só com o clima e a opção ligados. */
const effects = computed(() => {
  const scene = props.weatherEffects ? weatherScene.value : null
  if (!scene || !calm.value) return scene
  return { ...scene, wind: Math.min(scene.wind, 0.2), strongWind: false, lightning: false }
})
// No deserto não chove nem fica nublado: o clima vira poeira, virga, tempestade de areia, miragem...
const dunes = computed(() => props.landscape === 'dunes')
/** Paisagens sem árvores: nelas o vento não traz folhas. */
const LEAFLESS: readonly Landscape[] = ['sea', 'dunes', 'glacier']
const desert = computed(() =>
  dunes.value
    ? desertWeather(effects.value, {
        hour: now.value.getHours(),
        day: sky.value.sunAltitude > 0,
        cpu: cpu.value,
        rainRecently: !!effects.value && !!props.weather?.snapshot.rainRecently,
      })
    : null,
)
/** O que o SkyWeather desenha: no deserto, sem nuvens, chuva, neve nem neblina. */
const skyEffects = computed(() => (effects.value && dunes.value ? desertSky(effects.value) : effects.value))
const cloudCover = computed(() => (desert.value ? desertCover(desert.value) : (effects.value?.clouds ?? 0)))
/** Quanto do sol, da lua e das estrelas passa pelas nuvens. */
const veil = computed(() => 1 - cloudCover.value * 0.85)
const night = computed(() => colors.value.stars > 0.9 && cloudCover.value < 0.5)
const nightLevel = computed(() => colors.value.stars)
const wet = computed(() => !dunes.value && !!effects.value && (effects.value.rain > 0 || effects.value.snow > 0))
/** Choveu há pouco (o tempo diz) e não está chovendo nem nevando agora. */
const afterRain = computed(() => !dunes.value && !!effects.value && !!props.weather?.snapshot.rainRecently && effects.value.rain === 0 && effects.value.snow === 0)
/** Paisagens com vale onde a neblina da manhã deita. */
const MISTY: readonly Landscape[] = ['mountains', 'hills', 'forest', 'lake', 'field']
const mist = computed(() =>
  MISTY.includes(props.landscape)
    ? mistForced.value
      ? 0.85
      : valleyMist(
        effects.value,
        {
          sunAltitude: sky.value.sunAltitude,
          morning: sky.value.morning,
          date: now.value,
          season: season.value,
          rainRecently: !!props.weather?.snapshot.rainRecently,
        },
        props.meteorsOften,
      )
    : 0,
)
/** Chão molhado: brilho e poças chovendo e um tempo depois da chuva. Neve e geada cobrem o chão. */
const wetness = computed(() => {
  if (dunes.value || !effects.value || groundCover.value) return 0
  return effects.value.rain > 0 ? 1 : afterRain.value ? 0.6 : 0
})
const groundCover = computed(() => {
  if (desert.value) return desert.value.frost ? 'frost' : null
  return effects.value?.snow ? 'snow' : effects.value?.frost ? 'frost' : null
})
/** Céu carregado escurece a paisagem (de dia; à noite ela já é escura); o luar clareia de noite. */
const landColors = computed(() => moonlit(baseLandColors.value, moonLight.value))
const baseLandColors = computed(() => {
  if (desert.value) return desertLand(colors.value.mountains, desert.value)
  const dim = (effects.value?.overcast ?? 0) * 0.35 * (1 - nightLevel.value)
  const base = dim > 0 ? (colors.value.mountains.map((c) => mixHex(c, '#4b525e', dim)) as [string, string, string]) : colors.value.mountains
  if (props.landscape === 'forest') return forestLand(base)
  if (props.landscape === 'field') return fieldLand(base)
  if (props.landscape === 'glacier') return glacierLand(base)
  return base
})
const FOREST_TINTS: Record<Season, readonly [string, string, string]> = {
  spring: ['#3d6e55', '#2a533e', '#1a3829'],
  summer: ['#33634a', '#214835', '#153023'],
  autumn: ['#526143', '#3b4a32', '#232e20'],
  winter: ['#466270', '#314957', '#1f313d'],
}
/** Floresta: dá profundidade verde-pinheiro às 3 camadas de dia, variando com a estação do ano. */
function forestLand(base: readonly [string, string, string]): [string, string, string] {
  const day = 1 - nightLevel.value * 0.72
  const tints = FOREST_TINTS[season.value]
  return base.map((c, i) => mixHex(c, tints[i]!, [0.56, 0.62, 0.58][i]! * day)) as [string, string, string]
}
const FIELD_TINTS: Record<Season, readonly [string, string, string]> = {
  spring: ['#6ea161', '#4d8247', '#2f5932'],
  summer: ['#7da354', '#58823c', '#365928'],
  autumn: ['#c29c52', '#9c7436', '#5e4422'],
  winter: ['#8fa7ba', '#6b8294', '#3b4f5e'],
}
/** Campo: pradaria verde na primavera/verão, dourada no outono e gélida no inverno. */
function fieldLand(base: readonly [string, string, string]): [string, string, string] {
  const day = 1 - nightLevel.value * 0.74
  const tints = FIELD_TINTS[season.value]
  return base.map((c, i) => mixHex(c, tints[i]!, [0.58, 0.64, 0.56][i]! * day)) as [string, string, string]
}
/** Glaciar: picos quase brancos, gelo azul no meio e gelo marinho escuro na frente (onde fica o texto). */
const GLACIER_TINTS = ['#e3edf6', '#a3c6e0', '#2d475e'] as const
function glacierLand(base: readonly [string, string, string]): [string, string, string] {
  const day = 1 - nightLevel.value * 0.72
  return base.map((c, i) => mixHex(c, GLACIER_TINTS[i]!, [0.66, 0.6, 0.52][i]! * day)) as [string, string, string]
}
const SAND = ['#e6b46e', '#cf9655', '#7a5634']
/** Deserto: a poeira deixa a areia ocre, a tempestade alaranjada e a umidade mais escura. */
function desertLand(base: readonly [string, string, string], d: NonNullable<typeof desert.value>): [string, string, string] {
  const day = 1 - nightLevel.value
  return base.map((c, i) => {
    // De dia a areia puxa para o ocre (menos na camada da frente, onde fica o texto).
    let out = mixHex(c, SAND[i]!, [0.62, 0.55, 0.34][i]! * day)
    out = mixHex(out, '#b88d5a', d.dust * 0.25 * day)
    if (d.sandstorm) out = mixHex(out, '#9a5a32', 0.35)
    return mixHex(out, '#4e3a28', d.wetSand * 0.35 * (1 - nightLevel.value * 0.5))
  }) as [string, string, string]
}
const weatherText = computed(() => (props.weatherInfo && weatherScene.value ? weatherSummary(weatherScene.value) : null))

// ——— Vida nos biomas ———
const season = computed(() => props.season ?? seasonFor(now.value, props.location.lat))
const moments = computed(() => momentsFor(sky.value.sunAltitude, sky.value.morning))
/** Festa junina só em lugar do Brasil. */
const brazil = computed(() => inBrazil(props.location.lat, props.location.lon))
const festive = computed(() => festiveFor(now.value, props.holidays, props.holidayOverride ?? 'auto', brazil.value))
const newYear = computed(() => festive.value.newYear)
/** Sem clima, uma brisa leve balança o capim e gira o moinho. */
const wind = computed(() => effects.value?.wind ?? 0.15)
/** Rajada: uma para a cena toda (chuva, folhas, capim, árvores e moinho juntos). */
// Efeitos pedidos pelo Debug da Cena (rajada, raio, neblina), em qualquer paisagem e tempo.
const gustSignal = ref(0)
const flashSignal = ref(0)
const mistForced = ref(false)
let mistTimer: number | undefined
watch(
  () => props.rareEvent,
  (event) => {
    if (event?.kind === 'gust') gustSignal.value++
    else if (event?.kind === 'lightning') flashSignal.value++
    else if (event?.kind === 'mist') {
      mistForced.value = true
      window.clearTimeout(mistTimer)
      mistTimer = window.setTimeout(() => (mistForced.value = false), 90_000)
    }
  },
)
onBeforeUnmount(() => window.clearTimeout(mistTimer))
const gust = useGust(
  () => !paused.value && !!effects.value && gustyWind(effects.value),
  () => wind.value,
  () => props.meteorsOften,
  () => gustSignal.value,
)
const cpu = computed(() => props.cpuOverride ?? system.value.cpu?.usage ?? null)
const traffic = computed(() => {
  if (props.trafficOverride !== null && props.trafficOverride !== undefined) return props.trafficOverride
  const net = system.value.network
  return net ? networkTrafficLevel(net.download + net.upload) : 0.25
})
const agentState = computed<CityAgentState>(() => props.agentsOverride ?? agentActivity(context.value?.agents))
/** Sol na caixa da paisagem (0 a 1440), para a sombra nas faces das dunas. */
const sunX = computed(() => (sunPoint.value && sky.value.sunAltitude > -2 ? (sunPoint.value.x / Math.max(1, size.value.width)) * 1440 : null))
const layers = computed(() => silhouettes(props.landscape))
const sunForWeather = computed(() => (sunPoint.value ? { x: sunPoint.value.x, y: sunPoint.value.y, altitude: sky.value.sunAltitude } : null))
const lifeProps = computed(() => ({
  music: music.value && !paused.value,
  festive: festive.value,
  landscape: props.landscape,
  layers: layers.value,
  colors: landColors.value,
  night: nightLevel.value,
  moments: moments.value,
  season: season.value,
  wind: wind.value,
  gust: gust.value,
  snowy: groundCover.value === 'snow',
  width: size.value.width,
  paused: paused.value,
  often: props.meteorsOften,
  traffic: traffic.value,
  agentState: agentState.value,
  trainSignal: trainSignal.value,
  rareEvent: props.rareEvent,
  hour: now.value.getHours(),
  cloudCover: cloudCover.value,
  cpu: cpu.value,
  puddles: !!effects.value && (effects.value.rain > 0 || effects.value.rainbow || afterRain.value),
}))
const dunesProps = computed(() => ({
  music: music.value && !paused.value,
  festive: festive.value,
  layers: layers.value,
  colors: landColors.value,
  night: nightLevel.value,
  moments: moments.value,
  wind: wind.value,
  gust: gust.value,
  width: size.value.width,
  paused: paused.value,
  often: props.meteorsOften,
  hour: now.value.getHours(),
  cpu: cpu.value,
  agentState: agentState.value,
  rareEvent: props.rareEvent,
  desert: desert.value!,
  sunX: sunX.value,
}))
const seaProps = computed(() => ({
  music: music.value && !paused.value,
  festive: festive.value,
  colors: landColors.value,
  night: nightLevel.value,
  moments: moments.value,
  season: season.value,
  wind: wind.value,
  snowy: groundCover.value === 'snow',
  fog: effects.value?.fog ?? 0,
  storm: effects.value?.climate === 'storm',
  width: size.value.width,
  paused: paused.value,
  often: props.meteorsOften,
  cpu: cpu.value,
  traffic: traffic.value,
  agentState: agentState.value,
  rareEvent: props.rareEvent,
}))
const forestProps = computed(() => ({
  music: music.value && !paused.value,
  festive: festive.value,
  colors: landColors.value,
  night: nightLevel.value,
  moments: moments.value,
  season: season.value,
  wind: wind.value,
  gust: gust.value,
  snowy: groundCover.value === 'snow',
  fog: effects.value?.fog ?? 0,
  cloudCover: cloudCover.value,
  puddles: !!effects.value && (effects.value.rain > 0 || effects.value.rainbow || afterRain.value),
  sunX: sunX.value,
  width: size.value.width,
  paused: paused.value,
  often: props.meteorsOften,
  cpu: cpu.value,
  traffic: traffic.value,
  agentState: agentState.value,
  rareEvent: props.rareEvent,
}))
const lakeProps = computed(() => ({
  music: music.value && !paused.value,
  festive: festive.value,
  colors: landColors.value,
  night: nightLevel.value,
  moments: moments.value,
  season: season.value,
  wind: wind.value,
  gust: gust.value,
  snowy: groundCover.value === 'snow',
  fog: effects.value?.fog ?? 0,
  width: size.value.width,
  paused: paused.value,
  often: props.meteorsOften,
  cpu: cpu.value,
  traffic: traffic.value,
  agentState: agentState.value,
  rareEvent: props.rareEvent,
}))
const fieldProps = computed(() => ({
  music: music.value && !paused.value,
  festive: festive.value,
  colors: landColors.value,
  night: nightLevel.value,
  moments: moments.value,
  season: season.value,
  wind: wind.value,
  gust: gust.value,
  snowy: groundCover.value === 'snow',
  width: size.value.width,
  paused: paused.value,
  often: props.meteorsOften,
  cpu: cpu.value,
  traffic: traffic.value,
  agentState: agentState.value,
  rareEvent: props.rareEvent,
  hour: now.value.getHours(),
  houseSignal: fieldHouseSignal.value,
}))
// Aurora boreal (só no Glaciar): rara, com a noite fechada; o menu de debug chama uma na hora.
const aurora = useAurora({
  active: () => props.landscape === 'glacier' && nightLevel.value > 0.7 && cloudCover.value < 0.5 && !paused.value,
  often: () => props.meteorsOften,
  season: () => season.value,
  rareEvent: () => props.rareEvent,
})
const auroraLevel = computed(() =>
  props.landscape === 'glacier' && aurora.value.on
    ? auroraVisibility(nightLevel.value, cloudCover.value, aurora.value.forced) * auroraIntensity(traffic.value)
    : 0,
)
const glacierProps = computed(() => ({
  music: music.value && !paused.value,
  festive: festive.value,
  colors: landColors.value,
  night: nightLevel.value,
  moments: moments.value,
  season: season.value,
  wind: wind.value,
  snowy: groundCover.value === 'snow',
  width: size.value.width,
  paused: paused.value,
  often: props.meteorsOften,
  cpu: cpu.value,
  traffic: traffic.value,
  agentState: agentState.value,
  aurora: auroraLevel.value,
  rareEvent: props.rareEvent,
}))
const stationProps = computed(() => ({
  music: music.value && !paused.value,
  festive: festive.value,
  colors: landColors.value,
  night: nightLevel.value,
  moments: moments.value,
  season: season.value,
  wind: wind.value,
  snowy: groundCover.value === 'snow',
  width: size.value.width,
  paused: paused.value,
  often: props.meteorsOften,
  cpu: cpu.value,
  traffic: traffic.value,
  agentState: agentState.value,
  rareEvent: props.rareEvent,
  bulletSignal: bulletSignal.value,
  metroSignal: metroSignal.value,
  freightSignal: freightSignal.value,
}))

/** Quem brilha na água (mar e lago): o sol acima do horizonte; senão, a lua. */
const reflection = computed<Reflection | null>(() => {
  const w = size.value.width
  if (sunPoint.value && sky.value.sunAltitude > -1) {
    return { x: sunPoint.value.x / w, color: colors.value.sun, strength: 0.6 * veil.value }
  }
  if (moonPoint.value && moonOpacity.value > 0) {
    const light = Math.max(0.2, moonIllumination.value)
    // Lua cheia no alto: o caminho de luz fica forte; lua fina ou baixa, só um rastro fraco.
    return { x: moonPoint.value.x / w, color: '#dfe6ff', strength: (0.45 + 0.45 * moonLight.value) * light * moonOpacity.value, moon: true }
  }
  return null
})

const time = computed(() => fmt().timeParts(now.value))
const date = computed(() => formatDate(now.value))
const simLabel = computed(() =>
  isSimulated(props.simulation)
    ? props.simulation.speed === 0
      ? t('simulação')
      : t('simulação {speed}×', { speed: props.simulation.speed })
    : '',
)
const place = computed(() =>
  [props.location.city, momentLabel(sky.value, now.value), simLabel.value].filter(Boolean).join(' · '),
)
/** A ISS está cruzando o céu agora (o IssPass avisa): na tela ou o lado para onde olhar. */
const issPassing = ref<IssWhere>(null)
const ISS_NOTES: Record<Exclude<IssWhere, null>, string> = {
  screen: 'ISS passando agora',
  north: 'ISS passando agora · olhe para o norte',
  east: 'ISS passando agora · olhe para o leste',
  south: 'ISS passando agora · olhe para o sul',
  west: 'ISS passando agora · olhe para o oeste',
}
/** Eventos do céu têm a vez na nota do rodapé: eclipse acontecendo, ISS passando e pico de chuva de meteoros. */
const eventNote = computed(() => {
  if (issPassing.value) return t(ISS_NOTES[issPassing.value])
  const solar = solarEclipse.value
  if (solar && solar.coverage > 0.005) return t('Eclipse solar · {pct}% do sol coberto', { pct: Math.round(solar.coverage * 100) })
  const lunar = lunarEclipse.value
  if (lunar && lunar.kind !== 'penumbral' && moonDiscOpacity.value > 0) {
    return t(lunar.kind === 'total' ? 'Eclipse lunar total' : 'Eclipse lunar parcial')
  }
  const s = shower.value
  if (s?.activity.peak && colors.value.stars > 0.5) {
    return t('Chuva de meteoros: {name}', { name: showerName(s.activity.shower.name) })
  }
  return null
})
function showerName(name: { pt: string; en: string; es: string }): string {
  const lang = currentFormat.value.language.slice(0, 2)
  return lang === 'en' ? name.en : lang === 'es' ? name.es : name.pt
}
const note = computed(() => eventNote.value ?? contextNote(sky.value, now.value))
const moonText = computed(
  () =>
    `${t(phaseName(moonPhaseAngle.value))} · ${Math.round(moonIllumination.value * 100)}%${supermoon.value ? ` · ${t('Superlua')}` : ''}`,
)

const at = (p: { x: number; y: number }) => ({ left: `${p.x}px`, top: `${p.y}px` })
</script>

<template>
  <div ref="sceneEl" class="scene">
    <div class="layer" :style="{ background: blend.base.sky }" />
    <div class="layer" :style="{ background: blend.top.sky, opacity: blend.weight }" />

    <!-- De dia (ou com o céu fechado) as estrelas nem são montadas: eram ~110 animações rodando invisíveis. -->
    <div
      v-if="colors.stars * (1 - cloudCover) > 0.005"
      class="layer"
      :class="{ desert: landscape === 'dunes' }"
      aria-hidden="true"
      :style="{ opacity: colors.stars * (1 - cloudCover) }"
    >
      <StarrySky
        :time="skyTime"
        :location="location"
        :arc="arc"
        :width="size.width"
        :height="size.height"
        :limit="starLimit"
        :milky-way="milkyWay"
        :lines="constellationLines"
        :occasional="constellations === 'sometimes'"
        :paused="paused"
      />
    </div>

    <IssPass
      :elements="context?.iss ?? null"
      :now="sceneTime"
      :location="location"
      :arc="arc"
      :sun-altitude="sky.sunAltitude"
      :demo="issDemo"
      :label="context?.interactive === true"
      :paused="paused"
      :veil="1 - cloudCover"
      @visible="issPassing = $event"
    />

    <ShootingStars
      :active="night"
      :paused="paused || calm"
      :width="size.width"
      :height="size.height"
      :often="meteorsOften"
      :rare-event="rareEvent"
      :shower="shower ? { rate: shower.rate, radiant: shower.radiant } : null"
    />

    <svg v-if="sunPath || analemma" class="layer" aria-hidden="true" :width="size.width" :height="size.height" :viewBox="`0 0 ${size.width} ${size.height}`">
      <circle v-for="(p, i) in analemmaDots" :key="i" :cx="p.x" :cy="p.y" r="3" fill="#ffd27a" fill-opacity="0.7" />
      <path
        v-if="sunPath"
        :d="sunTrail"
        fill="none"
        stroke="#ffffff"
        stroke-opacity="0.18"
        stroke-width="1.5"
        stroke-dasharray="2 10"
        stroke-linecap="round"
      />
    </svg>

    <template v-if="sunPoint">
      <div
        class="body"
        aria-hidden="true"
        :style="{ ...at(sunPoint), opacity: veil * sunPlace.visible, width: effects?.heat ? '560px' : '420px', height: effects?.heat ? '560px' : '420px', background: `radial-gradient(circle, ${colors.glow} 0%, rgba(0,0,0,0) 65%)` }"
      />
      <div
        class="body"
        aria-hidden="true"
        :style="{ ...at(sunPoint), opacity: Math.max(0.15, veil) * sunPlace.visible, width: '76px', height: '76px', background: colors.sun, boxShadow: `0 0 60px 12px ${colors.halo}` }"
      />
      <!-- Eclipse solar: a lua passa na frente do sol (posição real); na totalidade aparece a coroa. -->
      <div
        v-if="solarEclipse"
        class="body eclipse-moon"
        aria-hidden="true"
        :style="{
          left: `${sunPoint.x + solarEclipse.right * 38}px`,
          top: `${sunPoint.y - solarEclipse.up * 38}px`,
          width: `${76 * solarEclipse.moonRadius}px`,
          height: `${76 * solarEclipse.moonRadius}px`,
          opacity: sunPlace.visible,
          boxShadow: solarEclipse.coverage > 0.985 ? '0 0 26px 10px rgba(235, 240, 255, 0.55), 0 0 70px 26px rgba(200, 215, 255, 0.22)' : 'none',
        }"
      />
    </template>

    <template v-if="moonPoint && moonDiscOpacity > 0">
      <div
        v-if="moonOpacity > 0"
        class="body"
        aria-hidden="true"
        :style="{
          ...at(moonPoint),
          opacity: moonOpacity * (1 - (lunarEclipse?.dim ?? 0)),
          width: '300px',
          height: '300px',
          background: 'radial-gradient(circle, rgba(220,228,255,0.16) 0%, rgba(220,228,255,0) 65%)',
        }"
      />
      <MoonDisc
        class="body"
        :style="{ ...at(moonPoint), opacity: moonDiscOpacity * (1 - (lunarEclipse?.dim ?? 0) * 0.35), transform: `translate(-50%, -50%) scale(${moonPlace.scale * moonScale(moonDistance)})` }"
        :size="64"
        :illumination="moonIllumination"
        :phase-angle="moonPhaseAngle"
        :latitude="location.lat"
        :tilt="moonPlace.tilt"
        :warm="moonPlace.warm"
        shadow="#0d1430"
        :dark-side="moonSeen.night"
        :glow="moonSeen.night > 0.5"
      />
      <!-- Eclipse lunar: a sombra da Terra deixa a lua cor de cobre. -->
      <div
        v-if="lunarEclipse && lunarEclipse.red > 0"
        class="body blood-moon"
        aria-hidden="true"
        :style="{
          ...at(moonPoint),
          width: `${60 * moonPlace.scale * moonScale(moonDistance)}px`,
          height: `${60 * moonPlace.scale * moonScale(moonDistance)}px`,
          opacity: moonDiscOpacity * lunarEclipse.red * 0.9,
        }"
      />
    </template>

    <AuroraSky v-if="landscape === 'glacier'" :level="auroraLevel" :seed="aurora.seed" :paused="paused" />

    <SkyWeather
      v-if="skyEffects"
      part="sky"
      :scene="skyEffects"
      :night="nightLevel"
      :sun="sunForWeather"
      :width="size.width"
      :height="size.height"
      :paused="paused"
      :often="meteorsOften"
      :gust="gust"
    />

    <DesertSky v-if="desert" part="sky" :desert="desert" :night="nightLevel" :paused="paused" />

    <SkyLandscape
      :landscape="landscape"
      :music="music && !paused"
      :festive="festive"
      :moonlight="moonLight"
      :star-glints="starGlints"
      :colors="landColors"
      :night="colors.stars"
      :reflection="reflection"
      :paused="paused"
      :width="size.width"
      :height="size.height"
      :often="meteorsOften"
      :cpu="landscape === 'city' ? cpu : null"
      :firefly-count="landscape === 'hills' ? (season === 'summer' ? 20 : 0) : FIREFLIES_BY_SEASON[season]"
      :cover="groundCover"
      :wet="wet"
      :wind="wind"
      :season="season"
      :rare-event="rareEvent"
      @call-train="trainSignal++"
      @call-bullet="bulletSignal++"
      @call-metro="metroSignal++"
      @call-freight="freightSignal++"
      @touch-house="fieldHouseSignal++"
    >
      <template #back><ValleyMist part="back" :level="mist" :night="nightLevel" :sun-altitude="sky.sunAltitude" /><LandLife part="back" v-bind="lifeProps" /><DunesLife v-if="desert" part="back" v-bind="dunesProps" /><SeaLife v-if="landscape === 'sea'" part="back" v-bind="seaProps" /><ForestLife v-if="landscape === 'forest'" part="back" v-bind="forestProps" /><LakeLife v-if="landscape === 'lake'" part="back" v-bind="lakeProps" /><FieldLife v-if="landscape === 'field'" part="back" v-bind="fieldProps" /><StationLife v-if="landscape === 'station'" part="back" v-bind="stationProps" /><GlacierLife v-if="landscape === 'glacier'" part="back" v-bind="glacierProps" /></template>
      <template #mid><ValleyMist part="mid" :level="mist" :night="nightLevel" :sun-altitude="sky.sunAltitude" /><LandLife part="mid" v-bind="lifeProps" /><DunesLife v-if="desert" part="mid" v-bind="dunesProps" /><SeaLife v-if="landscape === 'sea'" part="mid" v-bind="seaProps" /><ForestLife v-if="landscape === 'forest'" part="mid" v-bind="forestProps" /><LakeLife v-if="landscape === 'lake'" part="mid" v-bind="lakeProps" /><FieldLife v-if="landscape === 'field'" part="mid" v-bind="fieldProps" /><StationLife v-if="landscape === 'station'" part="mid" v-bind="stationProps" /><GlacierLife v-if="landscape === 'glacier'" part="mid" v-bind="glacierProps" /></template>
      <template #front><LandLife part="front" v-bind="lifeProps" /><DunesLife v-if="desert" part="front" v-bind="dunesProps" /><SeaLife v-if="landscape === 'sea'" part="front" v-bind="seaProps" /><ForestLife v-if="landscape === 'forest'" part="front" v-bind="forestProps" /><LakeLife v-if="landscape === 'lake'" part="front" v-bind="lakeProps" /><FieldLife v-if="landscape === 'field'" part="front" v-bind="fieldProps" /><StationLife v-if="landscape === 'station'" part="front" v-bind="stationProps" /><GlacierLife v-if="landscape === 'glacier'" part="front" v-bind="glacierProps" /></template>
    </SkyLandscape>

    <SkyLife
      :calm="calm"
      :landscape="landscape"
      :moments="moments"
      :night="nightLevel"
      :season="season"
      :new-year="newYear"
      :festive="festive"
      :now="now"
      :moon="moonPoint && moonDiscOpacity > 0.2 ? moonPoint : null"
      :wet="wet"
      :gust="gust"
      :hour="now.getHours()"
      :width="size.width"
      :height="size.height"
      :paused="paused"
      :often="meteorsOften"
      :traffic="traffic"
      :rare-event="rareEvent"
    />

    <DesertSky v-if="desert" part="air" :desert="desert" :night="nightLevel" :paused="paused" />

    <SkyWeather
      v-if="skyEffects"
      part="air"
      :scene="skyEffects"
      :night="nightLevel"
      :sun="sunForWeather"
      :width="size.width"
      :height="size.height"
      :paused="paused"
      :often="meteorsOften"
      :leaves="!LEAFLESS.includes(landscape)"
      :gust="gust"
      :wetness="wetness"
      :flash-signal="flashSignal"
    />

    <header v-if="showClock || showDate || showPlace || contextLabel" class="head">
      <p v-if="showClock" class="time">{{ time.time }}<small v-if="time.period" class="period">{{ time.period }}</small></p>
      <p v-if="festive.countdown !== null" class="countdown" aria-live="polite">{{ festive.countdown }}</p>
      <p v-else-if="festive.happyNewYear" class="countdown happy">{{ t('Feliz Ano Novo!') }}</p>
      <p v-if="showDate" class="date">{{ date }}</p>
      <p v-if="showPlace" class="place">
        <svg aria-hidden="true" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">
          <path d="M12 21s-7-6.2-7-11.5A7 7 0 0 1 19 9.5C19 14.8 12 21 12 21z" />
          <circle cx="12" cy="9.5" r="2.5" />
        </svg>
        {{ place }}
      </p>
      <span v-if="contextLabel" class="chip">{{ contextLabel }}</span>
    </header>

    <footer v-if="info" class="foot" :style="{ bottom: `${infoBottom}px` }">
      <div class="item">
        <span class="label">{{ t('Nascer do sol') }}</span>
        <span class="value">{{ formatClock(sky.sunrise) }}</span>
      </div>
      <div class="item">
        <span class="label">{{ t('Pôr do sol') }}</span>
        <span class="value">{{ formatClock(sky.sunset) }}</span>
      </div>
      <div class="item">
        <span class="label">{{ t('Lua') }}</span>
        <span class="value moon-line">
          <MoonDisc
            :size="14"
            :illumination="moonIllumination"
            :phase-angle="moonPhaseAngle"
            :latitude="location.lat"
            shadow="rgba(13,20,48,0.85)"
          />
          {{ moonText }}
        </span>
      </div>
      <div v-if="weatherText" class="item">
        <span class="label">{{ previewHour ? t('Previsão') : t('Tempo') }}</span>
        <span class="value">{{ weatherText }}</span>
      </div>
      <button
        v-if="canForecast"
        type="button"
        class="note forecast-toggle"
        :aria-expanded="timelineOpen"
        @click="toggleTimeline"
      >
        <svg aria-hidden="true" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">
          <path d="M3 17l5-6 4 4 5-7 4 5" />
          <path d="M3 21h18" />
        </svg>
        {{ timelineOpen ? t('Fechar previsão') : t('Previsão de 7 dias') }}
      </button>
      <div v-else class="note">{{ note }}</div>
    </footer>
    <ForecastTimeline
      v-if="info && canForecast && timelineOpen"
      v-model:index="forecastIndex"
      :hours="forecastHours"
      :days="forecastDays"
      :style="{ bottom: `${infoBottom + 72}px` }"
    />
  </div>
</template>

<style scoped>
.scene {
  position: relative;
  width: 100vw;
  height: 100vh;
  overflow: hidden;
  color: #ffffff;
  font-family: Inter, -apple-system, sans-serif;
}
.layer {
  position: absolute;
  inset: 0;
}
.desert {
  filter: brightness(1.35);
}
.eclipse-moon {
  border-radius: 50%;
  background: #10131c;
}
.blood-moon {
  border-radius: 50%;
  background: radial-gradient(circle at 42% 40%, #c4623a 0%, #8c3220 55%, #4e170f 100%);
  mix-blend-mode: multiply;
}
.body {
  position: absolute;
  transform: translate(-50%, -50%);
  border-radius: 50%;
}
.mountains {
  position: absolute;
  left: 0;
  bottom: 0;
  width: 100%;
  /* Mais alta que no design: a faixa de informações fica dentro da montanha da frente. */
  height: 340px;
}
.head {
  position: absolute;
  z-index: 1;
  text-shadow: 0 1px 12px rgba(0, 0, 0, 0.25);
  top: 56px;
  left: 64px;
  display: flex;
  flex-direction: column;
  gap: 6px;
}
.head p {
  margin: 0;
}
.time {
  font-size: 112px;
  line-height: 1;
  font-weight: 200;
  letter-spacing: -0.045em;
  font-variant-numeric: tabular-nums;
}
/* Contagem regressiva do último minuto do ano e "Feliz Ano Novo!" logo depois da meia-noite. */
.countdown {
  margin: 0.1em 0 0.2em;
  font-size: clamp(32px, 5vw, 72px);
  font-weight: 700;
  font-variant-numeric: tabular-nums;
  color: #ffe7a0;
  text-shadow: 0 0 18px rgba(255, 200, 90, 0.65);
  animation: countdown-pulse 1s ease-out infinite;
}
.countdown.happy {
  font-size: clamp(24px, 3.4vw, 48px);
  animation: none;
}
@keyframes countdown-pulse {
  from {
    transform: scale(1.12);
  }
  to {
    transform: scale(1);
  }
}
.date {
  margin-top: 10px !important;
  font-size: 20px;
  font-weight: 300;
  opacity: 0.92;
}
.place {
  font-size: 14px;
  font-weight: 400;
  opacity: 0.8;
  display: flex;
  align-items: center;
  gap: 6px;
}
.foot {
  position: absolute;
  z-index: 1;
  text-shadow: 0 1px 10px rgba(0, 0, 0, 0.3);
  left: 64px;
  right: 64px;
  display: flex;
  gap: 48px;
  align-items: flex-end;
}
.chip {
  /* Abaixo da cidade: o canto superior direito é dos ícones da mesa. */
  align-self: flex-start;
  margin-top: 8px;
  padding: 5px 12px;
  border-radius: 999px;
  background: rgba(255, 255, 255, 0.12);
  border: 1px solid rgba(255, 255, 255, 0.16);
  font-size: 12px;
  color: rgba(255, 255, 255, 0.92);
}
.item {
  display: flex;
  flex-direction: column;
  gap: 4px;
}
.label {
  font-size: 11px;
  font-weight: 500;
  letter-spacing: 0.12em;
  text-transform: uppercase;
  opacity: 0.85;
}
.value {
  font-size: 17px;
  font-weight: 300;
  font-variant-numeric: tabular-nums;
}
.moon-line {
  display: flex;
  align-items: center;
  gap: 8px;
}
.note {
  margin-left: auto;
  font-size: 13px;
  font-weight: 400;
  opacity: 0.75;
}
/* Mesmo lugar da nota, só no modo interação: abre a régua da previsão. */
.forecast-toggle {
  font: inherit;
  font-size: 13px;
  color: #fff;
  opacity: 1;
  cursor: pointer;
  display: inline-flex;
  align-items: center;
  gap: 8px;
  padding: 7px 14px;
  border-radius: 999px;
  background: rgba(255, 255, 255, 0.14);
  border: 1px solid rgba(255, 255, 255, 0.22);
  text-shadow: none;
}
.forecast-toggle:hover {
  background: rgba(255, 255, 255, 0.22);
}
.forecast-toggle:focus-visible {
  outline: 2px solid #fff;
  outline-offset: 2px;
}
/* AM/PM do relógio de 12 h: menor, ao lado da hora. */
.period { font-size: 0.32em; margin-left: 0.18em; letter-spacing: 0.02em; font-weight: 400; opacity: 0.8; }
</style>
