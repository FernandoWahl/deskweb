<script setup lang="ts">
import { ref, useId, watch } from 'vue'
import { t } from '../i18n/messages'
import { checkUrl } from './app'

defineProps<{ label: string; placeholder: string }>()
const text = defineModel<string>({ required: true })

const id = useId()
const valid = ref(true)

watch(
  text,
  async (value) => {
    const answer = !value.trim() || (await checkUrl(value).catch(() => true))
    // Uma resposta atrasada não vale para o que já foi digitado depois.
    if (value === text.value) valid.value = answer
  },
  { immediate: true },
)
</script>

<template>
  <div class="url">
    <input
      v-model="text" type="text" inputmode="url" spellcheck="false" autocomplete="off"
      :placeholder="placeholder" :aria-label="label" :aria-invalid="!valid" :aria-describedby="id"
    />
    <p :id="id" role="status">{{ valid ? '' : t('URL inválida') }}</p>
  </div>
</template>

<style scoped>
.url input { width: 100%; user-select: text; }
p { margin: 4px 0 0; color: var(--bad); font-size: 12px; }
p:empty { display: none; }
[aria-invalid='true'] { border-color: var(--bad); }
</style>
