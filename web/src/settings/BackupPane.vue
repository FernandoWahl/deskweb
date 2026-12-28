<script setup lang="ts">
// As mesmas telas de BackupPane.swift: criar um arquivo com o que a pessoa escolher, ou restaurar de um.
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { t } from '../i18n/messages'
import {
  chooseAutoFolder, closeBackup, chooseBackup, createBackup, deleteUndo, readBackup, restoreBackup, saveAutoBackup, showBackup, undoRestore, unlockBackup,
  type BackupView,
} from './app'
import { filled, originOf } from './backup'
import BackupAutomatic from './BackupAutomatic.vue'
import BackupResult from './BackupResult.vue'
import BackupSections from './BackupSections.vue'
import type { Model } from './model'

const props = defineProps<{ model: Model }>()
const MINIMUM = 8

const view = ref<BackupView>()
const tab = ref<'create' | 'automatic' | 'restore'>('create')
const busy = ref(false)
const error = ref('')
const selection = ref<string[]>([])
const password = ref('')
const confirmation = ref('')
const created = ref<{ path: string; locked: boolean }>()
const wanted = ref<string[]>([])
const secret = ref('')

const phase = computed(() => view.value?.phase ?? { kind: 'idle' as const })
const origin = computed(() => originOf(phase.value))
const needsPassword = computed(() => selection.value.includes('accounts'))
const problem = computed(() => {
  if (!password.value && !confirmation.value) return ''
  if ([...password.value].length < MINIMUM) return t('Use pelo menos {n} caracteres.', { n: MINIMUM })
  return password.value === confirmation.value ? '' : t('As senhas não são iguais.')
})
const canCreate = computed(() => selection.value.length > 0 && !problem.value && !(needsPassword.value && !password.value) && !busy.value)
const fileName = (path: string) => path.split(/[\\/]/).pop() ?? path

function startCreating() {
  selection.value = filled(view.value!.available)
  tab.value = 'create'
}

/** Mostra o que o app respondeu. Um arquivo recém-aberto já vem com tudo o que tem algo marcado. */
function show(next: BackupView) {
  const same = JSON.stringify(next.phase) === JSON.stringify(view.value?.phase)
  if (next.phase.kind === 'choose' && !same) wanted.value = filled(next.phase.sections)
  if (!view.value) selection.value = filled(next.available)
  view.value = next
  if (next.phase.kind !== 'idle') tab.value = 'restore'
}
async function run(work: () => Promise<BackupView>) {
  if (busy.value) return
  busy.value = true
  error.value = ''
  try {
    show(await work())
  } catch (e) {
    error.value = String(e)
  } finally {
    busy.value = false
  }
}
/** Restaurar e desfazer mudam os ajustes que as outras telas mostram. */
const change = (work: () => Promise<BackupView>) =>
  run(async () => {
    const next = await work()
    await props.model.load()
    return next
  })
const create = () =>
  run(async () => {
    const path = await createBackup(selection.value, password.value)
    if (path) {
      created.value = { path, locked: password.value !== '' }
      password.value = confirmation.value = ''
    }
    return readBackup()
  })
const unlock = () =>
  run(async () => {
    const typed = secret.value
    secret.value = ''
    return unlockBackup(typed)
  })

// O arquivo também chega de fora: solto na janela ou aberto no Explorador.
const refresh = () => void run(readBackup)
onMounted(() => {
  refresh()
  window.addEventListener('focus', refresh)
})
onBeforeUnmount(() => window.removeEventListener('focus', refresh))
</script>

<template>
  <div v-if="view" class="stack">
    <div class="tabs" role="tablist">
      <button type="button" role="tab" :aria-selected="tab === 'create'" @click="startCreating">{{ t('Criar backup') }}</button>
      <button type="button" role="tab" :aria-selected="tab === 'automatic'" @click="tab = 'automatic'">{{ t('Automático') }}</button>
      <button type="button" role="tab" :aria-selected="tab === 'restore'" @click="tab = 'restore'">{{ t('Restaurar') }}</button>
    </div>

    <template v-if="tab === 'create'">
      <BackupResult v-if="created" good :title="t('Backup criado')" :detail="fileName(created.path)">
        <p v-if="created.locked">{{ t('Guarde a senha em um lugar seguro: ela é pedida na restauração e não pode ser recuperada.') }}</p>
        <template #actions>
          <button type="button" @click="showBackup(created.path)">{{ t('Mostrar no Explorador') }}</button>
          <button type="button" class="primary" @click="created = undefined">{{ t('Concluir') }}</button>
        </template>
      </BackupResult>
      <form v-else class="stack" @submit.prevent="create">
        <section>
          <h3>{{ t('O que guardar') }}</h3>
          <BackupSections v-model="selection" :counts="view.available" />
        </section>
        <section>
          <h3>{{ t('Senha') }}</h3>
          <div class="card password">
            <div>
              <input v-model="password" type="password" autocomplete="new-password" :placeholder="t('Senha')" :aria-label="t('Senha')" />
              <input v-model="confirmation" type="password" autocomplete="new-password" :placeholder="t('Repita a senha')" :aria-label="t('Repita a senha')" />
            </div>
            <small v-if="problem" class="bad" role="status">{{ problem }}</small>
            <small v-if="selection.includes('records') && !password && !needsPassword" class="warn">{{ t('Os registros podem ter dados de saúde, como os remédios. Uma senha protege o arquivo.') }}</small>
            <small :class="{ warn: needsPassword }">{{ needsPassword ? t('Obrigatória porque o backup leva as chaves das contas. Sem a senha não dá para abrir o arquivo, e o DeskWeb não consegue recuperá-la.') : t('Opcional sem as contas. Com senha, o arquivo inteiro vai criptografado.') }}</small>
          </div>
        </section>
        <div class="row">
          <small>{{ t('Um arquivo .deskwebbackup, salvo onde você escolher.') }}</small>
          <button type="submit" class="primary" :disabled="!canCreate">{{ busy ? t('Aguarde…') : t('Criar backup…') }}</button>
        </div>
      </form>
    </template>

    <BackupAutomatic v-else-if="tab === 'automatic'" :auto="view.auto" :busy="busy" @save="(auto) => run(() => saveAutoBackup(auto))" @choose="run(chooseAutoFolder)" />

    <template v-else-if="phase.kind === 'idle'">
      <div class="empty drop">
        <span class="icon" aria-hidden="true">&#xe7b8;</span>
        <strong>{{ t('Arraste um backup para cá') }}</strong>
        <span>{{ t('Ou abra um arquivo .deskwebbackup com dois cliques no Explorador.') }}</span>
        <button type="button" class="primary" :disabled="busy" @click="run(chooseBackup)">{{ t('Escolher arquivo…') }}</button>
      </div>
      <small>{{ t('Você vê o que há no backup e escolhe o que trazer antes de qualquer mudança.') }}</small>
      <div v-if="view.canUndo" class="card list">
        <div class="row">
          <span>{{ t('O DeskWeb guardou como tudo estava antes da última restauração. A cópia inclui as contas, sem senha, e é apagada sozinha depois de 7 dias.') }}</span>
          <button type="button" :disabled="busy" @click="run(deleteUndo)">{{ t('Apagar cópia') }}</button>
          <button type="button" :disabled="busy" @click="change(undoRestore)">{{ t('Desfazer restauração') }}</button>
        </div>
      </div>
    </template>

    <form v-else-if="phase.kind === 'password'" class="card unlock" @submit.prevent="unlock">
      <div>
        <h2>{{ t('Este backup tem senha') }}</h2>
        <small>{{ view.file }}</small>
      </div>
      <input v-model="secret" type="password" autocomplete="off" autofocus :placeholder="t('Senha do backup')" :aria-label="t('Senha do backup')" />
      <small v-if="phase.wrong" class="bad" role="alert">{{ t('Senha incorreta. Confira maiúsculas e tente de novo.') }}</small>
      <div class="actions">
        <button type="button" @click="run(closeBackup)">{{ t('Cancelar') }}</button>
        <button type="submit" class="primary" :disabled="!secret || busy">{{ busy ? t('Aguarde…') : t('Abrir backup') }}</button>
      </div>
    </form>

    <template v-else-if="phase.kind === 'choose'">
      <div class="card list">
        <div class="row">
          <span class="label"><strong>{{ view.file }}</strong><small>{{ origin }}</small></span>
          <button type="button" :disabled="busy" @click="run(chooseBackup)">{{ t('Trocar…') }}</button>
        </div>
      </div>
      <section>
        <h3>{{ t('O que restaurar') }}</h3>
        <BackupSections v-model="wanted" :counts="phase.sections" />
        <small class="note">{{ t('O que estiver marcado substitui o que há neste computador. Antes, o DeskWeb guarda uma cópia do estado atual, para você poder desfazer.') }}</small>
      </section>
      <div class="actions">
        <button type="button" :disabled="busy" @click="run(closeBackup)">{{ t('Cancelar') }}</button>
        <button type="button" class="primary" :disabled="!wanted.length || busy" @click="change(() => restoreBackup(wanted))">{{ busy ? t('Aguarde…') : t('Restaurar') }}</button>
      </div>
    </template>

    <BackupResult v-else-if="phase.kind === 'done'" good :title="t('Tudo de volta')" :detail="t('O que você escolheu foi restaurado.')">
      <template #actions>
        <button type="button" :disabled="busy" @click="change(undoRestore)">{{ t('Desfazer restauração') }}</button>
        <button type="button" class="primary" @click="run(closeBackup)">{{ t('Concluir') }}</button>
      </template>
    </BackupResult>

    <BackupResult v-else :title="t('Não deu certo')" :detail="phase.message">
      <template #actions>
        <button v-if="view.canUndo" type="button" :disabled="busy" @click="change(undoRestore)">{{ t('Desfazer restauração') }}</button>
        <button type="button" class="primary" :disabled="busy" @click="run(async () => (await closeBackup(), chooseBackup()))">{{ t('Escolher outro…') }}</button>
      </template>
    </BackupResult>

    <p v-if="error" class="bad" role="alert">{{ error }}</p>
  </div>
</template>

<style scoped>
.password { display: grid; gap: 8px; padding: 14px 16px; }
.password > div { display: grid; grid-template-columns: 1fr 1fr; gap: 12px; }
.drop { min-height: 300px; align-content: center; }
.drop strong { font-size: 17px; color: var(--text); }
.drop button { margin-top: 8px; }
:global(body.dropping) .drop { border-color: var(--accent); background: var(--hover); }
.unlock { display: grid; gap: 12px; width: 400px; margin: 60px auto; padding: 20px; }
.actions { display: flex; justify-content: flex-end; gap: 8px; }
.bad { margin: 0; color: var(--bad); }
.warn { color: var(--warn); }
</style>
