<script setup lang="ts">
// Faixa da conexão local, igual em Agentes e em MCP: as duas telas dependem dela.
import { ref } from 'vue'
import { t } from '../i18n/messages'
import type { Agents } from './agents'
import { newAgentToken } from './app'
import SettingRow from './SettingRow.vue'

const { agents } = defineProps<{ agents: Agents }>()
const { view, message, settings, address, maskedToken, run, change, flip, copy } = agents
const open = ref(false)
const showToken = ref(false)
const port = ref(String(settings.value.port))

async function applyPort() {
  const number = Number(port.value)
  if (!Number.isInteger(number) || number < 1024 || number > 65535) {
    message.value = t('Porta inválida: use um número de 1024 a 65535.')
  } else {
    await change({ port: number })
  }
  port.value = String(settings.value.port)
}
</script>

<template>
  <div v-if="view" class="card list">
    <div class="row">
      <div class="label">
        <label for="agents-on">{{ t('Conexão local') }}</label>
        <small v-if="!settings.enabled">{{ t('Desligada, nada escuta na rede. Ligue para ver seus agentes e usar o MCP.') }}</small>
        <small v-else-if="view.status.running">{{ t('Ouvindo na porta {port}', { port: settings.port }) }}. {{ t('Só programas deste computador conseguem usar.') }}</small>
        <small v-else class="error" role="alert">{{ view.status.error || t('Desligado') }}</small>
      </div>
      <button v-if="settings.enabled" type="button" :aria-expanded="open" @click="open = !open">{{ open ? t('Ocultar detalhes') : t('Detalhes') }}</button>
      <input id="agents-on" type="checkbox" role="switch" :checked="settings.enabled" @change="flip($event, 'enabled')" />
    </div>
    <template v-if="settings.enabled && open">
      <SettingRow :title="t('Endereço')">
        <span class="controls"><code>{{ address }}</code><button type="button" @click="copy(address)">{{ t('Copiar') }}</button></span>
      </SettingRow>
      <SettingRow for="agents-port" :title="t('Porta')" :help="t('De 1024 a 65535. Mudar reinicia a conexão e quem usa a porta antiga perde o acesso.')">
        <form class="controls" @submit.prevent="applyPort">
          <input id="agents-port" v-model="port" type="text" inputmode="numeric" maxlength="5" />
          <button type="submit" :disabled="port === String(settings.port)">{{ t('Aplicar') }}</button>
        </form>
      </SettingRow>
      <SettingRow :title="t('Token')" :help="t('Vai no cabeçalho Authorization: Bearer. Gerar outro desconecta quem usa o antigo (os hooks se atualizam sozinhos).')">
        <span class="controls wrap">
          <code>{{ showToken ? settings.token : maskedToken }}</code>
          <button type="button" @click="showToken = !showToken">{{ showToken ? t('Ocultar') : t('Mostrar') }}</button>
          <button type="button" @click="copy(settings.token)">{{ t('Copiar') }}</button>
          <button type="button" @click="run(newAgentToken())">{{ t('Gerar outro') }}</button>
        </span>
      </SettingRow>
    </template>
  </div>
</template>

<style scoped>
.controls { flex: none; display: flex; align-items: center; gap: 8px; }
.wrap { flex-wrap: wrap; flex: 0 1 auto; justify-content: flex-end; }
code { font: 13px Consolas, monospace; user-select: text; }
#agents-port { width: 74px; }
.error { color: var(--bad); }
</style>
