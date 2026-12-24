<script setup lang="ts">
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import type { DeskFormat } from '../deskweb/types'
import { createFormatter } from '../i18n/format'
import { t } from '../i18n/messages'
import { previewFormat } from './app'
import type { Model } from './model'
import SegmentedControl from './SegmentedControl.vue'
import SettingRow from './SettingRow.vue'

const props = defineProps<{ model: Model }>()
const formats = computed(() => props.model.draft.value!.page.formats)
const system = computed(() => props.model.overview.value!.systemFormat)

const LANGUAGES: Record<string, string> = { pt: 'Português', en: 'English', es: 'Español' }
const REGIONS = ['BR', 'PT', 'US', 'GB', 'CA', 'AU', 'IE', 'ES', 'MX', 'AR', 'DE', 'FR', 'IT']
const DATES: [string, string][] = [['auto', 'Automática'], ['short', 'Curta'], ['medium', 'Média'], ['long', 'Longa'], ['iso', 'ISO 8601']]

// Como fica com o que está escolhido, mesmo antes de salvar.
const resolved = ref<DeskFormat>(props.model.overview.value!.format)
watch(
  formats,
  async (value) => {
    const next = await previewFormat(value)
    if (value === formats.value) resolved.value = next
  },
  { deep: true, immediate: true },
)

const now = ref(new Date())
const timer = setInterval(() => (now.value = new Date()), 1000)
onBeforeUnmount(() => clearInterval(timer))

const formatter = computed(() => createFormatter(resolved.value))
const dateWith = (style: string) => createFormatter({ ...resolved.value, dateStyle: style as DeskFormat['dateStyle'] }).date(now.value, 'short')
const locale = computed(() => resolved.value.locale)
const regionName = (code: string) => new Intl.DisplayNames(locale.value, { type: 'region' }).of(code) ?? code
// 4/1/1970 foi domingo.
const weekday = (day: number) => new Intl.DateTimeFormat(locale.value, { weekday: 'long', timeZone: 'UTC' }).format(new Date(Date.UTC(1970, 0, 3 + day)))

const region = computed({ get: () => formats.value.region ?? '', set: (v) => (formats.value.region = v || null) })
const firstWeekday = computed({ get: () => formats.value.firstWeekday ?? 0, set: (v) => (formats.value.firstWeekday = v || null) })
</script>

<template>
  <div class="stack">
    <p class="intro">{{ t('Valem para os Ajustes, o menu perto do relógio e os papéis de parede.') }}</p>
    <section>
      <h3>{{ t('Idioma') }}</h3>
      <div class="card list">
        <SettingRow for="language" :title="t('Idioma do app')" :help="t('Tudo muda ao salvar.')">
          <select id="language" v-model="formats.language">
            <option value="system">{{ t('Igual ao sistema') }} ({{ LANGUAGES[system.language] }})</option>
            <option v-for="(name, code) in LANGUAGES" :key="code" :value="code">{{ name }}</option>
          </select>
        </SettingRow>
      </div>
    </section>
    <section>
      <h3>{{ t('Formatos') }}</h3>
      <div class="card list">
        <SettingRow for="region" :title="t('Região')" :help="t('Ordem da data, separador decimal e primeiro dia da semana.')">
          <select id="region" v-model="region">
            <option value="">{{ t('Automática') }}</option>
            <option v-for="code in REGIONS" :key="code" :value="code">{{ regionName(code) }}</option>
          </select>
        </SettingRow>
        <SettingRow for="date" :title="t('Data')">
          <select id="date" v-model="formats.date">
            <option v-for="[value, label] in DATES" :key="value" :value="value">{{ t(label) }} · {{ dateWith(value) }}</option>
          </select>
        </SettingRow>
        <SettingRow :title="t('Hora')">
          <SegmentedControl v-model="formats.hour" :label="t('Hora')" :choices="[{ value: 'system', label: t('Igual ao sistema') }, { value: 'h24', label: t('24 h') }, { value: 'h12', label: t('12 h') }]" />
        </SettingRow>
        <SettingRow :title="t('Temperatura')" :help="t('O vento acompanha: km/h com °C, mph com °F.')">
          <SegmentedControl v-model="formats.temperature" :label="t('Temperatura')" :choices="[{ value: 'celsius', label: t('°C Celsius') }, { value: 'fahrenheit', label: t('°F Fahrenheit') }]" />
        </SettingRow>
        <SettingRow for="weekday" :title="t('Primeiro dia da semana')">
          <select id="weekday" v-model.number="firstWeekday">
            <option :value="0">{{ t('Automático') }}</option>
            <option v-for="day in 7" :key="day" :value="day">{{ weekday(day) }}</option>
          </select>
        </SettingRow>
      </div>
    </section>
    <section>
      <h3>{{ t('Prévia') }}</h3>
      <div class="card preview">
        <strong>{{ formatter.time(now) }}</strong>
        <span>{{ formatter.date(now, 'long') }}</span>
        <span>{{ formatter.temperature(24) }} · {{ formatter.number(1234.5) }}</span>
      </div>
    </section>
  </div>
</template>

<style scoped>
.preview { display: grid; gap: 4px; padding: 16px; }
.preview strong { font-size: 32px; font-weight: 300; }
</style>
