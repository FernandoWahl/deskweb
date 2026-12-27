<script lang="ts">
import { ref } from 'vue'

// Fora do componente: trocar o perfil em edição refaz a tela, e a escolha continua.
const selected = ref('')
</script>

<script setup lang="ts">
import { computed } from 'vue'
import { t } from '../i18n/messages'
import { identifyScreens, reloadScreen } from './app'
import type { Model } from './model'
import MonitorMap from './MonitorMap.vue'
import ScreenCard from './ScreenCard.vue'
import UrlField from './UrlField.vue'

const props = defineProps<{ model: Model }>()
const emit = defineEmits<{ go: [pane: string] }>()
const draft = computed(() => props.model.draft.value!)
const connected = computed(() => props.model.overview.value!.connected)
const titleOf = ({ id, name }: { id: string; name: string }) => draft.value.screenAliases[id]?.trim() || name
const saved = computed(() =>
  Object.entries(draft.value.screens)
    .filter(([id]) => !connected.value.some((s) => s.id === id))
    .map(([id, name]) => ({ id, name }))
    .sort((a, b) => titleOf(a).localeCompare(titleOf(b)) || a.id.localeCompare(b.id)),
)
const current = computed(() => connected.value.find((s) => s.id === selected.value) ?? connected.value[0])
/** Uma tela desconectada aberta para editar. */
const open = ref('')

function profileOf({ id }: { id: string }) {
  const { profiles, active } = props.model.profiles.value!
  return profiles.find((p) => p.id === draft.value.screenProfiles[id]) ?? profiles.find((p) => p.id === active)
}

function forget(id: string) {
  const { urls, contents, screenProfiles, screenAliases, screens } = draft.value
  for (const map of [urls, contents, screenProfiles, screenAliases, screens]) delete map[id]
}

async function run(action: Promise<void>) {
  try {
    await action
  } catch (error) {
    props.model.report(error)
  }
}
</script>

<template>
  <div class="stack">
    <section v-if="current">
      <div class="tools">
        <h3>{{ t('Telas conectadas') }}</h3>
        <button type="button" :title="t('Mostra o número e o nome em cada tela por alguns segundos.')" @click="run(identifyScreens())">{{ t('Identificar') }}</button>
      </div>
      <div class="card monitors">
        <MonitorMap :screens="connected" :selected="current.id" :title-of="titleOf" :profile-of="profileOf" @select="selected = $event" />
      </div>
      <ScreenCard :key="current.id" :model="model" :screen="current" :title="titleOf(current)" :meta="t('Tela {n}', { n: current.index })" @go="emit('go', $event)">
        <button type="button" @click="run(reloadScreen(current.id))">{{ t('Recarregar') }}</button>
      </ScreenCard>
    </section>

    <section v-if="saved.length">
      <h3>{{ t('Telas salvas (desconectadas)') }}</h3>
      <template v-for="screen in saved" :key="screen.id">
        <ScreenCard v-if="open === screen.id" :model="model" :screen="screen" :title="titleOf(screen)" :meta="t('Desconectada')" @go="emit('go', $event)">
          <button type="button" @click="forget(screen.id)">{{ t('Esquecer') }}</button>
        </ScreenCard>
        <div v-else class="card closed">
          <strong>{{ titleOf(screen) }}</strong>
          <span class="badge">{{ t('Desconectada') }}</span>
          <button type="button" :aria-label="`${t('Editar')}: ${titleOf(screen)}`" @click="open = screen.id">{{ t('Editar') }}</button>
          <button type="button" :aria-label="`${t('Esquecer')}: ${titleOf(screen)}`" @click="forget(screen.id)">{{ t('Esquecer') }}</button>
        </div>
      </template>
    </section>

    <section>
      <h3>{{ t('Site padrão') }}</h3>
      <div class="card list">
        <div>
          <p class="title">{{ t('Aparece em toda tela sem escolha própria, inclusive telas novas') }}</p>
          <UrlField
            :model-value="draft.defaultURL ?? ''" :label="t('Site padrão')" :placeholder="t('Vazio = papel de parede')"
            @update:model-value="draft.defaultURL = $event || null"
          />
          <small>{{ t('Aceita https://site.com, site.com, localhost:5173 ou ~/pasta/pagina.html.') }}</small>
        </div>
      </div>
    </section>
  </div>
</template>

<style scoped>
.title { margin: 0 0 8px; }
.tools { display: flex; align-items: center; justify-content: space-between; margin-bottom: 8px; }
.tools h3 { margin: 0; }
.monitors { margin-bottom: 12px; padding: 14px; }
.closed { display: flex; align-items: center; gap: 8px; margin-bottom: 8px; padding: 11px 16px; }
.closed .badge { margin-right: auto; }
</style>
