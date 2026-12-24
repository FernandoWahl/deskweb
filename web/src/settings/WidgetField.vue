<script setup lang="ts">
// Uma opção de widget (WidgetOptionsSheet em WidgetsPane.swift).
import { computed, ref, useId } from 'vue'
import type { WidgetOption } from '../compiler/manifest'
import { t } from '../i18n/messages'
import SegmentedControl from './SegmentedControl.vue'
import { fitsSegmented, isMissing, type AccountName } from './widgets'

const props = defineProps<{ option: WidgetOption; accounts: AccountName[] }>()
defineEmits<{ accounts: [] }>()
const model = defineModel<unknown>({ required: true })

const id = useId()
const revealed = ref(false)
const choices = computed(() => (props.option.choices ?? []).map((c) => ({ ...c, label: t(c.label) })))
const text = computed({ get: () => String(model.value ?? ''), set: (value) => (model.value = value) })
const available = computed(() => props.accounts.filter((a) => a.service === props.option.account))
const deleted = computed(() => text.value !== '' && !available.value.some((a) => a.id === text.value))
/** Ocupa a largura toda, embaixo do nome. */
const wide = computed(() => props.option.type === 'text' && !props.option.account && props.option.format !== 'time')

function setNumber(event: Event) {
  const input = event.target as HTMLInputElement
  const { min = -Infinity, max = Infinity } = props.option
  if (Number.isFinite(input.valueAsNumber)) model.value = Math.min(max, Math.max(min, input.valueAsNumber))
  input.value = String(model.value)
}
</script>

<template>
  <div :class="wide ? 'wide' : 'row'">
    <div class="label">
      <label :for="id">{{ t(option.label) }}<b v-if="option.required" aria-hidden="true">*</b></label>
      <small v-if="option.help">{{ t(option.help) }}</small>
    </div>

    <span v-if="option.account" class="group">
      <select :id="id" v-model="text">
        <option value="">{{ t('Nenhuma') }}</option>
        <option v-if="deleted" :value="text">{{ t('Conta apagada') }}</option>
        <option v-for="account in available" :key="account.id" :value="account.id">{{ account.name }}</option>
      </select>
      <button type="button" @click="$emit('accounts')">{{ t('Contas…') }}</button>
    </span>
    <input v-else-if="option.type === 'toggle'" :id="id" type="checkbox" role="switch" :checked="model === true" @change="model = ($event.target as HTMLInputElement).checked" />
    <span v-else-if="option.type === 'number'" class="group">
      <input :id="id" type="number" :min="option.min" :max="option.max" :step="option.step ?? 1" :value="model" @change="setNumber" />
      <span v-if="option.unit" class="unit">{{ option.unit }}</span>
    </span>
    <template v-else-if="option.type === 'choice'">
      <SegmentedControl v-if="fitsSegmented(choices)" v-model="text" :label="t(option.label)" :choices="choices" />
      <select v-else :id="id" v-model="text">
        <option v-for="choice in choices" :key="choice.value" :value="choice.value">{{ choice.label }}</option>
      </select>
    </template>
    <input v-else-if="option.type === 'date' || option.type === 'color'" :id="id" v-model="text" :type="option.type" />
    <input v-else-if="option.format === 'time'" :id="id" v-model="text" type="time" />
    <textarea v-else-if="option.multiline" :id="id" v-model="text" rows="4" :placeholder="option.placeholder" />
    <span v-else class="group">
      <input
        :id="id" v-model="text" :type="option.secret && !revealed ? 'password' : 'text'" :placeholder="option.placeholder"
        :class="{ missing: isMissing(option, model), code: option.secret }" autocomplete="off" spellcheck="false"
      />
      <button v-if="option.secret" type="button" :aria-pressed="revealed" @click="revealed = !revealed">{{ revealed ? t('Esconder') : t('Mostrar') }}</button>
    </span>
  </div>
</template>

<style scoped>
b { margin-left: 2px; color: var(--bad); }
.wide { display: grid; gap: 7px; }
.wide .group, .wide input { width: 100%; }
.group { display: flex; align-items: center; gap: 8px; min-width: 0; }
.unit { color: var(--dim); }
input[type='number'] { width: 90px; text-align: right; }
select { max-width: 250px; }
.missing { border-color: var(--bad); }
.code { font-family: 'Cascadia Mono', Consolas, monospace; }
</style>
