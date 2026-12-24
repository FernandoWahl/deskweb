<script setup lang="ts">
// Opções de um widget: numa caixa dos ajustes ou na janela própria, aberta pela mesa.
import { computed, ref } from 'vue'
import { t } from '../i18n/messages'
import { isMissing, sections, type Values, type WidgetOptionsView } from './widgets'
import WidgetField from './WidgetField.vue'

const props = defineProps<{ view: WidgetOptionsView; error?: string }>()
const emit = defineEmits<{ save: [values: Values]; close: []; accounts: [] }>()

const values = ref<Values>({ ...props.view.chosen })
const manifest = computed(() => props.view.manifest)
const missing = computed(() => manifest.value.options.find((o) => isMissing(o, values.value[o.key])))
const detail = computed(() => {
  const size = t('{w} × {h} quadros', props.view.size)
  return [manifest.value.description && t(manifest.value.description), size].filter(Boolean).join(' · ')
})
</script>

<template>
  <form class="options" @submit.prevent="missing || emit('save', values)">
    <header>
      <span class="icon badge-icon" aria-hidden="true">&#xe80a;</span>
      <div>
        <h2>{{ t(manifest.name) }}</h2>
        <small>{{ detail }}</small>
        <small v-if="manifest.author">{{ t('por {author}', { author: manifest.author }) }}</small>
      </div>
    </header>
    <div class="fields stack">
      <section v-for="section in sections(manifest.options)" :key="section.title ?? ''">
        <h3 v-if="section.title">{{ t(section.title) }}</h3>
        <div class="card list">
          <WidgetField v-for="option in section.options" :key="option.key" v-model="values[option.key]" :option="option" :accounts="view.accounts" @accounts="emit('accounts')" />
        </div>
      </section>
    </div>
    <footer>
      <button type="button" @click="values = { ...view.defaults }">{{ t('Restaurar padrões') }}</button>
      <span v-if="error || missing" class="problem" role="alert">{{ error || t('Preencha {label}', { label: t(missing!.label) }) }}</span>
      <button type="button" class="cancel" @click="emit('close')">{{ t('Cancelar') }}</button>
      <button type="submit" class="primary" :disabled="!!missing">{{ t('Salvar') }}</button>
    </footer>
  </form>
</template>

<style scoped>
.options { display: flex; flex-direction: column; min-height: 0; height: 100%; }
header { display: flex; align-items: center; gap: 12px; padding: 16px 20px; border-bottom: 1px solid var(--line); }
h2 { font-size: 17px; }
.badge-icon { display: grid; place-items: center; width: 38px; height: 38px; border-radius: 9px; background: var(--accent); color: var(--on-accent); font-size: 18px; }
.fields { flex: 1; min-height: 0; overflow-y: auto; padding: 18px 20px; }
footer { display: flex; align-items: center; gap: 8px; padding: 14px 20px; border-top: 1px solid var(--line); }
.problem { min-width: 0; color: var(--bad); font-size: 12px; }
.cancel { margin-left: auto; }
</style>
