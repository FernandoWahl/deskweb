<script setup lang="ts">
import { t } from '../i18n/messages'
import { createApp, h, onBeforeUnmount, onMounted, reactive, ref, watch, type App } from 'vue'
import type { WidgetDefinition, WidgetProps } from './registry'

// Monta um widget dentro de um Shadow DOM próprio: o CSS dele não vaza para a página nem para os outros,
// e um erro (de compilação ou de renderização) fica só nele, com um aviso no lugar do widget.
// Se o arquivo do widget mudar (novo componente ou CSS), remonta.
const props = defineProps<{ definition: WidgetDefinition; widgetProps: WidgetProps }>()

const host = ref<HTMLElement | null>(null)
const failed = ref<string | null>(null)
const state = reactive({ ...props.widgetProps })
let app: App | null = null

// As opções chegam num objeto novo a cada leitura do computador. Iguais, ficam as de antes: um widget que as observa para
// consultar um serviço consultaria de novo a cada leitura.
const sameOptions = (next: WidgetProps) => JSON.stringify(next.options) === JSON.stringify(state.options)
watch(
  () => props.widgetProps,
  (next) => Object.assign(state, next, sameOptions(next) ? { options: state.options } : {}),
  { deep: true },
)

function message(error: unknown): string {
  return error instanceof Error ? error.message : String(error)
}

function unmount() {
  app?.unmount()
  app = null
}

function mount() {
  unmount()
  failed.value = props.definition.error ?? null
  const component = props.definition.component
  if (!host.value || !component) {
    if (!failed.value) failed.value = t('sem componente')
    return
  }
  const shadow = host.value.shadowRoot ?? host.value.attachShadow({ mode: 'open' })
  const style = document.createElement('style')
  style.textContent = props.definition.css
  const target = document.createElement('div')
  target.style.cssText = 'width:100%;height:100%'
  shadow.replaceChildren(style, target)
  app = createApp({ render: () => h(component, state) })
  app.config.errorHandler = (error) => {
    failed.value = message(error)
    console.error(`DeskWeb: widget ${props.definition.title} falhou`, error)
  }
  try {
    app.mount(target)
  } catch (error) {
    failed.value = message(error)
  }
}

onMounted(mount)
// Lista de leituras, não uma leitura que devolve lista: essa mudaria a cada definição nova, mesmo igual.
watch([() => props.definition.component, () => props.definition.css, () => props.definition.error], mount)
onBeforeUnmount(unmount)
</script>

<template>
  <div class="host">
    <div ref="host" class="shadow" :class="{ hidden: failed }" />
    <div v-if="failed" class="failed" :title="failed">
      <b>{{ t(definition.title) }}</b>
      <span>{{ failed }}</span>
    </div>
  </div>
</template>

<style scoped>
.host, .shadow { width: 100%; height: 100%; }
.hidden { display: none; }
.failed {
  box-sizing: border-box;
  display: flex;
  flex-direction: column;
  justify-content: center;
  gap: 4px;
  height: 100%;
  padding: 10px 14px;
  overflow: hidden;
  border-radius: 18px;
  border: 1px dashed rgba(255, 69, 58, 0.7);
  background: rgba(30, 8, 8, 0.45);
  color: #ff8a80;
  font: 12px Inter, -apple-system, sans-serif;
}
.failed b { color: #ffd2cc; font-weight: 600; }
.failed span { opacity: 0.9; overflow: hidden; text-overflow: ellipsis; display: -webkit-box; -webkit-line-clamp: 3; -webkit-box-orient: vertical; }
</style>
