<wallpaper>
{
  "name": "Meu papel de parede",
  "description": "Modelo inicial minimalista com fundo gradiente e relógio centralizado.",
  "category": "ambient",
  "version": "1.0",
  "icon": "sparkles",
  "capabilities": [],
  "interactive": false,
  "options": {
    "titulo": {
      "type": "text",
      "label": "Título",
      "default": "DeskWeb",
      "placeholder": "Texto acima do relógio",
      "group": "Texto"
    },
    "mostrarSegundos": {
      "type": "toggle",
      "label": "Mostrar segundos",
      "default": false,
      "group": "Texto"
    },
    "corDestaque": {
      "type": "color",
      "label": "Cor de destaque",
      "default": "#0a84ff",
      "group": "Visual"
    }
  }
}
</wallpaper>

<script setup>
import { computed, onBeforeUnmount, ref } from 'vue'
import { fmt } from 'deskweb/format'

const props = defineProps({
  options: { type: Object, default: () => ({}) },
  format: { type: Object, default: null },
})

const now = ref(new Date())
const timer = window.setInterval(() => {
  now.value = new Date()
}, 1000)
onBeforeUnmount(() => window.clearInterval(timer))

const formatter = computed(() => props.format || fmt())
const hora = computed(() =>
  formatter.value.time(now.value, { seconds: Boolean(props.options?.mostrarSegundos) }),
)
const accent = computed(() => props.options?.corDestaque || '#0a84ff')
</script>

<template>
  <main class="stage" :style="{ '--accent': accent }">
    <p v-if="options.titulo" class="title">{{ options.titulo }}</p>
    <div class="clock">{{ hora }}</div>
  </main>
</template>

<style scoped>
.stage {
  width: 100%;
  height: 100%;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 12px;
  color: #f4f4f5;
  background:
    radial-gradient(900px 600px at 50% 20%, color-mix(in srgb, var(--accent) 28%, transparent), transparent 65%),
    linear-gradient(180deg, #0d1018, #07090e);
  font-family: -apple-system, BlinkMacSystemFont, Inter, sans-serif;
}
.title {
  margin: 0;
  font-size: 15px;
  letter-spacing: 0.14em;
  text-transform: uppercase;
  color: rgba(255, 255, 255, 0.65);
}
.clock {
  font-size: clamp(64px, 11vw, 180px);
  font-weight: 200;
  letter-spacing: -0.04em;
  font-variant-numeric: tabular-nums;
}
</style>
