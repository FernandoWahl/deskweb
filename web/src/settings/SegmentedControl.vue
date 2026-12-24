<script setup lang="ts" generic="T extends string | number">
defineProps<{ label: string; choices: { value: T; label: string }[]; disabled?: boolean }>()
const model = defineModel<T>({ required: true })
</script>

<template>
  <div class="segmented" role="radiogroup" :aria-label="label">
    <button v-for="c in choices" :key="c.value" type="button" role="radio" :aria-checked="model === c.value" :disabled="disabled" @click="model = c.value">
      {{ c.label }}
    </button>
  </div>
</template>

<style scoped>
.segmented { display: flex; flex: none; padding: 2px; gap: 2px; border-radius: 6px; background: var(--hover); }
button { padding: 4px 12px; border-color: transparent; background: none; }
button[aria-checked='true'] { background: var(--card); border-color: var(--line); font-weight: 600; }
</style>
