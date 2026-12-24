// Rascunho dos ajustes: nada é gravado até Salvar, como no app do Mac.
import { computed, ref, watch } from 'vue'
import { setFormat } from '../i18n/format'
import { t } from '../i18n/messages'
import { activateProfile, readProfiles, readSettings, readStatus, saveSettings, setPaused, type Overview, type Settings, type Status } from './app'
import type { ProfilesView } from './profiles'

const clone = <T>(value: T): T => JSON.parse(JSON.stringify(value)) as T

export function createModel() {
  const overview = ref<Overview | null>(null)
  const draft = ref<Settings | null>(null)
  const status = ref<Status | null>(null)
  const message = ref('')
  const profiles = ref<ProfilesView | null>(null)
  /** Perfil em edição, escolhido pela pessoa; sem escolha, acompanha o ativo. */
  const chosen = ref<string>()

  const saved = computed(() => overview.value && clone(overview.value.settings))
  const hasChanges = computed(() => JSON.stringify(draft.value) !== JSON.stringify(saved.value))
  const wallpaperId = computed(() => draft.value?.page.wallpaperId ?? overview.value?.wallpaperId)

  const editing = computed(() => overview.value?.editing)

  // "Salvo." e avisos valem até a próxima mudança.
  watch(draft, () => hasChanges.value && (message.value = ''), { deep: true })

  function show(next: Overview) {
    overview.value = next
    profiles.value = next.profiles
    draft.value = clone(next.settings)
    setFormat(next.format)
    document.documentElement.lang = next.format.locale
  }

  /** Relê do app; com mudanças por salvar, não mexe em nada. */
  async function load() {
    if (overview.value && hasChanges.value) return
    try {
      const next = await readSettings(chosen.value)
      if (!overview.value || !hasChanges.value) show(next)
    } catch (error) {
      report(error)
    }
  }

  async function save() {
    if (!draft.value || !editing.value) return
    try {
      show(await saveSettings(draft.value, editing.value))
      message.value = t('Salvo.')
    } catch (error) {
      message.value = t('Não foi possível salvar: {error}', { error: String(error) })
    }
  }

  function revert() {
    if (saved.value) draft.value = clone(saved.value)
    message.value = ''
  }

  function report(error: unknown) {
    message.value = String(error)
  }

  async function pause(on: boolean) {
    status.value = await setPaused(on)
  }

  async function refreshStatus() {
    try {
      status.value = await readStatus()
    } catch (error) {
      report(error)
    }
  }

  /** Editar um perfil não o ativa. Com mudanças por salvar, continua no mesmo. */
  async function editProfile(id: string) {
    if (hasChanges.value) return
    chosen.value = id === profiles.value?.active ? undefined : id
    await load()
  }

  async function runProfiles(action: () => Promise<ProfilesView>) {
    try {
      profiles.value = await action()
      message.value = ''
      await load()
    } catch (error) {
      message.value = t('Não deu certo: {error}', { error: String(error) })
    }
  }

  async function activate(id: string) {
    if (!hasChanges.value) chosen.value = undefined
    await runProfiles(() => activateProfile(id))
  }

  async function refreshProfiles() {
    // Trocar os dados apagaria o que a pessoa está digitando numa regra.
    if (document.activeElement instanceof HTMLInputElement) return
    try {
      profiles.value = await readProfiles()
    } catch (error) {
      report(error)
    }
  }

  return { report, pause, profiles, editing, editProfile, runProfiles, activate, refreshProfiles, overview, draft, status, message, hasChanges, wallpaperId, load, save, revert, refreshStatus }
}

export type Model = ReturnType<typeof createModel>
