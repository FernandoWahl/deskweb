// Rascunho dos ajustes: nada é gravado até Salvar, como no app do Mac.
import { computed, ref, watch } from 'vue'
import { setFormat } from '../i18n/format'
import { t } from '../i18n/messages'
import { readSettings, readStatus, saveSettings, type Overview, type Settings, type Status } from './app'

const clone = <T>(value: T): T => JSON.parse(JSON.stringify(value)) as T

export function createModel() {
  const overview = ref<Overview | null>(null)
  const draft = ref<Settings | null>(null)
  const status = ref<Status | null>(null)
  const message = ref('')

  const saved = computed(() => overview.value && clone(overview.value.settings))
  const hasChanges = computed(() => JSON.stringify(draft.value) !== JSON.stringify(saved.value))
  const wallpaperId = computed(() => draft.value?.page.wallpaperId ?? overview.value?.wallpaperId)

  // "Salvo." e avisos valem até a próxima mudança.
  watch(draft, () => hasChanges.value && (message.value = ''), { deep: true })

  function show(next: Overview) {
    overview.value = next
    draft.value = clone(next.settings)
    setFormat(next.format)
    document.documentElement.lang = next.format.locale
  }

  /** Relê do app; com mudanças por salvar, não mexe em nada. */
  async function load() {
    if (overview.value && hasChanges.value) return
    try {
      const next = await readSettings()
      if (!overview.value || !hasChanges.value) show(next)
    } catch (error) {
      message.value = String(error)
    }
  }

  async function save() {
    if (!draft.value) return
    try {
      show(await saveSettings(draft.value))
      message.value = t('Salvo.')
    } catch (error) {
      message.value = t('Não foi possível salvar: {error}', { error: String(error) })
    }
  }

  function revert() {
    if (saved.value) draft.value = clone(saved.value)
    message.value = ''
  }

  async function refreshStatus() {
    try {
      status.value = await readStatus()
    } catch (error) {
      message.value = String(error)
    }
  }

  return { overview, draft, status, message, hasChanges, wallpaperId, load, save, revert, refreshStatus }
}

export type Model = ReturnType<typeof createModel>
