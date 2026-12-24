<script setup lang="ts">
// Nova conta ou edição (AccountEditorSheet em AccountsPane.swift).
import { computed, ref } from 'vue'
import { t } from '../i18n/messages'
import { CARD_MINUTES, DEFAULT_CARD_MINUTES, hostOf, SERVICES, suggestedName, type Account } from './accounts'
import AccountTest from './AccountTest.vue'
import { saveAccount, testAccount } from './app'
import ModalBox from './ModalBox.vue'

const props = defineProps<{ account: Account }>()
const emit = defineEmits<{ close: []; saved: [] }>()

const draft = ref<Account>({ ...props.account, topics: props.account.topics ?? '', cardMinutes: props.account.cardMinutes ?? DEFAULT_CARD_MINUTES })
const revealed = ref(false)
const result = ref<InstanceType<typeof AccountTest>['$props']['result']>()
const error = ref('')

const service = computed(() => SERVICES[draft.value.service])
const valid = computed(() => !!hostOf(draft.value.url))
const title = computed(() => (draft.value.id ? t('Editar conta') : t('Nova conta do {service}', { service: service.value.title })))

async function test() {
  result.value = 'testing'
  try {
    result.value = { who: await testAccount(draft.value) }
  } catch (problem) {
    result.value = { error: String(problem) }
  }
}
async function save() {
  try {
    await saveAccount(draft.value)
    emit('saved')
  } catch (problem) {
    error.value = t('Não deu certo: {error}', { error: String(problem) })
  }
}
</script>

<template>
  <ModalBox :title="title" @close="emit('close')">
    <form id="account" @submit.prevent="save">
      <label><b>{{ t('Nome') }}</b><input v-model="draft.name" type="text" autofocus :placeholder="suggestedName(draft.service, draft.url)" /><small>{{ t('Como a conta aparece nas opções dos widgets.') }}</small></label>
      <label><b>{{ t('Endereço') }}</b><input v-model="draft.url" type="text" class="code" spellcheck="false" :placeholder="service.placeholder" /><small>{{ t(service.urlHelp) }}</small></label>
      <div class="field">
        <label for="account-key"><b>{{ t('Chave') }}</b></label>
        <span class="key">
          <input id="account-key" v-model="draft.key" :type="revealed ? 'text' : 'password'" class="code" autocomplete="off" spellcheck="false" aria-describedby="account-key-help" />
          <button type="button" :aria-pressed="revealed" @click="revealed = !revealed">{{ revealed ? t('Esconder') : t('Mostrar') }}</button>
        </span>
        <small id="account-key-help">{{ t(service.keyHelp) }}</small>
      </div>
      <template v-if="draft.service === 'ntfy'">
        <label>
          <b>{{ t('Tópicos') }}</b><input v-model="draft.topics" type="text" class="code" spellcheck="false" placeholder="alertas, backup" />
          <small>{{ t('Separados por vírgula. Cada mensagem vira um card em Avisos na mesa, mesmo com a conexão local desligada. Vazio: a conta serve só para widgets.') }}</small>
        </label>
        <label>
          <b>{{ t('Tempo na mesa') }}</b>
          <select v-model="draft.cardMinutes"><option v-for="[minutes, text] in CARD_MINUTES" :key="minutes" :value="minutes">{{ t(text) }}</option></select>
          <small>{{ t('Quanto tempo cada card fica antes de sumir sozinho.') }}</small>
        </label>
        <small v-if="hostOf(draft.url) === 'ntfy.sh'" class="warn">{{ t('No ntfy.sh, quem souber o nome do tópico pode ler e publicar nele. Use nomes difíceis de adivinhar ou um token com acesso reservado.') }}</small>
      </template>
      <div class="test">
        <button type="button" :disabled="!valid || result === 'testing'" @click="test">{{ t('Testar') }}</button>
        <AccountTest v-if="result" :result="result" />
      </div>
      <small v-if="!valid && draft.url" class="bad" role="alert">{{ t('Endereço inválido. Use https://…') }}</small>
      <small v-if="error" class="bad" role="alert">{{ error }}</small>
    </form>
    <template #actions>
      <button type="button" @click="emit('close')">{{ t('Cancelar') }}</button>
      <button type="submit" form="account" class="primary" :disabled="!valid">{{ t('Salvar') }}</button>
    </template>
  </ModalBox>
</template>

<style scoped>
form { display: grid; gap: 14px; }
form > label, .field { display: grid; gap: 5px; }
b { font-weight: 600; }
select { justify-self: start; }
.code { font-family: Consolas, monospace; }
.key { display: flex; gap: 6px; }
.key input { flex: 1; }
.test { display: flex; align-items: center; gap: 10px; }
.warn { color: var(--warn); }
.bad { color: var(--bad); }
</style>
