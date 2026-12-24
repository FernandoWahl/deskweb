<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { setFormat } from '../i18n/format'
import { t } from '../i18n/messages'
import { closeWindow, openNewsPage, readNews, readSettings } from './app'
import { parseNotes } from './notes'
import './style.css'

const news = ref<{ version: string; notes: string } | null>(null)
const blocks = computed(() => parseNotes(news.value?.notes ?? ''))

onMounted(async () => {
  const { format } = await readSettings()
  setFormat(format)
  document.documentElement.lang = format.locale
  news.value = await readNews()
})
</script>

<template>
  <div v-if="news" class="news">
    <header>
      <img :src="'icon.png'" alt="" width="40" height="40" />
      <div>
        <h1>DeskWeb {{ news.version }}</h1>
        <small>{{ t('O que há de novo nesta versão') }}</small>
      </div>
    </header>
    <div class="notes">
      <p v-if="!blocks.length">{{ t('Ajustes internos.') }}</p>
      <component :is="block.kind === 'heading' ? 'h2' : 'p'" v-for="(block, i) in blocks" :key="i" :class="block.kind">
        <component :is="part.bold ? 'strong' : 'span'" v-for="(part, j) in block.parts" :key="j">{{ part.text }}</component>
      </component>
    </div>
    <footer>
      <button type="button" @click="openNewsPage">{{ t('Ver no GitHub') }}</button>
      <button type="button" class="primary" autofocus @click="closeWindow">{{ t('Fechar') }}</button>
    </footer>
  </div>
</template>

<style scoped>
.news { display: flex; flex-direction: column; height: 100vh; }
header { display: flex; align-items: center; gap: 12px; padding: 20px; border-bottom: 1px solid var(--line); }
h1 { padding: 0; }
.notes { flex: 1; overflow-y: auto; padding: 12px 20px 20px; user-select: text; }
.notes h2 { margin-top: 12px; }
.notes p { margin: 6px 0 0; color: var(--dim); }
.notes .bullet { position: relative; padding-left: 16px; color: var(--text); }
.notes .bullet::before { content: '•'; position: absolute; left: 2px; color: var(--dim); }
footer { display: flex; justify-content: space-between; padding: 14px 20px; border-top: 1px solid var(--line); }
</style>
