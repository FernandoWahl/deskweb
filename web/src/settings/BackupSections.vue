<script setup lang="ts">
// Lista das partes de um backup, com a quantidade de itens. Parte vazia não se guarda nem se restaura.
import { computed } from 'vue'
import { t } from '../i18n/messages'
import type { BackupCounts } from './app'

const props = defineProps<{ counts: BackupCounts }>()
const selection = defineModel<string[]>({ required: true })

const SECTIONS = [
  { id: 'profiles', icon: '\ue716', title: 'Perfis', detail: 'Cena, cidade, widgets na mesa, telas e regras de troca.' },
  { id: 'wallpapers', icon: '\ue91b', title: 'Papéis de parede', detail: 'As cenas instaladas e as que você criou.' },
  { id: 'widgets', icon: '\ue80a', title: 'Widgets', detail: 'Os da galeria e os seus.' },
  { id: 'records', icon: '\ue73a', title: 'Registros dos widgets', detail: 'O que você anotou neles, como água, hábitos e remédios.' },
  { id: 'settings', icon: '\ue713', title: 'Ajustes do app', detail: 'Monitoramento, energia, idioma, agentes e atualizações.' },
  { id: 'accounts', icon: '\ue77b', title: 'Contas', detail: 'GitHub, GitLab, Kanbanize, ntfy e calendários, com as chaves de acesso.' },
]
const sections = computed(() => SECTIONS.filter((s) => s.id in props.counts))
</script>

<template>
  <div class="card list">
    <label v-for="s in sections" :key="s.id" :class="{ off: counts[s.id] === 0 }">
      <input v-model="selection" type="checkbox" :value="s.id" :disabled="counts[s.id] === 0" />
      <span class="icon" aria-hidden="true">{{ s.icon }}</span>
      <span class="text">{{ t(s.title) }}<small>{{ t(s.detail) }}</small></span>
      <small v-if="counts[s.id] != null">{{ counts[s.id] }}</small>
    </label>
  </div>
</template>

<style scoped>
label { display: flex; align-items: center; gap: 14px; }
.icon { color: var(--accent); }
.text { flex: 1; }
.off { opacity: 0.55; }
</style>
