<script setup lang="ts">
// Janela de opções aberta pela mesa: a engrenagem do modo de edição ou o botão direito.
import { nextTick, ref } from 'vue'
import { t } from '../i18n/messages'
import { closeWindow, fitWindow, openSettingsAt, readWidgetOptions, setWidgetOptions } from './app'
import { useArguments } from './window'
import WidgetOptions from './WidgetOptions.vue'
import type { Values, WidgetOptionsView } from './widgets'

const view = ref<WidgetOptionsView | null>()
const error = ref('')
const page = ref<HTMLElement>()
let target = { instance: '', screen: '' }

useArguments<typeof target>(async (next) => {
  target = next
  error.value = ''
  view.value = await readWidgetOptions(target)
  await nextTick()
  // Sem a altura da janela, a página fica do tamanho das opções.
  page.value!.style.height = 'auto'
  const height = page.value!.offsetHeight
  page.value!.style.height = ''
  await fitWindow(height)
})

async function save(options: Values) {
  try {
    await setWidgetOptions({ ...target, options })
    await closeWindow()
  } catch (problem) {
    error.value = String(problem)
  }
}
async function manageAccounts() {
  await openSettingsAt('accounts')
  await closeWindow()
}
</script>

<template>
  <div ref="page" class="page" @keydown.esc="closeWindow">
    <WidgetOptions v-if="view" :key="target.instance" :view="view" :error="error" @save="save" @close="closeWindow" @accounts="manageAccounts" />
    <p v-else-if="view === null" class="gone">{{ t('Este widget não tem opções ou não está mais na tela.') }}</p>
  </div>
</template>

<style scoped>
.page { height: 100vh; }
.gone { padding: 24px; color: var(--dim); }
</style>
