<script setup lang="ts">
import { onBeforeUnmount, ref } from 'vue'
import { t } from '../i18n/messages'

const props = defineProps<{ code: string }>()
const label = ref('Copiar')
let timer: ReturnType<typeof setTimeout> | undefined

async function copy() {
  try {
    await navigator.clipboard.writeText(props.code)
    label.value = 'Copiado'
  } catch {
    label.value = 'Não foi possível copiar'
  }
  clearTimeout(timer)
  timer = setTimeout(() => (label.value = 'Copiar'), 1500)
}
onBeforeUnmount(() => clearTimeout(timer))
</script>

<template>
  <div class="code card">
    <pre tabindex="0">{{ code }}</pre>
    <button type="button" aria-live="polite" @click="copy">{{ t(label) }}</button>
  </div>
</template>

<style scoped>
.code { position: relative; }
pre { margin: 0; padding: 14px; overflow-x: auto; font: 12px/1.5 'Cascadia Mono', Consolas, monospace; user-select: text; }
button { position: absolute; top: 8px; right: 8px; padding: 2px 10px; font-size: 12px; }
</style>
