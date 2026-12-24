<script setup lang="ts">
import { computed } from 'vue'
import { t } from '../i18n/messages'
import { openWallpapersFolder, openWidgetsFolder } from './app'
import CodeBlock from './CodeBlock.vue'
import type { Guide } from './guides'

const props = defineProps<{ guide: Guide }>()
defineEmits<{ go: [pane: string] }>()

const isWallpaper = computed(() => props.guide.link.pane === 'wallpapers')
const withFolder = (text: string) => text.replace('%@', '%APPDATA%\\app.deskweb.desktop\\widgets')
const openFolder = () => void (isWallpaper.value ? openWallpapersFolder() : openWidgetsFolder())
</script>

<template>
  <div class="stack guide">
    <div>
      <p class="intro">{{ t(guide.intro) }}</p>
      <p class="card notice">{{ t(guide.notice) }}</p>
      <button type="button" @click="$emit('go', guide.link.pane)">{{ t(guide.link.label) }}</button>
      <button type="button" @click="openFolder">{{ isWallpaper ? t('Abrir pasta dos papéis de parede') : t('Abrir pasta') }}</button>
    </div>
    <section v-for="section in guide.sections" :key="section.title">
      <h3>{{ t(section.title) }}</h3>
      <template v-for="(block, i) in section.blocks" :key="i">
        <p v-if="'text' in block">{{ t(block.text) }}</p>
        <ol v-else-if="'steps' in block">
          <li v-for="item in block.steps" :key="item">{{ withFolder(t(item)) }}</li>
        </ol>
        <ul v-else-if="'bullets' in block">
          <li v-for="item in block.bullets" :key="item">{{ t(item) }}</li>
        </ul>
        <dl v-else-if="'fields' in block" class="card list">
          <div v-for="[name, detail] in block.fields" :key="name">
            <dt>{{ t(name) }}</dt>
            <dd>{{ t(detail) }}</dd>
          </div>
        </dl>
        <CodeBlock v-else :code="block.code" />
      </template>
    </section>
  </div>
</template>

<style scoped>
.guide { user-select: text; }
button + button { margin-left: 8px; }
.notice { margin: 12px 0; padding: 11px 16px; }
section > * + * { margin-top: 10px; }
section > p, li, dd { color: var(--dim); }
section > p { margin-bottom: 0; }
ol, ul { margin-bottom: 0; padding-left: 22px; }
li + li { margin-top: 6px; }
dl { margin-bottom: 0; }
dl > div { display: grid; grid-template-columns: 170px minmax(0, 1fr); gap: 12px; padding: 8px 16px; }
dt { font: 12.5px/1.5 'Cascadia Mono', Consolas, monospace; overflow-wrap: anywhere; }
dd { margin: 0; overflow-wrap: anywhere; }
</style>
