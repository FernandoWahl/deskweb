<script setup lang="ts">
// No alto das telas que são por perfil: qual está sendo editado, com troca.
import { computed } from 'vue'
import { t } from '../i18n/messages'
import type { Model } from './model'
import ProfileIcon from './ProfileIcon.vue'
import { COLORS, nameOf } from './profiles'

const props = defineProps<{ model: Model }>()
const view = computed(() => props.model.profiles.value!)
const profile = computed(() => view.value.profiles.find((p) => p.id === props.model.editing.value))
const isActive = computed(() => props.model.editing.value === view.value.active)
</script>

<template>
  <div v-if="profile" class="banner" :style="{ '--tint': COLORS[profile.color] }">
    <ProfileIcon :symbol="profile.symbol" :color="profile.color" :size="22" />
    <span>{{ isActive ? t('Você está editando o perfil {name}, que está ativo. Os outros perfis não mudam.', { name: nameOf(profile) }) : t('Você está editando o perfil {name}, que não está ativo: as telas só mudam ao ativá-lo.', { name: nameOf(profile) }) }}</span>
    <button v-if="!isActive" type="button" @click="model.activate(profile.id)">{{ t('Ativar') }}</button>
    <select
      :value="profile.id" :aria-label="t('Editar outro perfil sem ativá-lo')" :disabled="model.hasChanges.value"
      :title="model.hasChanges.value ? t('Salve ou reverta as alterações antes de trocar de perfil.') : t('Editar outro perfil sem ativá-lo')"
      @change="model.editProfile(($event.target as HTMLSelectElement).value)"
    >
      <option v-for="p in view.profiles" :key="p.id" :value="p.id">{{ nameOf(p) }}</option>
    </select>
  </div>
</template>

<style scoped>
.banner { display: flex; align-items: center; gap: 10px; margin-bottom: 18px; padding: 10px; border: 1px solid color-mix(in srgb, var(--tint) 40%, transparent); border-radius: 8px; background: color-mix(in srgb, var(--tint) 12%, transparent); }
.banner > span:nth-child(2) { flex: 1; }
select { max-width: 150px; }
</style>
