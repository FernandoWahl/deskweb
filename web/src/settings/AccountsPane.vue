<script setup lang="ts">
// Ajustes › Contas (AccountsPane.swift): endereço e chave dos serviços, cadastrados uma vez e escolhidos nas opções dos widgets.
import { onMounted, ref } from 'vue'
import { t } from '../i18n/messages'
import { SERVICES, type Account, type AccountRow, type Service } from './accounts'
import AccountEditor from './AccountEditor.vue'
import AccountTest from './AccountTest.vue'
import { readAccount, readAccounts, removeAccount, testAccount } from './app'
import ModalBox from './ModalBox.vue'
import type { Model } from './model'
import { useRefresh } from './widgets'

defineProps<{ model: Model }>()

const accounts = ref<AccountRow[]>()
const editing = ref<Account>()
const removing = ref<AccountRow>()
const adding = ref('')
const message = ref('')
const results = ref<Record<string, InstanceType<typeof AccountTest>['$props']['result']>>({})

const refresh = async () => (accounts.value = await readAccounts())
useRefresh(refresh)
onMounted(refresh)

function add() {
  const service = adding.value as Service
  adding.value = ''
  editing.value = { id: '', service, name: '', url: SERVICES[service].url, key: '' }
}
const edit = async (id: string) => (editing.value = (await readAccount(id)) ?? undefined)
async function saved() {
  if (editing.value) delete results.value[editing.value.id]
  editing.value = undefined
  await refresh()
}
async function test(id: string) {
  results.value[id] = 'testing'
  try {
    const account = await readAccount(id)
    results.value[id] = { who: account && (await testAccount(account)) }
  } catch (error) {
    results.value[id] = { error: String(error) }
  }
}
async function remove(account: AccountRow) {
  removing.value = undefined
  message.value = ''
  try {
    await removeAccount(account.id)
  } catch (error) {
    message.value = t('Não deu certo: {error}', { error: String(error) })
  }
  await refresh()
}
</script>

<template>
  <div class="stack">
    <p class="intro">{{ t('Endereço e chave dos serviços que os widgets usam. Cadastre uma vez e escolha a conta nas opções de cada widget: o DeskWeb faz a chamada e entrega só a resposta, então não precisa de proxy.') }}</p>
    <p v-if="message" class="bad" role="alert">{{ message }}</p>
    <section>
      <div class="heading">
        <h3>{{ t('Contas') }}</h3>
        <select v-model="adding" :aria-label="t('Adicionar conta')" @change="add">
          <option value="" disabled>{{ t('Adicionar conta') }}</option>
          <option v-for="(service, id) in SERVICES" :key="id" :value="id">{{ service.title }}</option>
        </select>
      </div>
      <ul v-if="accounts" class="card">
        <li v-if="!accounts.length" class="empty">{{ t('Nenhuma conta ainda. Adicione uma para os widgets do GitHub, GitLab, Kanbanize, openGym e openNutrition, ou do ntfy para receber avisos na mesa.') }}</li>
        <li v-for="account in accounts" :key="account.id">
          <span class="icon" aria-hidden="true">{{ SERVICES[account.service].icon }}</span>
          <div class="about">
            <strong>{{ account.name }}</strong>
            <small class="code">{{ [account.url, account.key].filter(Boolean).join(' · ') }}</small>
            <template v-if="account.service === 'ntfy'">
              <small v-if="!account.feed">{{ t('Sem tópicos: só para widgets') }}</small>
              <small v-else :class="account.feed.state">
                <span class="dot" aria-hidden="true" />{{ { connecting: t('Conectando…'), connected: t('Conectado'), failed: account.feed.message }[account.feed.state] }}
                · <span class="code">{{ account.topics.join(', ') }}</span>
              </small>
            </template>
            <AccountTest v-if="results[account.id]" :result="results[account.id]!" />
          </div>
          <small>{{ account.uses === 1 ? t('1 widget') : t('{uses} widgets', { uses: account.uses }) }}</small>
          <button type="button" :disabled="results[account.id] === 'testing'" @click="test(account.id)">{{ t('Testar') }}</button>
          <button type="button" @click="edit(account.id)">{{ t('Editar') }}</button>
          <button type="button" class="icon plain" :title="t('Remover')" :aria-label="`${t('Remover')} ${account.name}`" @click="removing = account">&#xe74d;</button>
        </li>
      </ul>
    </section>
    <small>{{ t('As chaves ficam nos ajustes do app, neste computador. O app só chama o endereço de cada conta, e os widgets nunca recebem a chave. Widgets com acesso à internet podem usar qualquer conta: instale só os que você confia.') }}</small>

    <AccountEditor v-if="editing" :account="editing" @close="editing = undefined" @saved="saved" />
    <ModalBox v-if="removing" :title="t('Remover “{name}”?', { name: removing.name })" @close="removing = undefined">
      <p>{{ removing.uses === 0 ? t('Nenhum widget usa esta conta.') : removing.uses === 1 ? t('Usada por 1 widget. Ele vai pedir outra conta em Opções….') : t('Usada por {uses} widgets. Eles vão pedir outra conta em Opções….', { uses: removing.uses }) }}</p>
      <template #actions>
        <button type="button" autofocus @click="removing = undefined">{{ t('Cancelar') }}</button>
        <button type="button" class="danger" @click="remove(removing)">{{ t('Remover') }}</button>
      </template>
    </ModalBox>
  </div>
</template>

<style scoped>
.heading { display: flex; align-items: center; justify-content: space-between; margin-bottom: 8px; }
ul { margin: 0; padding: 0; list-style: none; }
li { display: flex; align-items: center; gap: 12px; padding: 12px 14px; }
li + li { border-top: 1px solid var(--line); }
.icon { display: grid; place-items: center; width: 32px; height: 32px; border-radius: 8px; background: color-mix(in srgb, var(--accent) 12%, transparent); color: var(--accent); font-family: 'Segoe Fluent Icons', 'Segoe MDL2 Assets', sans-serif; font-size: 16px; }
.icon.plain { padding: 0; background: none; color: var(--dim); font-size: 14px; }
.about { flex: 1; display: grid; gap: 2px; min-width: 0; }
.about small { overflow: hidden; text-overflow: ellipsis; }
.code { font-family: Consolas, monospace; white-space: nowrap; }
.dot { display: inline-block; width: 7px; height: 7px; margin-right: 6px; border-radius: 50%; background: var(--dim); }
.connected .dot { background: var(--good); }
.failed .dot { background: var(--warn); }
.bad { color: var(--bad); }
</style>
