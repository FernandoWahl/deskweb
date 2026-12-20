<wallpaper>
{
  "name": "Céu · Glaciar",
  "description": "Picos de gelo, glaciar com fendas e seracs, base de pesquisa, urso-polar, raposa-do-ártico e aurora boreal nas noites limpas.",
  "category": "sky",
  "version": "1.6",
  "icon": "snowflake",
  "capabilities": ["location", "weather", "system", "agents"],
  "interactive": true,
  "lockScreen": { "options": { "clock": false, "date": false, "place": false, "context": false, "info": false } },
  "options": {
    "city": {
      "type": "city",
      "label": "Cidade",
      "default": { "city": "São Paulo", "lat": -23.55, "lon": -46.63 },
      "group": "Localização"
    },
    "clock": { "type": "toggle", "label": "Mostrar relógio", "default": true, "group": "Exibição" },
    "date": { "type": "toggle", "label": "Mostrar data", "default": true, "group": "Exibição" },
    "place": { "type": "toggle", "label": "Mostrar cidade e momento", "default": true, "group": "Exibição" },
    "context": { "type": "toggle", "label": "Mostrar tela e mesa", "default": false, "group": "Exibição" },
    "sunPath": { "type": "toggle", "label": "Caminho do sol", "default": true, "group": "Cena" },
    "holidays": { "type": "toggle", "label": "Datas comemorativas", "default": true, "group": "Cena" },
    "constellations": {
      "type": "select",
      "label": "Constelações",
      "default": "interaction",
      "choices": [
        { "value": "never", "label": "Nunca" },
        { "value": "sometimes", "label": "De vez em quando" },
        { "value": "interaction", "label": "No modo interação" },
        { "value": "always", "label": "Sempre" }
      ],
      "group": "Cena"
    },
    "info": { "type": "toggle", "label": "Faixa de informações", "default": true, "group": "Faixa inferior" },
    "infoBottom": {
      "type": "range",
      "label": "Altura da faixa",
      "default": 90,
      "min": 20,
      "max": 240,
      "step": 5,
      "unit": "px",
      "group": "Faixa inferior",
      "when": { "info": true }
    },
    "weather": { "type": "toggle", "label": "Clima ao vivo", "default": false, "group": "Clima" },
    "weatherEffects": { "type": "toggle", "label": "Efeitos na cena", "default": true, "group": "Clima", "when": { "weather": true } },
    "weatherInfo": { "type": "toggle", "label": "Tempo na faixa inferior", "default": true, "group": "Clima", "when": { "weather": true } }
  }
}
</wallpaper>

<script setup>
import { computed } from 'vue'
import { SkyScene } from 'deskweb/sky'
import { t } from 'deskweb/format'

const props = defineProps({
  options: { type: Object, default: () => ({}) },
  location: { type: Object, default: () => ({ lat: -23.55, lon: -46.63, city: 'São Paulo' }) },
  weather: { type: Object, default: null },
  context: { type: Object, default: null },
})

const resolvedLocation = computed(() => {
  const c = props.options?.city
  if (c && typeof c.lat === 'number' && typeof c.lon === 'number') {
    return { lat: c.lat, lon: c.lon, city: c.city || props.location?.city || '' }
  }
  return props.location
})

const weatherProp = computed(() =>
  props.options?.weather !== false && props.weather ? { snapshot: props.weather, forced: false } : null,
)

const contextLabel = computed(() => {
  if (!props.options?.context || !props.context?.screen) return null
  const screen = props.context.screen.name
  const space = props.context.space
  if (!space) return screen
  if (space.fullscreen) return t('{screen} · tela cheia', { screen })
  if (space.index == null) return screen
  return space.count
    ? t('{screen} · Mesa {n} de {count}', { screen, n: space.index, count: space.count })
    : t('{screen} · Mesa {n}', { screen, n: space.index })
})
</script>

<template>
  <SkyScene
    landscape="glacier"
    :location="resolvedLocation"
    :simulation="{ start: null, speed: 1 }"
    :show-clock="options.clock !== false"
    :show-date="options.date !== false"
    :show-place="options.place !== false"
    :info="options.info !== false"
    :info-bottom="typeof options.infoBottom === 'number' ? options.infoBottom : 90"
    :sun-path="options.sunPath !== false"
    :weather="weatherProp"
    :weather-effects="options.weatherEffects !== false"
    :weather-info="options.weatherInfo !== false"
    :holidays="options.holidays !== false"
    :constellations="['never', 'sometimes', 'always'].includes(options.constellations) ? options.constellations : 'interaction'"
    :context-label="contextLabel"
    forecast-timeline
  />
</template>
