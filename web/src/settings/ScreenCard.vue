<script setup lang="ts">
// O que vale numa tela: apelido, perfil e, no perfil em edição, o que ela mostra (ScreensPane.swift).
import { computed, useId } from 'vue'
import { t } from '../i18n/messages'
import type { ContentKind } from './app'
import MediaField from './MediaField.vue'
import type { Model } from './model'
import { nameOf } from './profiles'
import SegmentedControl from './SegmentedControl.vue'
import UrlField from './UrlField.vue'

const props = defineProps<{ model: Model; screen: { id: string; name: string }; title: string; meta: string }>()
const emit = defineEmits<{ go: [pane: string] }>()

const draft = computed(() => props.model.draft.value!)
const profiles = computed(() => props.model.profiles.value!.profiles)
const id = computed(() => props.screen.id)
const field = useId()

const alias = computed({
  get: () => draft.value.screenAliases[id.value] ?? '',
  set: (text) => put(draft.value.screenAliases, text.trimStart()),
})
const profile = computed({
  get: () => (profiles.value.some((p) => p.id === draft.value.screenProfiles[id.value]) ? draft.value.screenProfiles[id.value]! : ''),
  set: (chosen) => put(draft.value.screenProfiles, chosen),
})
/** O perfil fixo da tela, quando o que se edita aqui não vale para ela. */
const other = computed(() => (profile.value && profile.value !== props.model.editing.value ? profiles.value.find((p) => p.id === profile.value) : undefined))

const url = computed({ get: () => draft.value.urls[id.value] ?? '', set: (text) => put(draft.value.urls, text) })
const media = computed(() => draft.value.contents[id.value]?.media ?? [])
const kind = computed<ContentKind>({
  get: () => draft.value.contents[id.value]?.kind ?? (url.value || draft.value.defaultURL ? 'site' : 'wallpaper'),
  set: (kind) => (draft.value.contents[id.value] = { kind, media: media.value }),
})
const KINDS = computed(() => [
  { value: 'wallpaper' as const, label: t('Papel de parede') },
  { value: 'media' as const, label: t('Fotos e vídeos') },
  { value: 'site' as const, label: t('Site') },
  { value: 'none' as const, label: t('Nada') },
])

function put(map: Record<string, string>, text: string) {
  if (text) map[id.value] = text
  else delete map[id.value]
}

async function editOther() {
  const target = other.value!.id
  if (props.model.hasChanges.value) await props.model.save()
  await props.model.editProfile(target)
}
</script>

<template>
  <div class="card list">
    <div class="line" :title="screen.id">
      <strong>{{ title }}</strong>
      <span class="badge">{{ meta }}</span>
      <span class="end"><slot /></span>
    </div>
    <div class="line">
      <label :for="`${field}-alias`">{{ t('Apelido') }}</label>
      <input :id="`${field}-alias`" v-model="alias" data-alias class="end" type="text" maxlength="40" :placeholder="screen.name" />
    </div>
    <div class="line">
      <label :for="`${field}-profile`">{{ t('Perfil desta tela') }}</label>
      <select :id="`${field}-profile`" v-model="profile" data-profile class="end">
        <option value="">{{ t('Seguir o perfil ativo') }}</option>
        <option v-for="p in profiles" :key="p.id" :value="p.id">{{ nameOf(p) }}</option>
      </select>
    </div>
    <div v-if="other" class="line">
      <span class="dim">{{ t('O que ela mostra vem do perfil “{name}”.', { name: nameOf(other) }) }}</span>
      <button class="end" type="button" data-edit-other @click="editOther">{{ model.hasChanges.value ? t('Salvar e editar esse perfil') : t('Editar esse perfil') }}</button>
    </div>
    <div v-else class="content-of">
      <div class="line">
        <span>{{ t('O que ela mostra') }}</span>
        <SegmentedControl v-model="kind" class="end" :label="t('O que ela mostra')" :choices="KINDS" />
      </div>
      <div v-if="kind === 'wallpaper'" class="line">
        <span class="dim">{{ t('O papel de parede do perfil, com os widgets.') }}</span>
        <button class="end" type="button" @click="emit('go', 'wallpapers')">{{ t('Escolher papel de parede…') }}</button>
      </div>
      <MediaField v-else-if="kind === 'media'" label="Só nesta tela, com os widgets por cima" :paths="media" @change="draft.contents[id] = { kind: 'media', media: $event }" />
      <template v-else-if="kind === 'site'">
        <UrlField v-model="url" :label="`URL: ${title}`" :placeholder="t('Usa o site padrão')" />
        <small v-if="!url && !draft.defaultURL">{{ t('Sem endereço, a tela continua no papel de parede.') }}</small>
      </template>
      <span v-else class="dim">{{ t('O DeskWeb não aparece nesta tela: fica o papel de parede do Windows.') }}</span>
    </div>
  </div>
</template>

<style scoped>
.line { display: flex; align-items: center; gap: 8px; }
.end { margin-left: auto; }
input.end, select.end { width: 260px; }
.content-of { display: flex; flex-direction: column; gap: 12px; }
.dim { color: var(--dim); }
</style>
