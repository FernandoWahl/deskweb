<script setup lang="ts">
// "Trocar o perfil sozinho": regras de Wi-Fi (acima de tudo) e de horário.
import { computed } from 'vue'
import { currentFormat } from '../i18n/format'
import { t } from '../i18n/messages'
import { openPlace } from './app'
import { clock, minutesOf, nameOf, weekdays, whyText, type ProfilesView, type Schedule } from './profiles'

const props = defineProps<{ view: ProfilesView }>()
const emit = defineEmits<{ change: [schedule: Schedule]; calendars: [] }>()

const plan = computed(() => props.view.schedule)
const days = computed(() => weekdays(currentFormat.value.locale, currentFormat.value.firstWeekday))
const skipsHolidays = computed(() => plan.value.rules.some((r) => r.skipHolidays))
/** O escolhido continua na lista mesmo se o calendário saiu. */
const calendars = computed(() => [...new Set([...props.view.calendars, plan.value.holidayCalendar ?? ''])].filter(Boolean).sort((a, b) => a.localeCompare(b)))
const why = computed(() => whyText(props.view))
const newId = () => crypto.randomUUID()

/** Muda uma cópia: a tela só troca quando o app responde. */
function edit(change: (plan: Schedule) => void) {
  const next = JSON.parse(JSON.stringify(plan.value)) as Schedule
  change(next)
  emit('change', next)
}
const text = (event: Event) => (event.target as HTMLInputElement | HTMLSelectElement).value

function addWifi() {
  const current = props.view.wifi.name ?? ''
  const used = plan.value.wifiRules.some((r) => r.ssid === current)
  edit((p) => p.wifiRules.push({ id: newId(), ssid: used ? '' : current, profileID: props.view.active }))
}
const addTime = () => edit((p) => p.rules.push({ id: newId(), profileID: props.view.active, weekdays: [2, 3, 4, 5, 6], start: 540, end: 1080, skipHolidays: false }))
function flipDay(index: number, day: number) {
  edit((p) => {
    const rule = p.rules[index]!
    rule.weekdays = rule.weekdays.includes(day) ? rule.weekdays.filter((d) => d !== day) : [...rule.weekdays, day].sort((a, b) => a - b)
  })
}
function setTime(event: Event, index: number, field: 'start' | 'end') {
  if (text(event)) edit((p) => (p.rules[index]![field] = minutesOf(text(event))))
}
function overlapNote(id: string) {
  const winner = plan.value.rules.find((r) => r.id === props.view.overlaps.find((o) => o.loser === id)?.winner)
  if (!winner) return ''
  const name = nameOf(props.view.profiles.find((p) => p.id === winner.profileID))
  return t('No trecho em comum vale “{name}” ({start}–{end}), a regra mais curta', { name, start: clock(winner.start), end: clock(winner.end) })
}
</script>

<template>
  <section>
    <div class="row">
      <h3 id="rules-title">{{ t('Trocar o perfil sozinho') }}</h3>
      <input id="rules-on" type="checkbox" role="switch" aria-labelledby="rules-title" :checked="plan.enabled" @change="edit((p) => (p.enabled = !p.enabled))" />
    </div>
    <small>{{ t('Pelo Wi-Fi conectado e pelo horário. Se você trocar o perfil à mão, sua escolha vale até mudar de rede ou uma regra começar ou terminar.') }}</small>
    <div v-if="plan.enabled" class="card list rules">
      <div>
        <div class="row">
          <span><strong>Wi-Fi</strong> <small class="inline">{{ t('vale acima das regras de horário') }}</small></span>
          <button type="button" data-add="wifi" @click="addWifi">{{ t('Adicionar rede') }}</button>
        </div>
        <div v-for="(rule, index) in plan.wifiRules" :key="rule.id" class="rule">
          <span class="icon" aria-hidden="true" :class="{ on: rule.ssid && rule.ssid === view.wifi.name }">&#xE701;</span>
          <input type="text" :value="rule.ssid" :placeholder="t('Nome da rede')" :aria-label="t('Nome da rede')" @change="edit((p) => (p.wifiRules[index]!.ssid = text($event).trim()))" />
          <span aria-hidden="true">→</span>
          <select :value="rule.profileID" :aria-label="t('Perfil')" @change="edit((p) => (p.wifiRules[index]!.profileID = text($event)))">
            <option v-for="p in view.profiles" :key="p.id" :value="p.id">{{ nameOf(p) }}</option>
          </select>
          <button type="button" class="icon remove" :aria-label="t('Apagar')" :title="t('Apagar')" @click="edit((p) => p.wifiRules.splice(index, 1))">&#xE74D;</button>
        </div>
        <template v-if="plan.wifiRules.length">
          <small v-if="!view.wifi.denied">{{ view.wifi.name ? t('Conectado agora: {name}', { name: view.wifi.name }) : t('Sem Wi-Fi conectado agora.') }}</small>
          <div v-else class="row warning">
            <small>{{ t('Sem acesso à Localização, o Windows não informa o nome da rede e as regras de Wi-Fi não valem.') }}</small>
            <button type="button" @click="openPlace('location')">{{ t('Abrir Configurações do Windows') }}</button>
          </div>
        </template>
      </div>

      <div>
        <div class="row">
          <span><strong>{{ t('Horário') }}</strong> <small class="inline">{{ t('na sobreposição, vale a regra mais curta') }}</small></span>
          <button type="button" data-add="time" @click="addTime">{{ t('Adicionar horário') }}</button>
        </div>
        <div v-for="(rule, index) in plan.rules" :key="rule.id">
          <div class="rule">
            <span class="days" role="group" :aria-label="t('Dias da semana')">
              <button v-for="d in days" :key="d.day" type="button" :title="d.name" :aria-label="d.name" :aria-pressed="rule.weekdays.includes(d.day)" @click="flipDay(index, d.day)">{{ d.letter }}</button>
            </span>
            <input type="time" :value="clock(rule.start)" :aria-label="t('Início')" @change="setTime($event, index, 'start')" />
            {{ t('às') }}
            <input type="time" :value="clock(rule.end)" :aria-label="t('Fim')" @change="setTime($event, index, 'end')" />
            <span aria-hidden="true">→</span>
            <select :value="rule.profileID" :aria-label="t('Perfil')" @change="edit((p) => (p.rules[index]!.profileID = text($event)))">
              <option v-for="p in view.profiles" :key="p.id" :value="p.id">{{ nameOf(p) }}</option>
            </select>
            <button type="button" class="icon remove" :aria-label="t('Apagar')" :title="t('Apagar')" @click="edit((p) => p.rules.splice(index, 1))">&#xE74D;</button>
          </div>
          <label class="holidays"><input type="checkbox" :checked="rule.skipHolidays" @change="edit((p) => (p.rules[index]!.skipHolidays = !rule.skipHolidays))" /> {{ t('Pular feriados') }}</label>
          <small v-if="overlapNote(rule.id)" class="warning">{{ overlapNote(rule.id) }}</small>
        </div>
        <div v-if="skipsHolidays" class="rule">
          <label for="holidays">{{ t('Calendário de feriados') }}</label>
          <select id="holidays" :value="plan.holidayCalendar ?? ''" @change="edit((p) => (p.holidayCalendar = text($event) || undefined))">
            <option value="">{{ t('Nenhum') }}</option>
            <option v-for="name in calendars" :key="name" :value="name">{{ name }}</option>
          </select>
          <template v-if="!plan.holidayCalendar">
            <small>{{ t('Adicione um calendário de feriados em Monitoramento › Agenda: Google e Outlook têm um para cada país.') }}</small>
            <button type="button" @click="emit('calendars')">{{ t('Adicionar calendário…') }}</button>
          </template>
        </div>
      </div>

      <div class="row">
        <label for="fallback">{{ t('Fora das regras') }}</label>
        <select id="fallback" :value="plan.fallbackProfile" @change="edit((p) => (p.fallbackProfile = text($event)))">
          <option v-for="p in view.profiles" :key="p.id" :value="p.id">{{ nameOf(p) }}</option>
        </select>
      </div>
    </div>
    <small v-if="plan.enabled && why" class="note">{{ why }}</small>
  </section>
</template>

<style scoped>
.rules { margin-top: 8px; }
.inline { display: inline; }
.rule { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; margin: 10px 0 4px; }
.rule input[type='text'] { flex: 1 1 140px; min-width: 0; max-width: 220px; }
.rule .icon.on { color: var(--accent); }
.rule select { max-width: 160px; }
.holidays { display: inline-flex; align-items: center; gap: 6px; margin-right: 12px; font-size: 12px; }
.remove { margin-left: auto; padding: 6px; border-color: transparent; background: none; font-size: 14px; }
.days { display: flex; gap: 2px; }
.days button { width: 24px; height: 24px; padding: 0; border: 0; border-radius: 4px; background: var(--hover); font-size: 12px; font-weight: 600; }
.days button[aria-pressed='true'] { background: var(--accent); color: var(--on-accent); }
input[type='time'] { font: inherit; color: inherit; background: var(--card); border: 1px solid var(--line); border-radius: 5px; padding: 4px 6px; }
.warning, .warning small { color: var(--warn); }
</style>
