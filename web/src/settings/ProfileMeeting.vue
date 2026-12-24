<script setup lang="ts">
// "Durante reuniões" no detalhe de um perfil (MeetingSettingsLine em ProfileAutomationViews.swift).
import { computed } from 'vue'
import { t } from '../i18n/messages'
import { nameOf, type Meeting, type Profile, type ProfilesView } from './profiles'

const props = defineProps<{ profile: Profile; view: ProfilesView }>()
const emit = defineEmits<{ change: [meeting: Meeting]; calendars: [] }>()

const ACTIONS: [Meeting['action'], string][] = [['none', 'Nada muda'], ['calm', 'Menos movimento'], ['switchProfile', 'Trocar de perfil'], ['pause', 'Pausar o papel de parede']]
const HINTS: Record<Meeting['action'], string> = {
  none: '',
  calm: 'Conta como reunião um evento com hora marcada e “ocupado” (dia inteiro e “livre” não contam). Os Céus tiram os eventos raros e os raios e acalmam o vento; para qualquer página, use Pausar.',
  switchProfile: 'Ao acabar a reunião, volta sozinho para o perfil de antes. O “Durante reuniões” do outro perfil não vale nessa hora.',
  pause: 'As telas param de animar e voltam sozinhas quando a reunião acaba (reuniões coladas contam como uma só).',
}

const meeting = computed(() => props.profile.meeting)
const others = computed(() => props.view.profiles.filter((p) => p.id !== props.profile.id))
/** Os escolhidos continuam na lista mesmo se o calendário saiu. */
const names = computed(() => [...new Set([...props.view.calendars, ...meeting.value.calendars])].sort((a, b) => a.localeCompare(b)))

const value = (event: Event) => (event.target as HTMLSelectElement).value
const update = (change: Partial<Meeting>) => emit('change', { ...meeting.value, ...change })
function setAction(action: Meeting['action']) {
  const target = others.value.find((p) => p.id === meeting.value.targetProfile) ?? others.value[0]
  update({ action, ...(action === 'switchProfile' && { targetProfile: target?.id }) })
}
function flip(name: string) {
  const chosen = meeting.value.calendars
  update({ calendars: chosen.includes(name) ? chosen.filter((c) => c !== name) : [...chosen, name] })
}
</script>

<template>
  <div>
    <label for="meeting">{{ t('Durante reuniões') }}</label>
    <span class="grow">
      <span class="choices">
        <select id="meeting" :value="meeting.action" @change="setAction(value($event) as Meeting['action'])">
          <option v-for="[action, text] in ACTIONS" :key="action" :value="action" :disabled="action === 'switchProfile' && !others.length">{{ t(text) }}</option>
        </select>
        <select v-if="meeting.action === 'switchProfile'" :value="meeting.targetProfile ?? ''" :aria-label="t('Perfil')" @change="update({ targetProfile: value($event) })">
          <option value="" disabled>{{ t('Escolha o perfil') }}</option>
          <option v-for="p in others" :key="p.id" :value="p.id">{{ nameOf(p) }}</option>
        </select>
      </span>
      <template v-if="meeting.action !== 'none'">
        <span v-if="names.length" class="choices" role="group" :aria-label="t('Calendários')">
          <button type="button" :aria-pressed="!meeting.calendars.length" @click="update({ calendars: [] })">{{ t('Todos') }}</button>
          <button v-for="name in names" :key="name" type="button" :aria-pressed="meeting.calendars.includes(name)" @click="flip(name)">{{ name }}</button>
        </span>
        <span v-if="!view.calendars.length" class="choices">
          <small class="warn">{{ t('Sem um calendário em Monitoramento, o DeskWeb não vê as reuniões.') }}</small>
          <button type="button" @click="emit('calendars')">{{ t('Adicionar calendário…') }}</button>
        </span>
        <small>{{ t(HINTS[meeting.action]) }}</small>
      </template>
    </span>
  </div>
</template>

<style scoped>
.grow { flex: 1; display: grid; gap: 8px; }
.choices { display: flex; flex-wrap: wrap; align-items: center; gap: 6px; }
button[aria-pressed='true'] { background: var(--accent); border-color: var(--accent); color: var(--on-accent); }
.warn { color: var(--warn); }
</style>
