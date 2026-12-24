<script setup lang="ts">
// "Conectado como fulano" ou o erro, depois do botão Testar.
import { t } from '../i18n/messages'

defineProps<{ result: { who?: string | null; error?: string } | 'testing' }>()
</script>

<template>
  <small v-if="result === 'testing'" role="status">{{ t('Testando…') }}</small>
  <small v-else-if="result.error" class="bad" role="status">{{ result.error }}</small>
  <small v-else class="good" role="status">{{ result.who ? t('Conectado como {who}', { who: result.who }) : t('Conectado') }}</small>
</template>

<style scoped>
.good { color: var(--good); }
.bad { color: var(--bad); }
</style>
