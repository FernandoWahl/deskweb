<script setup lang="ts">
// Monta um papel de parede compilado (*.wallpaper.vue) em tela cheia (100vw × 100vh),
// com CSS isolado em <style> dedicado e captura de erros de compilação/runtime sem travar o app.
// Quando não há papel de parede instalado (definition === null), mostra WallpaperWelcome.
import { createApp, h, onBeforeUnmount, onMounted, reactive, ref, watch, type App } from 'vue'
import { t } from '../i18n/messages'
import type { WallpaperDefinition, WallpaperProps } from './runtime'
import WallpaperWelcome from './WallpaperWelcome.vue'

const props = defineProps<{
  definition: WallpaperDefinition | null
  wallpaperProps: WallpaperProps
  suggestedName?: string | null
}>()

const emit = defineEmits<{ openGallery: [] }>()

const mountEl = ref<HTMLElement | null>(null)
const failed = ref<string | null>(props.definition?.error ?? null)
const state = reactive({ ...props.wallpaperProps })
let app: App | null = null
let styleEl: HTMLStyleElement | null = null

watch(
  () => props.wallpaperProps,
  (next) => Object.assign(state, next),
  { deep: true },
)

function errorMessage(error: unknown): string {
  return error instanceof Error ? error.message : String(error)
}

function teardown() {
  app?.unmount()
  app = null
  styleEl?.remove()
  styleEl = null
}

function mountWallpaper() {
  teardown()
  const def = props.definition
  if (!def) {
    failed.value = null
    return
  }
  failed.value = def.error ?? null
  if (!mountEl.value || !def.component) {
    if (!failed.value) failed.value = t('sem componente')
    return
  }

  if (def.css) {
    styleEl = document.createElement('style')
    styleEl.setAttribute('data-deskweb-wallpaper', def.id)
    styleEl.textContent = def.css
    document.head.appendChild(styleEl)
  }

  const target = document.createElement('div')
  target.style.cssText = 'width:100%;height:100%'
  mountEl.value.replaceChildren(target)

  const component = def.component
  app = createApp({ render: () => h(component, state) })
  app.config.errorHandler = (error) => {
    failed.value = errorMessage(error)
    console.error(`DeskWeb: papel de parede ${def.title} falhou`, error)
  }
  try {
    app.mount(target)
  } catch (error) {
    failed.value = errorMessage(error)
  }
}

onMounted(mountWallpaper)
// Fontes separadas (não uma lista nova a cada leitura): só remonta quando algo mudou de verdade.
watch(
  [() => props.definition?.id, () => props.definition?.component, () => props.definition?.css, () => props.definition?.error],
  mountWallpaper,
  { flush: 'post' },
)
onBeforeUnmount(teardown)
</script>

<template>
  <WallpaperWelcome
    v-if="!definition"
    :suggested-name="suggestedName"
    @open-gallery="emit('openGallery')"
  />
  <div v-else class="wallpaper-host">
    <div ref="mountEl" class="wallpaper-stage" :class="{ hidden: failed }" />
    <div v-if="failed" class="wallpaper-error" role="alert">
      <b>{{ definition.title }}</b>
      <span>{{ failed }}</span>
    </div>
  </div>
</template>

<style scoped>
.wallpaper-host,
.wallpaper-stage {
  position: relative;
  width: 100vw;
  height: 100vh;
  overflow: hidden;
}
.hidden {
  display: none;
}
.wallpaper-error {
  position: absolute;
  inset: 0;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 8px;
  padding: 24px;
  background: #140b0e;
  color: #ff9a92;
  font-family: -apple-system, BlinkMacSystemFont, Inter, sans-serif;
  text-align: center;
}
.wallpaper-error b {
  font-size: 16px;
  color: #ffd5d0;
}
.wallpaper-error span {
  max-width: 480px;
  font-size: 13px;
  opacity: 0.9;
}
</style>
