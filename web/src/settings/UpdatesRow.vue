<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { t } from '../i18n/messages'
import { fmt } from '../i18n/format'
import { checkUpdates, installUpdate, openRelease, readUpdates, setAutomaticUpdates, type Updates } from './app'
import SettingRow from './SettingRow.vue'

const updates = ref<Updates | null>(null)
const installing = ref(false)
const error = ref('')

async function check() {
  error.value = ''
  if (updates.value) updates.value.state = 'checking'
  updates.value = await checkUpdates()
}
/** Dando certo, o app fecha e reabre na versão nova. */
async function install() {
  installing.value = true
  error.value = ''
  try {
    await installUpdate()
  } catch (reason) {
    error.value = String(reason)
    installing.value = false
  }
}
async function setAutomatic(event: Event) {
  const input = event.target as HTMLInputElement
  try {
    await setAutomaticUpdates(input.checked)
  } catch {
    input.checked = !input.checked
  }
}
onMounted(async () => (updates.value = await readUpdates()))
</script>

<template>
  <SettingRow
    for="updates"
    :title="t('Procurar atualizações automaticamente')"
    :help="t('Uma vez por dia, nos releases do GitHub. Avisa, e só instala quando você pede.')"
  >
    <input id="updates" type="checkbox" role="switch" :checked="updates?.automatic" @change="setAutomatic" />
  </SettingRow>
  <div class="row">
    <span role="status" class="state">
      <template v-if="installing">{{ t('Baixando e conferindo. O DeskWeb reabre sozinho.') }}</template>
      <template v-else-if="error">{{ t('Não foi possível atualizar: %@').replace('%@', error) }}</template>
      <template v-else-if="updates?.state === 'checking'">{{ t('Procurando…') }}</template>
      <template v-else-if="updates?.state === 'upToDate'">{{ t('Você tem a versão mais recente (consultado {time}).', { time: fmt().time(new Date(updates.detail as number)) }) }}</template>
      <template v-else-if="updates?.state === 'available'">{{ t('Versão {version} disponível.', { version: String(updates.detail) }) }}</template>
      <template v-else-if="updates?.state === 'failed'">{{ t('Não consegui consultar: {error}', { error: String(updates.detail) }) }}</template>
    </span>
    <template v-if="updates?.state === 'available'">
      <button type="button" class="primary" :disabled="installing" @click="install">{{ t('Atualizar agora') }}</button>
      <button type="button" @click="openRelease">{{ t('Abrir página do release') }}</button>
    </template>
    <button type="button" :disabled="installing || updates?.state === 'checking'" @click="check">{{ t('Procurar agora') }}</button>
  </div>
</template>

<style scoped>
.state { flex: 1; color: var(--dim); }
</style>
