<script setup lang="ts">
import { computed } from 'vue'
import { t } from '../i18n/messages'
import { exportWidget, openGallerySource, openWidgetFile, showWidgetFile } from './app'
import { badgeOf, CATEGORIES, hasUpdate, isInstalled, nameOf, summaryOf, usesNetwork, type CatalogItem, type GalleryEntry } from './gallery'
import WidgetPreview from './WidgetPreview.vue'

const props = defineProps<{ item: CatalogItem; message: string }>()
const emit = defineEmits<{ back: []; install: [entry: GalleryEntry]; update: [entry: GalleryEntry]; remove: []; place: []; message: [text: string] }>()

const entry = computed(() => props.item.entry)
const local = computed(() => props.item.local)
const manifest = computed(() => local.value?.manifest)
const byline = computed(() => {
  const author = entry.value?.author ?? manifest.value?.author ?? entry.value?.github ?? manifest.value?.github
  return [entry.value ? t(CATEGORIES[entry.value.category] ?? '') : t('Criado ou importado por você'), author && t('por {author}', { author })].filter(Boolean).join(' · ')
})

const facts = computed(() => {
  const list: [string, string][] = []
  if (entry.value) {
    const { version, status } = entry.value
    list.push(['Versão', status.version && status.version !== version ? t('{version} · você tem a {installed}', { version, installed: status.version }) : version])
  }
  if (manifest.value) {
    const { default: size, min, max } = manifest.value.size
    list.push(['Tamanho', t('{w}×{h} · {minW}×{minH} a {maxW}×{maxH}', { w: size.w, h: size.h, minW: min.w, minH: min.h, maxW: max.w, maxH: max.h })])
  } else if (entry.value) list.push(['Tamanho', t('{w} × {h} quadros', { w: entry.value.size[0] ?? 1, h: entry.value.size[1] ?? 1 })])
  list.push(['Internet', usesNetwork(props.item) ? t('Usa: busca dados na internet direto da página') : t('Não usa')])
  if (local.value) {
    const { screens, file } = local.value
    list.push(['Nas telas', screens === 0 ? t('Em nenhuma tela') : screens === 1 ? t('Em 1 tela') : t('Em {screens} telas', { screens })])
    list.push(['Arquivo', entry.value?.status.edited ? t('{file} · você mudou depois de instalar', { file }) : file])
  }
  list.push(['Opções', t('Ajustadas em cada tela, em Widgets')])
  return list
})

async function run(action: () => Promise<string | void>) {
  try {
    emit('message', (await action()) ?? '')
  } catch (error) {
    emit('message', t('Não deu certo: {error}', { error: String(error) }))
  }
}
const save = () =>
  run(async () => {
    const path = await exportWidget(local.value!.id)
    return path ? t('Exportado para {path}.', { path }) : undefined
  })
</script>

<template>
  <button type="button" class="back" @click="emit('back')"><span class="icon" aria-hidden="true">&#xE76B;</span>{{ t('Galeria de widgets') }}</button>
  <p v-if="message" class="intro" role="status">{{ message }}</p>
  <div class="detail">
    <WidgetPreview :url="entry?.preview" :height="240" />
    <div class="about">
      <span>
        <span class="badge" :class="badgeOf(item).kind">{{ t(badgeOf(item).text) }}</span>
        <span v-if="usesNetwork(item)" class="badge">{{ t('Usa a internet') }}</span>
      </span>
      <h2>{{ nameOf(item) }}</h2>
      <small>{{ byline }}</small>
      <p :class="{ bad: local?.error }">{{ summaryOf(item) }}</p>
      <p v-if="entry && hasUpdate(item) && entry.changes" class="card changes">{{ t('Novo na {version}: {changes}', { version: entry.version, changes: entry.changes }) }}</p>
      <div class="buttons">
        <template v-if="entry">
          <span v-if="entry.busy">{{ t('Baixando…') }}</span>
          <button v-else-if="!isInstalled(item)" type="button" class="primary" @click="emit('install', entry)">{{ t('Instalar') }}</button>
          <button v-else-if="hasUpdate(item)" type="button" class="primary" @click="emit('update', entry)">{{ t('Atualizar para {version}', { version: entry.version }) }}</button>
        </template>
        <button v-if="manifest" type="button" :class="{ primary: !hasUpdate(item) }" @click="emit('place')">{{ t('Pôr nas telas…') }}</button>
        <button v-if="local" type="button" @click="emit('remove')">{{ t('Apagar…') }}</button>
      </div>
      <div class="buttons">
        <template v-if="local">
          <button type="button" @click="run(() => openWidgetFile(local!.id))">{{ t('Editar no app padrão') }}</button>
          <button type="button" @click="run(() => showWidgetFile(local!.id))">{{ t('Mostrar no Explorador') }}</button>
          <button type="button" @click="save">{{ t('Exportar…') }}</button>
        </template>
        <button v-if="entry" type="button" @click="run(() => openGallerySource(entry!.id))">{{ local ? t('Ver código na galeria') : t('Ver código') }}</button>
      </div>
    </div>
  </div>
  <dl class="card">
    <template v-for="[label, value] in facts" :key="label"><dt>{{ t(label) }}</dt><dd>{{ value }}</dd></template>
  </dl>
</template>

<style scoped>
.back { align-self: flex-start; display: flex; align-items: center; gap: 6px; }
.back .icon { font-size: 11px; }
.detail { display: grid; grid-template-columns: 280px minmax(0, 1fr); gap: 20px; }
.about { display: grid; gap: 8px; align-content: start; }
.about p { margin: 0; user-select: text; }
h2 { font-size: 17px; }
.bad { color: var(--bad); }
.changes { padding: 8px 12px; border-color: var(--warn); }
.buttons { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; }
dl { display: grid; grid-template-columns: 110px minmax(0, 1fr); gap: 8px 12px; margin: 0; padding: 12px 16px; }
dt { color: var(--dim); }
dd { margin: 0; overflow-wrap: anywhere; user-select: text; }
</style>
