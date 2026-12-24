<script setup lang="ts">
import { computed, ref } from 'vue'
import { t } from '../i18n/messages'
import { saveCalendar, type CalendarSource } from './app'
import ModalBox from './ModalBox.vue'

const props = defineProps<{ calendar: CalendarSource }>()
const emit = defineEmits<{ close: []; saved: [] }>()

const draft = ref({ ...props.calendar })
const busy = ref(false)
const error = ref('')
const valid = computed(() => /^(https?|webcal):\/\/[^/\s]/i.test(draft.value.url.trim()))

async function save() {
  busy.value = true
  error.value = ''
  try {
    await saveCalendar(draft.value)
    emit('saved')
  } catch (problem) {
    error.value = String(problem)
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <ModalBox :title="calendar.id ? t('Editar calendário') : t('Novo calendário')" @close="emit('close')">
    <form id="calendar-form" @submit.prevent="save">
      <label><b>{{ t('Endereço') }}</b><input v-model="draft.url" type="text" class="code" autofocus spellcheck="false" autocomplete="off" placeholder="https://…/basic.ics" /></label>
      <ul>
        <li><b>Google Agenda:</b> {{ t('Configurações do calendário › Integrar agenda › Endereço secreto no formato iCal.') }}</li>
        <li><b>Outlook:</b> {{ t('Configurações › Calendário › Calendários compartilhados › Publicar um calendário › link ICS.') }}</li>
        <li><b>iCloud:</b> {{ t('Compartilhar › Calendário público.') }}</li>
      </ul>
      <label><b>{{ t('Nome') }}</b><input v-model="draft.name" type="text" maxlength="60" :placeholder="t('O do próprio calendário')" /></label>
      <label class="color"><b>{{ t('Cor') }}</b><input v-model="draft.color" type="color" /></label>
      <small>{{ t('Quem tem o endereço vê os eventos: não o compartilhe. Ele fica nos ajustes do app, neste computador.') }}</small>
      <p v-if="error" class="bad" role="alert">{{ error }}</p>
    </form>
    <template #actions>
      <button type="button" @click="emit('close')">{{ t('Cancelar') }}</button>
      <button type="submit" form="calendar-form" class="primary" :disabled="!valid || busy">{{ busy ? t('Lendo…') : t('Salvar') }}</button>
    </template>
  </ModalBox>
</template>

<style scoped>
form { display: grid; gap: 14px; }
form > label { display: grid; gap: 5px; }
form > .color { justify-items: start; }
ul { margin: 0; padding-left: 18px; color: var(--dim); font-size: 12px; }
b { font-weight: 600; }
.code { font-family: Consolas, monospace; }
.bad { margin: 0; color: var(--bad); }
</style>
