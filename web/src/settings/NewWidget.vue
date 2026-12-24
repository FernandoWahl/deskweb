<script setup lang="ts">
// Novo widget a partir de um modelo (NewWidgetSheet em GalleryLibrary.swift).
import { onMounted, ref, watch } from 'vue'
import { t } from '../i18n/messages'
import { createWidget, planWidgetFile, readWidgetTemplates } from './app'
import type { WidgetTemplate } from './gallery'
import ModalBox from './ModalBox.vue'

const emit = defineEmits<{ close: []; created: [file: string] }>()

const templates = ref<WidgetTemplate[]>([])
const from = ref('contador-de-dias')
const name = ref('')
const file = ref('')
const open = ref(true)
const error = ref('')

const titleOf = (id: string) => t(templates.value.find((x) => x.id === id)?.manifest.name ?? '')
onMounted(async () => {
  templates.value = await readWidgetTemplates()
  name.value = titleOf(from.value)
})
// Troca o nome junto, se ainda for o do modelo anterior.
watch(from, (next, previous) => {
  if (!name.value || name.value === titleOf(previous)) name.value = titleOf(next)
})
watch(name, async (value) => (file.value = await planWidgetFile(value.trim() || 'widget')))

async function create() {
  try {
    emit('created', await createWidget({ from: from.value, name: name.value.trim(), open: open.value }))
  } catch (problem) {
    error.value = t('Não foi possível criar o widget: {error}', { error: String(problem) })
  }
}
</script>

<template>
  <ModalBox :title="t('Novo widget')" @close="emit('close')">
    <form id="new-widget" @submit.prevent="create">
      <fieldset>
        <legend>{{ t('Começar de') }}</legend>
        <label v-for="template in templates" :key="template.id" class="card" :class="{ selected: from === template.id }">
          <input v-model="from" type="radio" :value="template.id" />
          <span><strong>{{ t(template.manifest.name) }}</strong><small>{{ t(template.manifest.description) }}</small></span>
        </label>
      </fieldset>
      <label class="row">{{ t('Nome') }}<input v-model="name" type="text" maxlength="40" :placeholder="t('Ex.: Viagem para Lisboa')" /></label>
      <div class="row">{{ t('Arquivo') }}<code>{{ file }}</code></div>
      <label class="row">{{ t('Abrir no editor padrão') }}<input v-model="open" type="checkbox" role="switch" /></label>
      <p v-if="error" class="bad" role="alert">{{ error }}</p>
    </form>
    <template #actions>
      <button type="button" @click="emit('close')">{{ t('Cancelar') }}</button>
      <button type="submit" form="new-widget" class="primary" :disabled="!name.trim() || !templates.length">{{ t('Criar') }}</button>
    </template>
  </ModalBox>
</template>

<style scoped>
form { display: grid; gap: 14px; }
fieldset { display: grid; grid-template-columns: 1fr 1fr; gap: 8px; margin: 0; padding: 0; border: 0; }
legend { margin-bottom: 8px; padding: 0; font-weight: 600; }
fieldset label { display: flex; gap: 10px; padding: 10px; }
.selected { border-color: var(--accent); }
.row input[type='text'] { width: 300px; }
.bad { margin: 0; color: var(--bad); }
</style>
