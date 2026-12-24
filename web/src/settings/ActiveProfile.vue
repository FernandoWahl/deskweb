<script setup lang="ts">
// No alto do menu lateral: o perfil ativo, com troca rápida.
import { computed } from 'vue'
import { t } from '../i18n/messages'
import type { Model } from './model'
import ProfileIcon from './ProfileIcon.vue'
import { nameOf } from './profiles'

const props = defineProps<{ model: Model }>()
const emit = defineEmits<{ go: [pane: string] }>()
const view = computed(() => props.model.profiles.value!)
const active = computed(() => view.value.profiles.find((p) => p.id === view.value.active)!)

function pick(event: Event) {
  const select = event.target as HTMLSelectElement
  if (select.value) void props.model.activate(select.value)
  else emit('go', 'profiles')
  select.value = view.value.active
}
</script>

<template>
  <label class="active">
    <small>{{ t('Perfil ativo') }}</small>
    <ProfileIcon :symbol="active.symbol" :color="active.color" :size="20" />
    <select :value="view.active" @change="pick">
      <option v-for="p in view.profiles" :key="p.id" :value="p.id">{{ nameOf(p) }}</option>
      <option value="">{{ t('Editar perfis…') }}</option>
    </select>
  </label>
</template>

<style scoped>
.active { position: relative; display: block; padding: 0 16px 10px; }
.active small { margin-bottom: 4px; }
.active select { width: 100%; padding-left: 34px; font-weight: 600; }
.active .profile-icon { position: absolute; left: 24px; bottom: 16px; pointer-events: none; z-index: 1; }
</style>
