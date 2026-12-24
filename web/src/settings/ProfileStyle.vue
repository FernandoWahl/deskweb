<script setup lang="ts">
// Escolha do ícone ou da cor de um perfil.
import { t } from '../i18n/messages'
import { COLORS, SYMBOLS } from './profiles'
import ProfileIcon from './ProfileIcon.vue'

defineProps<{ kind: 'symbol' | 'color'; symbol: string; color: string }>()
defineEmits<{ pick: [value: string] }>()
</script>

<template>
  <span v-if="kind === 'symbol'" class="choices" role="group" :aria-label="t('Ícone')">
    <button v-for="(_, id) in SYMBOLS" :key="id" type="button" :aria-label="id" :aria-pressed="id === symbol" @click="$emit('pick', id)">
      <ProfileIcon :symbol="id" :color="id === symbol ? color : 'gray'" :size="22" />
    </button>
  </span>
  <span v-else class="choices" role="group" :aria-label="t('Cor')">
    <button v-for="(hex, id) in COLORS" :key="id" type="button" :aria-label="id" :aria-pressed="id === color" @click="$emit('pick', id)">
      <span class="dot" :style="{ background: hex }" />
    </button>
  </span>
</template>

<style scoped>
.choices { display: flex; gap: 2px; }
button { display: grid; place-items: center; padding: 3px; border: 2px solid transparent; border-radius: 8px; background: none; }
button[aria-pressed='true'] { border-color: var(--text); }
button[aria-pressed='false'] .profile-icon { opacity: 0.55; }
.dot { width: 16px; height: 16px; border-radius: 50%; }
</style>
