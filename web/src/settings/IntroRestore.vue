<script setup lang="ts">
// As telas da restauração, no lugar das cenas enquanto ela acontece (OnboardingBackup.swift).
import { t } from '../i18n/messages'
import type { BackupView } from './app'
import { originOf } from './backup'
import BackupSections from './BackupSections.vue'

defineProps<{ view: BackupView }>()
const password = defineModel<string>('password', { required: true })
const wanted = defineModel<string[]>('wanted', { required: true })
</script>

<template>
  <div>
    <template v-if="view.phase.kind === 'password'">
      <h1>{{ t('Abrir o backup') }}</h1>
      <p>{{ t('Digite a senha que você criou junto com ele.') }}</p>
      <strong class="file">{{ view.file }}</strong>
      <input v-model="password" type="password" autocomplete="off" autofocus :placeholder="t('Senha do backup')" :aria-label="t('Senha do backup')" />
      <p v-if="view.phase.wrong" class="wrong" role="alert">{{ t('Senha incorreta. Confira maiúsculas e tente de novo.') }}</p>
    </template>
    <template v-else-if="view.phase.kind === 'choose'">
      <h1>{{ t('O que trazer?') }}</h1>
      <p>{{ originOf(view.phase) }}</p>
      <BackupSections v-model="wanted" class="sections" :counts="view.phase.sections" />
    </template>
    <div v-else class="result" role="status">
      <span class="icon" :class="{ good: view.phase.kind === 'done' }" aria-hidden="true">{{ view.phase.kind === 'done' ? '\ue73e' : '\ue7ba' }}</span>
      <h1>{{ view.phase.kind === 'done' ? t('Sua mesa está de volta') : t('Não deu certo') }}</h1>
      <p>{{ view.phase.kind === 'failed' ? view.phase.message : t('O que você escolheu foi restaurado. A permissão de Localização é deste computador: se pulou, volte e permita.') }}</p>
    </div>
  </div>
</template>

<style scoped>
.file { display: block; margin: 22px 0 10px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
input { width: 100%; height: 38px; }
div p.wrong { color: var(--accent); }
.sections { margin-top: 18px; }
.icon { display: grid; place-items: center; width: 60px; height: 60px; margin: 60px 0 20px; border-radius: 50%; background: var(--card); color: var(--accent); font-size: 26px; }
.icon.good { color: var(--good); }
</style>
