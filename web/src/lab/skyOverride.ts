// Debug da Cena no Lab: os papéis de parede de céu fixam a hora real no próprio arquivo
// (`:simulation="{ start: null, speed: 1 }"`). O Lab troca o SkyScene que eles importam de 'deskweb/sky'
// por um que aplica por cima as escolhas do menu "Debug da Cena" (a mesma query string do App.vue).
import { computed, defineComponent, h, onBeforeUnmount, onMounted, onUpdated, shallowRef, type Component } from 'vue'
import { parseSimulation } from '../sky/clock'
import { parseDebugOverrides, type RareEventTrigger } from '../sky/debug'
import { parseLandscape, type Landscape } from '../sky/landscapes'
import { resolveOptions } from '../sky/options'
import SkyScene from '../sky/SkyScene.vue'
import { deskwebModules } from '../wallpapers/runtime'

/**
 * Props do SkyScene que a query do menu força. Só entra o que está na query: o resto continua
 * vindo do papel de parede (opções do manifesto, clima ao vivo...).
 */
export function skyOverrides(search: string): Record<string, unknown> {
  const params = new URLSearchParams(search)
  const has = (...keys: string[]) => keys.some((k) => params.has(k))
  const options = resolveOptions(search, null)
  const debug = parseDebugOverrides(search)
  const out: Record<string, unknown> = {}

  if (has('at', 'speed')) out.simulation = parseSimulation(search)
  if (has('meteors')) out.meteorsOften = debug.meteorsOften
  if (has('cpu')) out.cpuOverride = debug.cpu
  if (has('traffic')) out.trafficOverride = debug.traffic
  if (has('agents')) out.agentsOverride = debug.agents
  if (has('moon')) out.moonPhaseOverride = debug.moonPhase
  if (has('holiday')) out.holidayOverride = debug.holiday
  if (debug.constellations) out.constellations = debug.constellations
  if (has('eclipse')) out.eclipseOverride = debug.eclipse
  if (has('shower')) out.showerOverride = debug.shower
  if (has('supermoon')) out.supermoonOverride = debug.supermoon
  if (has('iss')) out.issDemo = debug.iss
  if (has('landscape')) out.landscape = options.landscape
  if (has('season')) out.season = options.season
  if (has('weather')) out.weather = options.weather
  if (has('weather', 'effects')) out.weatherEffects = options.weatherEffects
  if (has('clock', 'text')) out.showClock = options.clock
  if (has('date', 'text')) out.showDate = options.date
  if (has('place', 'text')) out.showPlace = options.place
  if (has('info', 'text')) out.info = options.info
  if (has('sunpath')) out.sunPath = options.sunPath
  if (has('analemma')) out.analemma = debug.analemma
  return out
}

/** Query atual do menu e o último evento raro pedido; o SkyScene do Lab reage aos dois. */
export const skySearch = shallowRef('')
export const skyRareEvent = shallowRef<RareEventTrigger | null>(null)
/** Paisagem que o papel de parede pediu (`landscape="sea"`): o menu mostra os eventos raros dela. */
export const skyLandscape = shallowRef<Landscape | null>(null)

export const LabSkyScene = defineComponent({
  name: 'LabSkyScene',
  inheritAttrs: false,
  setup(_, { attrs }) {
    // Calculado só quando a query muda: o SkyScene reinicia o relógio se receber outro objeto `simulation`,
    // e o papel de parede renderiza de novo a cada atualização das métricas do Mac.
    const overrides = computed(() => skyOverrides(skySearch.value))
    // As props chegam como attrs (este componente não declara nenhuma); o SkyScene valida as dele.
    const props = (): Record<string, unknown> => ({ ...attrs, ...overrides.value, rareEvent: skyRareEvent.value })
    const sync = () => {
      skyLandscape.value = parseLandscape(typeof attrs.landscape === 'string' ? attrs.landscape : null)
    }
    onMounted(sync)
    onUpdated(sync)
    onBeforeUnmount(() => (skyLandscape.value = null))
    return () => h(SkyScene as Component, props())
  },
})

/** Os módulos do runtime com o SkyScene do Lab no lugar do original. */
export const labModules: typeof deskwebModules = {
  ...deskwebModules,
  sky: { ...deskwebModules.sky, SkyScene: LabSkyScene as unknown as typeof SkyScene },
}
