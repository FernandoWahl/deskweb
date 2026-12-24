<script setup lang="ts">
import { computed } from 'vue'
import { t } from '../i18n/messages'
import { reloadScreen } from './app'
import type { Model } from './model'
import UrlField from './UrlField.vue'

const props = defineProps<{ model: Model }>()
const draft = computed(() => props.model.draft.value!)
const connected = computed(() => props.model.overview.value!.connected)
const saved = computed(() =>
  Object.entries(draft.value.screens)
    .filter(([id]) => !connected.value.some((s) => s.id === id))
    .map(([id, name]) => ({ id, name }))
    .sort((a, b) => a.name.localeCompare(b.name) || a.id.localeCompare(b.id)),
)
const sections = computed(() => [
  { title: t('Telas conectadas'), on: true, screens: connected.value.map((s) => ({ ...s, meta: t('Tela {n}', { n: s.index }) })) },
  { title: t('Telas salvas (desconectadas)'), on: false, screens: saved.value.map((s) => ({ ...s, meta: t('Desconectada') })) },
])

function setUrl(id: string, text: string) {
  if (text) draft.value.urls[id] = text
  else delete draft.value.urls[id]
}

function forget(id: string) {
  delete draft.value.urls[id]
  delete draft.value.screens[id]
}

async function reload(id: string) {
  try {
    await reloadScreen(id)
  } catch (error) {
    props.model.message.value = String(error)
  }
}
</script>

<template>
  <div class="stack">
    <section>
      <h3>{{ t('URL padrão') }}</h3>
      <div class="card list">
        <div>
          <p class="title">{{ t('Usada por toda tela sem URL própria, inclusive telas novas') }}</p>
          <UrlField
            :model-value="draft.defaultURL ?? ''" :label="t('URL padrão')" :placeholder="t('Vazio = página padrão do DeskWeb')"
            @update:model-value="draft.defaultURL = $event || null"
          />
        </div>
      </div>
    </section>

    <template v-for="section in sections" :key="section.title">
      <section v-if="section.screens.length">
        <h3>{{ section.title }}</h3>
        <div class="card list">
          <div v-for="screen in section.screens" :key="screen.id" class="screen">
            <span class="icon" aria-hidden="true">&#xe7f4;</span>
            <div>
              <div class="head">
                <strong>{{ screen.name }}</strong>
                <span class="badge">{{ screen.meta }}</span>
                <button v-if="section.on" type="button" :aria-label="`${t('Recarregar')}: ${screen.name}`" @click="reload(screen.id)">{{ t('Recarregar') }}</button>
                <button v-else type="button" :aria-label="`${t('Esquecer')}: ${screen.name}`" @click="forget(screen.id)">{{ t('Esquecer') }}</button>
              </div>
              <UrlField
                :model-value="draft.urls[screen.id] ?? ''" :label="`URL: ${screen.name}`" :placeholder="t('Usa a URL padrão')"
                @update:model-value="setUrl(screen.id, $event)"
              />
              <code>{{ screen.id }}</code>
            </div>
          </div>
        </div>
      </section>
    </template>

    <p class="intro">{{ t('Aceita https://site.com, site.com, localhost:5173 ou ~/pasta/pagina.html. Campo vazio na tela = usa a URL padrão. Telas desconectadas ficam salvas e voltam com a mesma URL.') }}</p>
  </div>
</template>

<style scoped>
.title { margin: 0 0 8px; }
.screen { display: grid; grid-template-columns: 32px minmax(0, 1fr); gap: 14px; }
.screen > .icon { margin-top: 4px; color: var(--dim); font-size: 26px; }
.head { display: flex; align-items: center; gap: 8px; margin-bottom: 8px; }
.head button { margin-left: auto; }
code { display: block; margin-top: 6px; color: var(--dim); font-size: 11px; overflow-wrap: anywhere; user-select: text; }
</style>
