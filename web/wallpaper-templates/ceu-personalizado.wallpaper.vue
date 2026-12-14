<wallpaper>
{
  "name": "Céu personalizado",
  "description": "Modelo inicial usando SkyBackdrop com horizonte SVG próprio e reação à CPU.",
  "category": "sky",
  "version": "1.0",
  "icon": "sun.horizon",
  "capabilities": ["location", "weather", "system"],
  "interactive": false,
  "options": {
    "city": {
      "type": "city",
      "label": "Cidade",
      "default": { "city": "São Paulo", "lat": -23.55, "lon": -46.63 },
      "group": "Localização"
    },
    "clock": { "type": "toggle", "label": "Mostrar relógio", "default": true, "group": "Exibição" },
    "info": { "type": "toggle", "label": "Faixa de informações", "default": true, "group": "Exibição" },
    "weather": { "type": "toggle", "label": "Clima ao vivo", "default": false, "group": "Clima" }
  }
}
</wallpaper>

<script setup>
import { computed } from 'vue'
import { BOX, SkyBackdrop, smoothLine } from 'deskweb/sky'

const props = defineProps({
  options: { type: Object, default: () => ({}) },
  location: { type: Object, default: () => ({ lat: -23.55, lon: -46.63, city: 'São Paulo' }) },
  weather: { type: Object, default: null },
  system: { type: Object, default: null },
  context: { type: Object, default: null },
})

const layers = [
  smoothLine([
    [0, 210], [280, 145], [620, 185], [980, 125], [1440, 195],
  ]),
  smoothLine([
    [0, 250], [360, 200], [780, 235], [1160, 190], [1440, 240],
  ]),
  smoothLine([
    [0, 285], [480, 260], [960, 275], [1440, 265],
  ]),
]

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
</script>

<template>
  <SkyBackdrop
    :location="resolvedLocation"
    :options="options"
    :system="system"
    :context="context"
    :weather="weatherProp"
    :layers="layers"
  >
    <template #front="{ night, cpu }">
      <!-- Exemplo: farol/luzinha que pulsa conforme a CPU à noite -->
      <circle
        :cx="BOX.width * 0.72"
        :cy="248"
        r="3.2"
        :fill="cpu != null && cpu > 60 ? '#ff9f0a' : '#ffe49e'"
        :opacity="Math.max(0.25, night)"
      />
    </template>
  </SkyBackdrop>
</template>
