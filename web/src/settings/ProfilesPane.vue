<script setup lang="ts">
// Os mesmos blocos de ProfilesPane.swift. Tudo vale na hora, sem Salvar.
import { computed, ref, watch } from 'vue'
import { t } from '../i18n/messages'
import { createProfile, deleteProfile, saveSchedule, updateProfile } from './app'
import ModalBox from './ModalBox.vue'
import type { Model } from './model'
import NewProfile from './NewProfile.vue'
import ProfileIcon from './ProfileIcon.vue'
import ProfileMeeting from './ProfileMeeting.vue'
import ProfileRules from './ProfileRules.vue'
import ProfileStyle from './ProfileStyle.vue'
import { isDefault, nameOf, urlCount, widgetCount, type Profile } from './profiles'

const props = defineProps<{ model: Model }>()
const emit = defineEmits<{ go: [pane: string] }>()

const view = computed(() => props.model.profiles.value!)
const selected = ref(view.value.active)
const current = computed(() => view.value.profiles.find((p) => p.id === selected.value) ?? view.value.profiles[0]!)
const name = ref('')
const creating = ref(false)
const deleting = ref(false)
watch(() => nameOf(current.value), (text) => (name.value = text), { immediate: true })

const wallpaper = (p: Profile) => {
  const { wallpapers, wallpaperId } = props.model.overview.value!
  // Sem escolha, vale o primeiro papel de parede, que é o que o app mostra.
  const found = wallpapers.find((w) => w.id === (p.page.wallpaperId ?? (p.id === view.value.active ? wallpaperId : 'ceu-montanhas')))
  return found ? t(found.manifest.name) : ''
}
const plural = (n: number, one: string, many: string) => (n === 1 ? t(one) : t(many, { n }))
const summary = (p: Profile) => [
  wallpaper(p),
  widgetCount(p) ? plural(widgetCount(p), '1 widget', '{n} widgets') : t('sem widgets'),
  urlCount(p) ? plural(urlCount(p), '1 URL', '{n} URLs') : '',
].filter(Boolean).join(' · ')
const urls = (p: Profile) => [
  p.defaultURL && t('Padrão: {url}', { url: p.defaultURL }),
  Object.keys(p.urls).length && plural(Object.keys(p.urls).length, '1 tela com URL própria', '{n} telas com URL própria'),
].filter(Boolean).join(' · ') || t('Sem URL: as telas usam a página padrão')
const widgets = (p: Profile) => {
  const nameById = Object.fromEntries(props.model.overview.value!.connected.map((screen) => [screen.id, props.model.draft.value!.screenAliases[screen.id] ?? screen.name]))
  const filled = Object.entries(p.widgets).filter(([, layer]) => layer.widgets?.length)
  return filled.map(([id, layer]) => `${nameById[id] ?? id}: ${layer.widgets!.length}`).sort((a, b) => a.localeCompare(b)).join(' · ') || t('Nenhum widget')
}
const contents = computed(() => [
  { pane: 'wallpapers', title: t('Papéis de parede'), text: wallpaper(current.value) },
  { pane: 'widgets', title: t('Widgets'), text: widgets(current.value) },
  { pane: 'screens', title: t('Telas'), text: urls(current.value) },
])

const { runProfiles: run } = props.model
const update = (change: Parameters<typeof updateProfile>[1]) => run(() => updateProfile(current.value.id, change))
const add = (profile: Parameters<typeof createProfile>[0]) =>
  run(async () => {
    const [id, next] = await createProfile(profile)
    selected.value = id
    creating.value = false
    return next
  })
const duplicate = () => {
  const { symbol, color, id } = current.value
  void add({ name: t('{name} (cópia)', { name: nameOf(current.value) }), symbol, color, source: id, activate: false })
}
function remove() {
  deleting.value = false
  void run(() => deleteProfile(current.value.id))
}
async function editIn(pane: string) {
  await props.model.editProfile(current.value.id)
  emit('go', pane)
}
</script>

<template>
  <div class="stack">
    <p class="intro">{{ t('Cada perfil guarda a página padrão, os widgets e as URLs de cada tela. Trocar de perfil muda as telas na hora. Idioma, Energia e Monitoramento valem para todos os perfis; os arquivos de widget também são de todos.') }}</p>
    <section>
      <div class="tools">
        <h3>{{ t('Perfis') }}</h3>
        <button type="button" @click="creating = true">{{ t('Novo perfil…') }}</button>
        <button type="button" @click="duplicate">{{ t('Duplicar') }}</button>
        <button type="button" :disabled="isDefault(current)" @click="deleting = true">{{ t('Apagar') }}</button>
      </div>
      <div class="card list">
        <div v-for="p in view.profiles" :key="p.id" class="profile" :class="{ selected: p.id === current.id }">
          <button type="button" class="pick" :aria-pressed="p.id === current.id" @click="selected = p.id">
            <ProfileIcon :symbol="p.symbol" :color="p.color" />
            <span><strong>{{ nameOf(p) }}</strong><small>{{ summary(p) }}</small></span>
          </button>
          <span v-if="p.id === view.active" class="badge on">{{ t('Ativo') }}</span>
          <button v-else type="button" :data-activate="p.id" @click="model.activate(p.id)">{{ t('Ativar') }}</button>
        </div>
      </div>
    </section>

    <section>
      <h3>{{ nameOf(current) }}</h3>
      <div class="card list lines">
        <form @submit.prevent="update({ name })">
          <label for="profile-name">{{ t('Nome') }}</label>
          <input id="profile-name" v-model="name" type="text" maxlength="60" />
          <button v-if="name.trim() && name !== nameOf(current)" type="submit">{{ t('Renomear') }}</button>
        </form>
        <div>
          <span>{{ t('Ícone e cor') }}</span>
          <span class="grow">
            <ProfileStyle kind="symbol" :symbol="current.symbol" :color="current.color" @pick="update({ symbol: $event })" />
            <ProfileStyle kind="color" :symbol="current.symbol" :color="current.color" @pick="update({ color: $event })" />
          </span>
        </div>
        <div v-for="c in contents" :key="c.pane">
          <span>{{ c.title }}</span>
          <small class="grow">{{ c.text }}</small>
          <button type="button" :data-edit="c.pane" :disabled="model.hasChanges.value && model.editing.value !== current.id" @click="editIn(c.pane)">{{ t('Editar') }}</button>
        </div>
        <ProfileMeeting :profile="current" :view="view" @change="update({ meeting: $event })" @calendars="emit('go', 'metrics')" />
      </div>
      <small class="note">{{ t('“Editar” abre a seção já neste perfil, sem ativá-lo. O Padrão não pode ser apagado; apagar o perfil ativo volta para o Padrão.') }}</small>
    </section>

    <ProfileRules :view="view" @calendars="emit('go', 'metrics')" @change="run(() => saveSchedule($event))" />
    <p v-if="model.message.value" class="toast" role="status">{{ model.message.value }}</p>

    <NewProfile v-if="creating" :view="view" @close="creating = false" @create="add" />
    <ModalBox v-if="deleting" :title="t('Apagar o perfil “{name}”?', { name: nameOf(current) })" @close="deleting = false">
      <p class="intro">{{ current.id === view.active ? t('A página, os widgets e as URLs dele somem. Ele está ativo: as telas voltam para o Padrão.') : t('A página, os widgets e as URLs dele somem. Os arquivos de widget continuam na biblioteca.') }}</p>
      <template #actions>
        <button type="button" autofocus @click="deleting = false">{{ t('Cancelar') }}</button>
        <button type="button" class="danger" @click="remove">{{ t('Apagar') }}</button>
      </template>
    </ModalBox>
  </div>
</template>

<style scoped>
.tools { display: flex; align-items: center; gap: 8px; margin-bottom: 8px; }
.tools h3 { flex: 1; margin: 0; }
.profile { display: flex; align-items: center; gap: 12px; padding: 0 16px 0 0; }
.profile.selected { background: var(--hover); }
.pick { flex: 1; min-width: 0; display: flex; align-items: center; gap: 12px; padding: 9px 0 9px 16px; border: 0; background: none; text-align: left; white-space: normal; }
.lines > * { display: flex; flex-wrap: wrap; align-items: center; gap: 10px; }
.lines > * > :first-child { flex: 0 0 130px; }
.lines input { width: 260px; }
.grow { flex: 1; display: grid; gap: 6px; }
</style>
