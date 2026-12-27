import { computed, shallowRef, type ComputedRef } from 'vue'
import type { DeskContext, DeskwebAPI, SystemSnapshot } from './types'

export interface DeskwebState {
  /** Tela, mesa, modo interação e ajustes da página; null fora do DeskWeb. */
  context: ComputedRef<DeskContext | null>
  /** Métricas ligadas nos Ajustes; vazio fora do DeskWeb ou com tudo desligado. */
  system: ComputedRef<SystemSnapshot>
  /** Versão da ponte do app; null fora do DeskWeb. */
  version: ComputedRef<string | null>
  /** Para de ouvir os eventos (útil em testes). */
  stop: () => void
}

function contextOf(api: DeskwebAPI): DeskContext {
  const { platform, screen, space, interactive, settings, weather, widgets, format, reducedMotion, calm, agents, inbox, calendar, reminders, wallpaper, nowPlaying, profiles, iss } = api
  return {
    platform,
    screen,
    space,
    interactive,
    settings,
    weather: weather ?? null,
    widgets: widgets ?? null,
    format,
    reducedMotion,
    calm: calm === true,
    agents: agents ?? [],
    inbox: inbox ?? [],
    // Agenda e lembretes: undefined (versão antiga do app) é diferente de null (fora da página padrão) para os widgets.
    calendar,
    reminders,
    wallpaper: wallpaper ?? null,
    // Tocando agora: undefined em versão antiga, null desligado ou sem nada tocando.
    nowPlaying,
    // Perfis: undefined em versão antiga.
    profiles,
    // Órbita da ISS: só com um Céu ativo e depois da primeira busca no Celestrak.
    iss: iss ?? null,
  }
}

/** Liga o estado reativo a `window.deskweb` e aos eventos `deskweb:change` e `deskweb:system`. */
export function createDeskweb(win: Window = window): DeskwebState {
  const api = win.deskweb
  const context = shallowRef<DeskContext | null>(api ? contextOf(api) : null)
  const system = shallowRef<SystemSnapshot>(api?.system ?? {})
  const version = shallowRef<string | null>(api?.version ?? null)

  const onChange = (event: WindowEventMap['deskweb:change']) => {
    context.value = contextOf(event.detail)
    version.value = event.detail.version
  }
  const onSystem = (event: WindowEventMap['deskweb:system']) => {
    system.value = event.detail
  }

  win.addEventListener('deskweb:change', onChange)
  win.addEventListener('deskweb:system', onSystem)

  return {
    context: computed(() => context.value),
    system: computed(() => system.value),
    version: computed(() => version.value),
    stop: () => {
      win.removeEventListener('deskweb:change', onChange)
      win.removeEventListener('deskweb:system', onSystem)
    },
  }
}

let shared: DeskwebState | null = null

/** Estado compartilhado por todos os componentes da página. */
export function useDeskweb(): DeskwebState {
  shared ??= createDeskweb()
  return shared
}
