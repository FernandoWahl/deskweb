<script setup lang="ts">
// Ajustes › Temas (ThemesPane.swift): os prontos, os recebidos e o arquivo para compartilhar a mesa.
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { t } from '../i18n/messages'
import { activateProfile, chooseTheme, closeTheme, deleteTheme, keepTheme, previewShare, readThemes, shareTheme, useTheme, type ShareView, type ThemeCard, type ThemesView } from './app'
import ModalBox from './ModalBox.vue'
import type { Model } from './model'
import ThemePreview from './ThemePreview.vue'

const props = defineProps<{ model: Model }>()

const view = ref<ThemesView>()
const reviewing = ref<ThemeCard>()
const accepted = ref<string[]>([])
const shown = ref<string>()
const share = ref<ShareView>()
const name = ref('')
const author = ref('')
const media = ref(false)
const busy = ref(false)
const error = ref('')
const notice = ref<{ text: string; previous?: { id: string; name: string } | null }>()

const sections = computed(() => [
  { title: 'Prontos', cards: view.value?.builtIn ?? [] },
  { title: 'Recebidos', cards: view.value?.received ?? [] },
])

/** Uma ação por vez; o erro aparece na tela. */
async function attempt(action: () => Promise<unknown>) {
  if (busy.value) return
  busy.value = true
  error.value = ''
  try {
    await action()
    await load()
  } catch (reason) {
    error.value = String(reason)
  } finally {
    busy.value = false
  }
}

function review(card: ThemeCard) {
  accepted.value = []
  shown.value = undefined
  reviewing.value = card
}

async function load() {
  view.value = await readThemes()
  if (view.value.open && reviewing.value?.key !== null) review(view.value.open)
  if (view.value.error) {
    error.value = view.value.error
    await closeTheme()
  }
}

async function cancel() {
  const unsaved = reviewing.value?.key === null
  reviewing.value = undefined
  if (unsaved) await closeTheme()
}

const keep = () =>
  attempt(async () => {
    await keepTheme()
    reviewing.value = undefined
  })

const use = (card: ThemeCard) =>
  attempt(async () => {
    const files = [...accepted.value]
    const { missing, previous } = await useTheme(card.key, files)
    reviewing.value = undefined
    const left = missing.length ? ` ${t('Ficou de fora, por não estar neste computador nem na Galeria: %@.').replace('%@', missing.join(', '))}` : ''
    notice.value = { text: t('O tema “%@” está em uso, num perfil com o nome dele.').replace('%@', card.name) + left, previous }
    await props.model.load()
  })

const goBack = (id: string) =>
  attempt(async () => {
    await activateProfile(id)
    notice.value = undefined
    await props.model.load()
  })

const openShare = () => attempt(async () => (share.value = await previewShare()))
const save = () =>
  attempt(async () => {
    const file = await shareTheme(name.value, author.value, media.value)
    if (!file) return
    share.value = undefined
    notice.value = { text: t('Tema salvo em “%@”. Quem receber abre com dois cliques.').replace('%@', file) }
  })

// O app abre temas por dois cliques ou soltos na janela e avisa com `focus`.
const refresh = () => void attempt(async () => {})
onMounted(() => {
  refresh()
  window.addEventListener('focus', refresh)
})
onBeforeUnmount(() => window.removeEventListener('focus', refresh))
</script>

<template>
  <div class="stack">
    <p class="intro">{{ t('Papel de parede, widgets e posições num clique. Cada tema vira um perfil; os seus ficam como estão.') }}</p>
    <div class="buttons">
      <button type="button" :disabled="busy" @click="attempt(chooseTheme)">{{ t('Abrir tema…') }}</button>
      <button type="button" :disabled="busy" @click="openShare">{{ t('Compartilhar minha mesa…') }}</button>
    </div>
    <div v-if="notice" class="card notice" role="status">
      <span>{{ notice.text }}</span>
      <button v-if="notice.previous" type="button" @click="goBack(notice.previous.id)">{{ t('Voltar para “%@”').replace('%@', notice.previous.name) }}</button>
    </div>
    <p v-if="error" class="bad" role="alert">{{ error }}</p>

    <section v-for="section in sections" :key="section.title">
      <h2>{{ t(section.title) }}</h2>
      <p v-if="!section.cards.length" class="intro">{{ t('Os temas que você abrir e guardar aparecem aqui.') }}</p>
      <div class="cards">
        <article v-for="card in section.cards" :key="card.key ?? ''" class="card" :class="{ active: card.active }">
          <ThemePreview :theme="card" />
          <div class="row">
            <strong>{{ card.name }}</strong>
            <span v-if="card.active" class="badge on">{{ t('Em uso') }}</span>
          </div>
          <small>{{ card.contents.join(', ') }}</small>
          <div class="buttons">
            <button type="button" :disabled="busy || card.active" @click="review(card)">{{ section.title === 'Prontos' ? t('Usar tema') : t('Ver e usar…') }}</button>
            <button v-if="section.title === 'Recebidos'" type="button" :disabled="busy" @click="attempt(() => deleteTheme(card.key!))">{{ t('Apagar') }}</button>
          </div>
        </article>
      </div>
    </section>

    <ModalBox v-if="reviewing" :title="t('Usar o tema “%@”?').replace('%@', reviewing.name)" @close="cancel">
      <div class="review">
        <small v-if="reviewing.author">{{ t('Feito por %@').replace('%@', reviewing.author) }}</small>
        <ThemePreview :theme="reviewing" />
        <span>{{ reviewing.contents.join(', ') }}</span>
        <small>{{ t('Vira o perfil “{theme}” e entra em todas as telas agora. O perfil “{profile}” fica como está. A cidade continua a sua.', { theme: reviewing.name, profile: view?.profile ?? '' }) }}</small>
        <small v-if="reviewing.github">{{ t('Pull requests precisa de uma conta do GitHub em Ajustes › Contas.') }}</small>
        <div v-if="reviewing.unknown.length" class="card unknown">
          <strong>{{ t('Este tema traz código que não é da Galeria. Inclua só se você confia em quem mandou.') }}</strong>
          <template v-for="file in reviewing.unknown" :key="file.name">
            <div class="row">
              <label><input v-model="accepted" type="checkbox" :value="file.name" /> {{ t('Incluir %@').replace('%@', file.name) }}</label>
              <button type="button" @click="shown = shown === file.name ? undefined : file.name">{{ t('Ver o código') }}</button>
            </div>
            <textarea v-if="shown === file.name" class="code" readonly rows="10" spellcheck="false" :aria-label="file.name" :value="file.source" />
          </template>
        </div>
        <small v-if="error" class="bad" role="alert">{{ error }}</small>
      </div>
      <template #actions>
        <button type="button" :disabled="busy" @click="cancel">{{ t('Cancelar') }}</button>
        <button v-if="reviewing.key === null" type="button" :disabled="busy" @click="keep">{{ t('Só guardar') }}</button>
        <button type="button" class="primary" :disabled="busy" @click="use(reviewing)">{{ t('Usar tema') }}</button>
      </template>
    </ModalBox>

    <ModalBox v-if="share" :title="t('Compartilhar minha mesa')" @close="share = undefined">
      <form id="share" class="review" @submit.prevent="save">
        <label class="row">{{ t('Nome do tema') }} <input v-model="name" type="text" maxlength="60" required autofocus /></label>
        <label class="row">{{ t('Seu nome (opcional)') }} <input v-model="author" type="text" maxlength="60" /></label>
        <strong>{{ t('Vai no arquivo') }}</strong>
        <span>{{ share.contents.join(', ') }}</span>
        <span v-if="share.own.length" class="warn">{{ t('O código do que não é da Galeria: %@. Se você escreveu alguma chave nele, tire antes.').replace('%@', share.own.join(', ')) }}</span>
        <template v-if="share.media">
          <label><input v-model="media" type="checkbox" /> {{ t('Incluir fotos e vídeos (%lld)').replace('%lld', String(share.media)) }}</label>
          <small>{{ t('Vão como estão, até 100 MB, com o que a câmera gravou neles, como o lugar da foto.') }}</small>
        </template>
        <strong>{{ t('Nunca vai') }}</strong>
        <span>{{ t('Contas, chaves e senhas, calendários, sua cidade, as URLs das telas, atalhos e o texto das notas e listas.') }}</span>
        <small>{{ t('Abre no Mac e no Windows.') }}</small>
        <small v-if="error" class="bad" role="alert">{{ error }}</small>
      </form>
      <template #actions>
        <button type="button" :disabled="busy" @click="share = undefined">{{ t('Cancelar') }}</button>
        <button type="submit" form="share" class="primary" :disabled="busy || !name.trim()">{{ t('Salvar arquivo…') }}</button>
      </template>
    </ModalBox>
  </div>
</template>

<style scoped>
.buttons { display: flex; flex-wrap: wrap; gap: 8px; }
.notice { display: flex; align-items: center; justify-content: space-between; gap: 16px; padding: 12px 16px; border-color: var(--good); }
.cards { display: grid; grid-template-columns: repeat(auto-fill, minmax(210px, 1fr)); gap: 14px; }
article { display: grid; gap: 10px; align-content: start; padding: 12px; }
article.active { border-color: var(--accent); }
.review { display: grid; gap: 10px; }
.review .theme-preview { max-width: 340px; }
.unknown { display: grid; gap: 8px; padding: 12px; border-color: var(--warn); }
.warn { color: var(--warn); }
.bad { margin: 0; color: var(--bad); }
.code { white-space: pre; font: 11px ui-monospace, Consolas, monospace; }
</style>
