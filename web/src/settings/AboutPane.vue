<script setup lang="ts">
import { computed, ref } from 'vue'
import { t } from '../i18n/messages'
import { openPlace, pinInteraction, startWithSystem } from './app'
import type { Model } from './model'
import SettingRow from './SettingRow.vue'
import UpdatesRow from './UpdatesRow.vue'

const props = defineProps<{ model: Model }>()
const overview = computed(() => props.model.overview.value!)
const errors = ref<Record<string, string>>({})
const shortcuts = computed(() => [
  [t('Modo interação'), overview.value.shortcuts.interactive],
  [t('Abrir ajustes'), overview.value.shortcuts.settings],
])

/** Estas chaves valem na hora, sem Salvar. */
async function flip(event: Event, field: 'startsWithSystem' | 'interactionPinned', apply: (on: boolean) => Promise<boolean>) {
  const input = event.target as HTMLInputElement
  errors.value[field] = ''
  try {
    overview.value[field] = await apply(input.checked)
  } catch (reason) {
    errors.value[field] = t('Não deu certo: {error}', { error: String(reason) })
  }
  input.checked = overview.value[field]
}
</script>

<template>
  <div class="about">
    <img :src="'icon.png'" alt="" width="72" height="72" />
    <h2>DeskWeb</h2>
    <p>{{ t('Versão {version}', { version: overview.version }) }}</p>
    <p>{{ t('Feito por') }} <button type="button" class="link" @click="openPlace('author')">Fernando Wahl</button></p>
    <p class="pitch">{{ t('Uma mesa viva: papéis de parede que seguem o céu do seu lugar, widgets, agentes de IA à vista e perfis que trocam sozinhos. Ou qualquer página web de fundo, uma por monitor.') }}</p>
    <section>
      <h3>{{ t('Geral') }}</h3>
      <div class="card list">
        <SettingRow for="start" :title="t('Abrir ao iniciar sessão')" :help="errors.startsWithSystem">
          <input id="start" type="checkbox" role="switch" :checked="overview.startsWithSystem" @change="flip($event, 'startsWithSystem', startWithSystem)" />
        </SettingRow>
        <SettingRow
          for="pinned"
          :title="t('Manter o modo interação sempre ligado')"
          :help="errors.interactionPinned || (overview.interactionPinned
            ? t('A página fica por cima dos ícones e recebe cliques o tempo todo, também depois de reabrir o app. O botão direito abre o menu do DeskWeb.')
            : t('Ao ligar, a página cobre os ícones da área de trabalho. Os arquivos continuam na pasta Área de Trabalho.'))"
        >
          <input id="pinned" type="checkbox" role="switch" :checked="overview.interactionPinned" @change="flip($event, 'interactionPinned', pinInteraction)" />
        </SettingRow>
        <UpdatesRow />
        <SettingRow :title="t('Registro')" :help="t('O que o app anotou, para investigar problemas.')">
          <button type="button" @click="openPlace('log')">{{ t('Abrir pasta') }}</button>
        </SettingRow>
      </div>
    </section>
    <section>
      <h3>{{ t('Atalhos') }}</h3>
      <div class="card list">
        <SettingRow v-for="[title, keys] in shortcuts" :key="title" :title="title!"><kbd>{{ keys }}</kbd></SettingRow>
      </div>
    </section>
    <button type="button" class="link" @click="openPlace('repository')">github.com/FernandoWahl/deskweb</button>
  </div>
</template>

<style scoped>
.about { display: flex; flex-direction: column; align-items: center; gap: 8px; text-align: center; }
h2 { margin: 4px 0 0; font-size: 20px; }
p { margin: 0; color: var(--dim); }
.pitch { max-width: 440px; }
section { width: 100%; max-width: 520px; margin: 16px 0; text-align: left; }
kbd { padding: 2px 8px; border: 1px solid var(--line); border-radius: 5px; font: 13px Consolas, monospace; }
.link { padding: 0; border: 0; background: none; color: var(--accent); }
.link:hover { text-decoration: underline; }
</style>
