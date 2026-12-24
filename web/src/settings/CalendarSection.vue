<script setup lang="ts">
// Ajustes › Monitoramento › Agenda (AgendaSection em MetricsPane.swift). No Windows, cada calendário vem do endereço
// .ics dele; a lista vale na hora, e o interruptor, ao salvar.
import { ref } from 'vue'
import { t } from '../i18n/messages'
import { readCalendars, removeCalendar, type CalendarRow, type CalendarSource } from './app'
import CalendarEditor from './CalendarEditor.vue'
import ModalBox from './ModalBox.vue'
import { useRefresh } from './widgets'

const props = defineProps<{ saved: boolean }>()
const on = defineModel<boolean>({ required: true })
const COLORS = ['#0a78d6', '#2e8b45', '#d9730d', '#8a4fc8', '#d13438', '#218a8a']

const calendars = ref<CalendarRow[]>([])
const editing = ref<CalendarSource>()
const removing = ref<CalendarSource>()
const error = ref('')
const refresh = async () => (calendars.value = await readCalendars())
useRefresh(refresh)

const add = () => (editing.value = { id: '', name: '', url: '', color: COLORS[calendars.value.length % COLORS.length]! })
async function finish() {
  // Quem acaba de pôr o primeiro quer ver a agenda.
  if (!calendars.value.length) on.value = true
  editing.value = undefined
  await refresh()
}
async function remove(id: string) {
  removing.value = undefined
  error.value = ''
  try {
    await removeCalendar(id)
  } catch (problem) {
    error.value = t('Não deu certo: {error}', { error: String(problem) })
  }
  await refresh()
}
function state({ events, problem }: CalendarRow) {
  if (problem) return problem
  if (events != null) return t('agora: {n} eventos nos próximos 7 dias', { n: events })
  return props.saved ? t('Lendo…') : ''
}
</script>

<template>
  <section>
    <h3>{{ t('Agenda') }}</h3>
    <div class="card list">
      <div class="row">
        <span class="icon" aria-hidden="true">&#xe787;</span>
        <div class="label">
          <label for="calendar">{{ t('Calendários') }}</label>
          <small>{{ t('Eventos de hoje até 7 dias à frente, dos calendários abaixo (Google, Outlook, iCloud…).') }}</small>
          <small v-if="on && !calendars.length" class="warn">{{ t('Adicione um calendário para ver seus eventos.') }}</small>
          <small v-else-if="on && !saved">{{ t('Clique em Salvar para começar.') }}</small>
        </div>
        <input id="calendar" v-model="on" type="checkbox" role="switch" />
      </div>
      <div v-for="row in calendars" :key="row.source.id" class="row">
        <span class="dot" :style="{ background: row.source.color }" aria-hidden="true" />
        <div class="label">
          <strong>{{ row.source.name }}</strong>
          <small v-if="state(row)" :class="{ warn: row.problem }">{{ state(row) }}</small>
        </div>
        <button type="button" @click="editing = { ...row.source }">{{ t('Editar') }}</button>
        <button type="button" class="icon plain" :title="t('Remover')" :aria-label="`${t('Remover')} ${row.source.name}`" @click="removing = row.source">&#xe74d;</button>
      </div>
      <div class="row"><button type="button" data-add="calendar" @click="add">{{ t('Adicionar calendário…') }}</button></div>
    </div>
    <p v-if="error" class="bad" role="alert">{{ error }}</p>
    <small class="note">{{ t('Só a página padrão, onde ficam os widgets, recebe estes dados; páginas por URL, não. Widgets com acesso à internet também os veem: instale só os que você confia.') }}</small>

    <CalendarEditor v-if="editing" :calendar="editing" @close="editing = undefined" @saved="finish" />
    <ModalBox v-if="removing" :title="t('Remover “{name}”?', { name: removing.name })" @close="removing = undefined">
      <p>{{ t('Os eventos dele saem dos widgets e deixam de contar nos perfis. O calendário em si não muda.') }}</p>
      <template #actions>
        <button type="button" autofocus @click="removing = undefined">{{ t('Cancelar') }}</button>
        <button type="button" class="danger" @click="remove(removing.id)">{{ t('Remover') }}</button>
      </template>
    </ModalBox>
  </section>
</template>

<style scoped>
.label { flex: 1; min-width: 0; }
.row > .icon { font-size: 18px; color: var(--accent); }
.row > .icon.plain { border: 0; background: none; color: var(--dim); font-size: 14px; }
label { font-weight: 600; }
.dot { flex: 0 0 12px; height: 12px; margin: 0 3px; border-radius: 50%; }
.warn { color: var(--warn); }
.bad { color: var(--bad); }
</style>
