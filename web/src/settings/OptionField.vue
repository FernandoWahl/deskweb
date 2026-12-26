<script setup lang="ts">
import { computed, ref, useId, watch } from 'vue'
import type { WallpaperOptionDef } from '../compiler/wallpaper-manifest'
import { t } from '../i18n/messages'
import CityField from './CityField.vue'
import { toggled } from './form'
import MediaField from './MediaField.vue'

const props = defineProps<{ def: WallpaperOptionDef; value: unknown }>()
const emit = defineEmits<{ change: [value: unknown] }>()

const id = useId()
const chosen = computed(() => (Array.isArray(props.value) ? (props.value as string[]) : []))
// Enquanto arrasta, o número acompanha; grava só ao soltar.
const dragging = ref(Number(props.value))
watch(() => props.value, (value) => (dragging.value = Number(value)))

const input = (event: Event) => event.target as HTMLInputElement
function commitNumber(event: Event) {
  const value = input(event).valueAsNumber
  if (Number.isFinite(value)) emit('change', value)
}
</script>

<template>
  <div class="field">
    <CityField v-if="def.type === 'city'" :label="t(def.label)" :city="(value as { city?: string })?.city ?? ''" @choose="emit('change', $event)" />
    <MediaField v-else-if="def.type === 'media'" :label="def.label" :paths="chosen" @change="emit('change', $event)" />
    <fieldset v-else-if="def.type === 'multiselect'">
      <legend>{{ t(def.label) }}</legend>
      <label v-for="choice in def.choices" :key="choice.value" class="choice">
        <input type="checkbox" :checked="chosen.includes(choice.value)" @change="emit('change', toggled(def.choices, chosen, choice.value))" />
        {{ t(choice.label) }}
      </label>
    </fieldset>
    <div v-else class="row">
      <label :for="id">{{ t(def.label) }}</label>
      <input v-if="def.type === 'toggle'" :id="id" type="checkbox" role="switch" :checked="value === true" @change="emit('change', input($event).checked)" />
      <select v-else-if="def.type === 'select'" :id="id" :value="value" @change="emit('change', input($event).value)">
        <option v-for="choice in def.choices" :key="choice.value" :value="choice.value">{{ t(choice.label) }}</option>
      </select>
      <span v-else-if="def.type === 'range'" class="range">
        <input :id="id" type="range" :min="def.min" :max="def.max" :step="def.step ?? 1" :value="dragging" @input="dragging = input($event).valueAsNumber" @change="commitNumber" />
        <output :for="id">{{ dragging }}{{ def.unit ? ` ${def.unit}` : '' }}</output>
      </span>
      <input v-else-if="def.type === 'number'" :id="id" type="number" :min="def.min" :max="def.max" :step="def.step ?? 1" :value="value" @change="commitNumber" />
      <input v-else :id="id" :type="def.type === 'color' ? 'color' : 'text'" :value="value" @change="emit('change', input($event).value)" />
    </div>
    <small v-if="def.help">{{ t(def.help) }}</small>
  </div>
</template>

<style scoped>
fieldset { margin: 0; padding: 0; border: 0; display: grid; grid-template-columns: repeat(auto-fill, minmax(150px, 1fr)); gap: 8px; }
legend { margin-bottom: 8px; padding: 0; }
.choice { display: flex; align-items: center; gap: 8px; }
.range { display: flex; align-items: center; gap: 10px; }
output { min-width: 52px; text-align: right; color: var(--dim); font-variant-numeric: tabular-nums; }
</style>
