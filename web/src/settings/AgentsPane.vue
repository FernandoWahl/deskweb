<script setup lang="ts">
// Os mesmos blocos de AgentsPane.swift.
import { computed, ref } from 'vue'
import type { AgentSession } from '../deskweb/types'
import { t } from '../i18n/messages'
import AgentsConnection from './AgentsConnection.vue'
import { useAgents } from './agents'
import { editAgentProject, forgetAgents, muteAgentSession, removeCards, setAgentHooks, type AgentProject } from './app'
import { ago } from './gallery'
import SettingRow from './SettingRow.vue'

const CODING = [
  { id: 'claude', name: 'Claude Code', file: '.claude/settings.json', help: 'Avisa quando começa, espera você e termina, com os subagentes e as tarefas.' },
  { id: 'codex', name: 'Codex', file: '.codex/config.toml', help: 'Avisa só quando termina.' },
  { id: 'cursor', name: 'Cursor', file: '.cursor/hooks.json', help: 'Avisa quando começa, usa ferramentas e termina, no editor e no cursor-agent.' },
  { id: 'agy', name: 'Antigravity', file: '.gemini/config/hooks.json', help: 'Avisa quando começa, usa ferramentas e termina.' },
  { id: 'gemini', name: 'Gemini CLI', file: '.gemini/settings.json', help: 'Avisa quando começa, usa ferramentas, espera você e termina.' },
  { id: 'copilot', name: 'Copilot CLI', file: '.copilot/hooks/deskweb.json', help: 'Avisa quando começa, usa ferramentas, espera você e termina.' },
  { id: 'opencode', name: 'OpenCode', file: '.config/opencode/plugins/deskweb.js', help: 'Avisa quando começa, usa ferramentas, espera você e termina.' },
] as const
const NAMES: Record<string, string> = Object.fromEntries(CODING.map((agent) => [agent.id, agent.name]))
const STATES: Record<string, string> = { working: 'Trabalhando', waiting: 'Esperando você', done: 'Terminou', error: 'Erro', idle: 'Parada' }
const FORGET = [[10, '10 min'], [30, '30 min'], [60, '1 hora'], [240, '4 horas']] as const
const SHOWN = 8

const agents = useAgents()
const { view, message, settings, address, run, change, copy } = agents
const since = (time: number) => ago(Math.min(time, Date.now()))

const shown = computed(() => view.value?.sessions.filter((s) => !s.muted) ?? [])
const mutedProjects = computed(() => settings.value.projects.filter((p) => p.muted))
/** As de um projeto silenciado voltam com ele. */
const mutedSessions = computed(() => view.value!.sessions.filter((s) => s.muted && !mutedProjects.value.some((p) => inside(s.cwd ?? s.project, p.path))))
const inside = (path: string, folder: string) => path === folder || (path.startsWith(folder) && '/\\'.includes(path[folder.length]!))
const folderOf = (path: string) => path.split(/[\\/]/).pop()!
const projectName = (p: AgentProject) => (p.alias ? `${p.alias} (${folderOf(p.path)})` : folderOf(p.path))
const unmute = (path: string) => change({ projects: settings.value.projects.map((p) => (p.path === path ? { ...p, muted: false } : p)) })

function progress(session: AgentSession) {
  const { detail, subagents, tasks } = session
  // O detalhe por último: é ele que corta quando não cabe.
  return [
    subagents && (subagents === 1 ? t('1 subagente') : t('{count} subagentes', { count: subagents })),
    tasks && t('{done} de {total} tarefas', tasks),
    detail,
  ].filter(Boolean).join(' · ')
}

/** Sessão com o apelido do projeto sendo editado. */
const renaming = ref('')
const alias = ref('')
function rename(session: AgentSession) {
  alias.value = session.folder ? session.project : ''
  renaming.value = session.id
}
async function saveAlias() {
  await run(editAgentProject(renaming.value, { alias: alias.value }))
  renaming.value = ''
}

const connect = (agent: { id: string; name: string }) =>
  run(setAgentHooks(agent.id, true), '{name} conectado. Vale para as sessões abertas daqui em diante.', { name: agent.name })

/** Põe um aviso de teste na mesa, para adaptar em scripts, na CI e no n8n. */
const example = () => `Invoke-RestMethod -Method Post -Uri ${address.value}/v1/cards -Headers @{ Authorization = 'Bearer ${settings.value.token}' } -ContentType 'application/json' -Body '{"id":"teste","title":"Build ok","text":"DeskWeb","level":"ok","source":"script","ttl":600}'`
</script>

<template>
  <div class="stack">
    <p class="intro">{{ t('Veja na mesa o que seus agentes de IA estão fazendo e quem espera você. Os widgets Agentes, Resumo dos agentes e Avisos na mesa estão na Galeria.') }}</p>
    <template v-if="view">
      <AgentsConnection :agents="agents" />
      <template v-if="settings.enabled">
        <section>
          <div class="head">
            <h3>{{ t('Agora') }}</h3>
            <button type="button" :disabled="!view.sessions.length" @click="run(forgetAgents())">{{ t('Esquecer todas') }}</button>
          </div>
          <div class="card list">
            <div v-if="!shown.length" class="none">
              <strong>{{ t('Nenhum agente trabalhando') }}</strong>
              <small>{{ t('Abra um agente conectado e a sessão aparece aqui e no widget Agentes.') }}</small>
            </div>
            <template v-for="(session, index) in shown.slice(0, SHOWN)" :key="session.id">
              <form v-if="renaming === session.id" class="alias" @submit.prevent="saveAlias" @keydown.esc="renaming = ''">
                <label for="agents-alias">{{ t('Apelido de {name}', { name: session.folder ?? session.project }) }}</label>
                <input id="agents-alias" v-model="alias" type="text" maxlength="40" :placeholder="session.folder ?? session.project" />
                <button type="submit" class="primary">{{ t('Salvar') }}</button>
                <button type="button" @click="renaming = ''">{{ t('Cancelar') }}</button>
                <small>{{ t('Aparece aqui e nos widgets. O nome da pasta não muda.') }}</small>
              </form>
              <div v-else class="item">
                <span class="state"><span class="dot" :class="session.state" aria-hidden="true" />{{ t(STATES[session.state] ?? session.state) }}</span>
                <span class="what">
                  <span v-if="session.pinned" class="pin" role="img" :aria-label="t('Fixado')">{{ '\uE718' }}</span>
                  <strong>{{ session.project }}</strong> <span v-if="session.folder" class="dim">({{ session.folder }}) </span><span class="dim">{{ NAMES[session.source] ?? session.source }}</span>
                  <small v-if="progress(session)">{{ progress(session) }}</small>
                </span>
                <small>{{ since(session.since) }}</small>
                <button type="button" class="icon" :popovertarget="`agents-menu-${index}`" :aria-label="t('Opções de {name}', { name: session.project })">{{ '\uE712' }}</button>
                <div :id="`agents-menu-${index}`" popover class="menu" @click="($event.currentTarget as HTMLElement).hidePopover?.()">
                  <button type="button" @click="rename(session)">{{ t('Dar apelido ao projeto') }}</button>
                  <button type="button" @click="run(editAgentProject(session.id, { pinned: !session.pinned }))">{{ session.pinned ? t('Desafixar projeto') : t('Fixar projeto') }}</button>
                  <hr />
                  <button type="button" @click="run(muteAgentSession(session.id, true))">{{ t('Silenciar esta sessão') }}</button>
                  <button type="button" @click="run(editAgentProject(session.id, { muted: true }))">{{ t('Silenciar projeto') }}</button>
                </div>
              </div>
            </template>
            <small v-if="shown.length > SHOWN">{{ t('Mais {count}', { count: shown.length - SHOWN }) }}</small>
            <details v-if="mutedProjects.length + mutedSessions.length">
              <summary>{{ t('Silenciados ({count})', { count: mutedProjects.length + mutedSessions.length }) }}</summary>
              <div v-for="project in mutedProjects" :key="project.path" class="item">
                <span class="what">{{ projectName(project) }} <span class="dim">{{ t('Projeto') }}</span></span>
                <button type="button" :aria-label="t('Voltar a mostrar {name}', { name: projectName(project) })" @click="unmute(project.path)">{{ t('Voltar a mostrar') }}</button>
              </div>
              <div v-for="session in mutedSessions" :key="session.id" class="item">
                <span class="what">{{ session.project }} <span class="dim">{{ t('Sessão, até ela terminar') }}</span></span>
                <button type="button" :aria-label="t('Voltar a mostrar {name}', { name: session.project })" @click="run(muteAgentSession(session.id, false))">{{ t('Voltar a mostrar') }}</button>
              </div>
            </details>
            <SettingRow for="agents-forget" :title="t('Esquecer sessões terminadas depois de')">
              <select id="agents-forget" :value="settings.forgetAfterMinutes" @change="change({ forgetAfterMinutes: Number(($event.target as HTMLSelectElement).value) })">
                <option v-for="[minutes, label] in FORGET" :key="minutes" :value="minutes">{{ t(label) }}</option>
              </select>
            </SettingRow>
          </div>
        </section>

        <section>
          <h3>{{ t('De onde vêm as sessões') }}</h3>
          <div class="card list">
            <SettingRow v-for="agent in CODING" :key="agent.id" :title="agent.name" :help="view.hooks[agent.id] === 'outdated' ? t('Conecte de novo para ver subagentes e tarefas.') : t(agent.help)">
              <button v-if="view.hooks[agent.id] === 'off'" type="button" :data-install="agent.id" :aria-label="t('Conectar {name}', { name: agent.name })" @click="connect(agent)">{{ t('Conectar') }}</button>
              <span v-else class="controls">
                <button v-if="view.hooks[agent.id] === 'outdated'" type="button" class="primary" :aria-label="t('Atualizar {name}', { name: agent.name })" @click="connect(agent)">{{ t('Atualizar') }}</button>
                <span v-else class="badge on">{{ t('Conectado') }}</span>
                <button type="button" :aria-label="t('Remover {name}', { name: agent.name })" @click="run(setAgentHooks(agent.id, false), '{name} desconectado.', { name: agent.name })">{{ t('Remover') }}</button>
              </span>
            </SettingRow>
            <details>
              <summary>{{ t('Arquivos que o DeskWeb altera') }}</summary>
              <small>{{ t('Conectar acrescenta os avisos do DeskWeb ao arquivo do agente e guarda uma cópia ao lado. No Copilot e no OpenCode o arquivo é só do DeskWeb.') }}</small>
              <small class="files">{{ CODING.map((agent) => `${agent.name}: ~/${agent.file}`).join('\n') }}</small>
            </details>
          </div>
          <small class="note">{{ t('Outro agente ou script pode mandar o próprio formato para /v1/agents/events. Veja a API em docs/API.md.') }}</small>
        </section>

        <section>
          <div class="head">
            <h3>{{ t('Avisos na mesa') }}</h3>
            <button type="button" :disabled="!view.cards.length" @click="run(removeCards())">{{ t('Limpar') }}</button>
          </div>
          <div class="card list">
            <div v-for="card in view.cards.slice(0, SHOWN)" :key="card.id" class="item">
              <span class="what"><strong>{{ card.title }}</strong> <span class="dim">{{ card.source }}</span></span>
              <small>{{ since(card.updated) }}</small>
              <button type="button" class="icon" :aria-label="t('Tirar da mesa')" :title="t('Tirar da mesa')" @click="run(removeCards(card.id))">{{ '\uE711' }}</button>
            </div>
            <small v-if="view.cards.length > SHOWN">{{ t('Mais {count}', { count: view.cards.length - SHOWN }) }}</small>
            <SettingRow :title="t('Receber de scripts, da CI e do n8n')" :help="t('O exemplo põe um aviso de teste na mesa. A cópia leva o token: trate como senha.')">
              <button type="button" @click="copy(example())">{{ t('Copiar exemplo') }}</button>
            </SettingRow>
          </div>
        </section>
      </template>
    </template>
    <p v-if="message" class="toast" role="status">{{ message }}</p>
  </div>
</template>

<style scoped>
.head { display: flex; align-items: center; justify-content: space-between; margin-bottom: 8px; }
.head h3 { margin: 0; }
.controls { flex: none; display: flex; align-items: center; gap: 8px; }
.none { padding: 20px; text-align: center; }
.item { display: flex; align-items: center; gap: 12px; }
.item > small { flex: none; }
.item .icon { padding: 5px; border-color: transparent; background: none; font-size: 12px; }
.state { flex: none; display: flex; align-items: center; gap: 7px; width: 130px; }
.what { flex: 1 1 0; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.what small { overflow: hidden; text-overflow: ellipsis; }
.dim { color: var(--dim); }
.dot { flex: none; width: 8px; height: 8px; border-radius: 50%; background: var(--dim); }
.dot.working { background: var(--accent); }
.dot.waiting { background: #f7a93b; }
.dot.done { background: var(--good); }
.dot.error { background: var(--bad); }
.pin { margin-right: 4px; font-family: 'Segoe Fluent Icons', 'Segoe MDL2 Assets', sans-serif; font-size: 11px; color: var(--dim); }
.alias { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; }
.alias input { width: 220px; }
.alias small { flex-basis: 100%; }
details .item { padding: 6px 0 0; }
/* Abre embaixo do botão "…", alinhado à direita dele. */
.menu { position-area: bottom span-left; margin: 4px 0; padding: 4px; border: 1px solid var(--line); border-radius: 8px; background: var(--card); color: inherit; box-shadow: 0 8px 24px rgb(0 0 0 / 0.3); }
.menu button { display: block; width: 100%; border-color: transparent; background: none; text-align: left; }
.menu hr { margin: 4px 0; border: 0; border-top: 1px solid var(--line); }
.files { white-space: pre-line; margin-top: 6px; user-select: text; }
</style>
