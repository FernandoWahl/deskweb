<script setup lang="ts">
import { computed, ref } from 'vue'
import { t } from '../i18n/messages'
import ModalBox from './ModalBox.vue'
import ProfileIcon from './ProfileIcon.vue'
import ProfileStyle from './ProfileStyle.vue'
import { nameOf, type ProfilesView } from './profiles'

const props = defineProps<{ view: ProfilesView }>()
const emit = defineEmits<{ close: []; create: [profile: { name: string; symbol: string; color: string; source?: string; activate: boolean }] }>()

const name = ref('')
const symbol = ref('briefcase')
const color = ref('blue')
const start = ref<'active' | 'blank' | 'other'>('active')
const other = ref(props.view.active)
const activate = ref(true)
const active = computed(() => nameOf(props.view.profiles.find((p) => p.id === props.view.active)))

function create() {
  const source = { active: props.view.active, blank: undefined, other: other.value }[start.value]
  emit('create', { name: name.value.trim(), symbol: symbol.value, color: color.value, source, activate: activate.value })
}
</script>

<template>
  <ModalBox :title="t('Novo perfil')" @close="emit('close')">
    <form id="new-profile" class="form" @submit.prevent="create">
      <p class="head"><ProfileIcon :symbol="symbol" :color="color" :size="40" />{{ t('Página, widgets e URLs próprios, que trocam juntos.') }}</p>
      <label for="new-name">{{ t('Nome') }}</label>
      <input id="new-name" v-model="name" type="text" maxlength="60" :placeholder="t('Trabalho, Pessoal, Foco…')" autofocus />
      <span>{{ t('Ícone') }}</span>
      <ProfileStyle kind="symbol" :symbol="symbol" :color="color" @pick="symbol = $event" />
      <span>{{ t('Cor') }}</span>
      <ProfileStyle kind="color" :symbol="symbol" :color="color" @pick="color = $event" />
      <fieldset>
        <legend>{{ t('Começar de') }}</legend>
        <label><input v-model="start" type="radio" value="active" />{{ t('Uma cópia do perfil ativo ({name})', { name: active }) }}</label>
        <label><input v-model="start" type="radio" value="blank" />{{ t('Em branco: Céu ao vivo, sem widgets e sem URLs') }}</label>
        <label><input v-model="start" type="radio" value="other" />{{ t('Uma cópia de outro perfil') }}</label>
        <select v-if="start === 'other'" v-model="other" :aria-label="t('Perfil')">
          <option v-for="p in view.profiles" :key="p.id" :value="p.id">{{ nameOf(p) }}</option>
        </select>
      </fieldset>
      <label class="wide"><input v-model="activate" type="checkbox" /> {{ t('Ativar ao criar') }}</label>
    </form>
    <template #actions>
      <button type="button" @click="emit('close')">{{ t('Cancelar') }}</button>
      <button type="submit" form="new-profile" class="primary" :disabled="!name.trim()">{{ t('Criar perfil') }}</button>
    </template>
  </ModalBox>
</template>

<style scoped>
.form { display: grid; grid-template-columns: auto 1fr; gap: 14px; align-items: center; }
.head, fieldset, .wide { grid-column: 1 / -1; }
.head { display: flex; align-items: center; gap: 12px; margin: 0; color: var(--dim); }
fieldset { display: grid; gap: 8px; margin: 0; padding: 14px 0 0; border: 0; border-top: 1px solid var(--line); }
legend { float: left; width: 100%; padding: 0; font-weight: 600; }
fieldset select { justify-self: start; margin-left: 22px; }
input[type='radio'], input[type='checkbox'] { margin: 0 8px 0 0; vertical-align: -1px; }
</style>
