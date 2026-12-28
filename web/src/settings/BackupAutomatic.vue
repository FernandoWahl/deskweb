<script setup lang="ts">
// Um backup por dia em uma pasta, sem precisar lembrar (BackupAutomaticView, no Mac). Quem faz é desktop/src/backup.rs.
import { currentFormat } from '../i18n/format'
import { t } from '../i18n/messages'
import type { AutoBackup } from './app'
import { clock, minutesOf } from './profiles'

const props = defineProps<{ auto: AutoBackup; busy: boolean }>()
const emit = defineEmits<{ save: [auto: AutoBackup]; choose: [] }>()

const save = (change: Partial<AutoBackup>) => emit('save', { ...props.auto, ...change })
const valueOf = (event: Event) => (event.target as HTMLInputElement).value
function setTime(event: Event) {
  if (valueOf(event)) save({ time: minutesOf(valueOf(event)) })
}
function setKeep(event: Event) {
  const keep = Math.round(Number(valueOf(event)))
  if (keep >= 1 && keep <= 30) save({ keep })
  else (event.target as HTMLInputElement).value = String(props.auto.keep)
}
const when = (seconds: number) => new Date(seconds * 1000).toLocaleString(currentFormat.value.locale, { dateStyle: 'medium', timeStyle: 'short' })
</script>

<template>
  <div class="card list">
    <label class="row">
      {{ t('Fazer backup todo dia') }}
      <input type="checkbox" :checked="auto.enabled" :disabled="busy || !auto.folder" @change="save({ enabled: !auto.enabled })" />
    </label>
    <div class="row">
      <span>{{ t('Pasta') }}</span>
      <small class="folder">{{ auto.folder || t('Escolha uma pasta para ligar.') }}</small>
      <button type="button" :disabled="busy" @click="emit('choose')">{{ t('Escolher…') }}</button>
    </div>
    <label class="row">
      {{ t('Horário') }}
      <input type="time" :value="clock(auto.time)" @change="setTime" />
    </label>
    <label class="row">
      {{ t('Quantos guardar') }}
      <input type="number" min="1" max="30" :value="auto.keep" @change="setKeep" />
    </label>
  </div>
  <small v-if="busy">{{ t('Aguarde…') }}</small>
  <small v-else-if="auto.error" class="bad" role="alert">{{ auto.error }}</small>
  <small v-else-if="auto.last">{{ t('Último backup: %@').replace('%@', when(auto.last)) }}</small>
  <small>{{ t('Guarda tudo, menos as contas: as chaves de acesso só saem com senha, em Criar backup. O arquivo não tem senha.') }}</small>
  <small>{{ t('Se o computador estiver desligado na hora, o backup é feito quando você voltar. Passou da quantidade, o mais antigo feito aqui é apagado.') }}</small>
</template>

<style scoped>
.folder { flex: 1; overflow: hidden; text-align: right; text-overflow: ellipsis; white-space: nowrap; }
.bad { color: var(--bad); }
input[type='number'] { width: 76px; }
</style>
