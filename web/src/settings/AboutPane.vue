<script setup lang="ts">
import { ref } from 'vue'
import { t } from '../i18n/messages'
import { openPlace, startWithSystem } from './app'
import type { Model } from './model'
import SettingRow from './SettingRow.vue'

const props = defineProps<{ model: Model }>()
const starts = ref(props.model.overview.value!.startsWithSystem)
const error = ref('')

async function setStart(event: Event) {
  const input = event.target as HTMLInputElement
  error.value = ''
  try {
    starts.value = await startWithSystem(input.checked)
  } catch (reason) {
    error.value = t('Não deu certo: {error}', { error: String(reason) })
  }
  input.checked = starts.value
}
</script>

<template>
  <div class="about">
    <img :src="'icon.png'" alt="" width="72" height="72" />
    <h2>DeskWeb</h2>
    <p>{{ t('Versão {version}', { version: model.overview.value!.version }) }} · {{ t('prévia para Windows') }}</p>
    <p>{{ t('Feito por') }} <button type="button" class="link" @click="openPlace('author')">Fernando Wahl</button></p>
    <section>
      <h3>{{ t('Geral') }}</h3>
      <div class="card list">
        <SettingRow for="start" :title="t('Abrir ao iniciar sessão')" :help="error">
          <input id="start" type="checkbox" role="switch" :checked="starts" @change="setStart" />
        </SettingRow>
        <SettingRow :title="t('Registro')" :help="t('O que o app anotou, para investigar problemas.')">
          <button type="button" @click="openPlace('log')">{{ t('Abrir pasta') }}</button>
        </SettingRow>
      </div>
    </section>
    <button type="button" class="link" @click="openPlace('repository')">github.com/FernandoWahl/deskweb</button>
  </div>
</template>

<style scoped>
.about { display: flex; flex-direction: column; align-items: center; gap: 8px; text-align: center; }
h2 { margin: 4px 0 0; font-size: 20px; }
p { margin: 0; color: var(--dim); }
section { width: 100%; max-width: 520px; margin: 16px 0; text-align: left; }
.link { padding: 0; border: 0; background: none; color: var(--accent); }
.link:hover { text-decoration: underline; }
</style>
