// Menu lateral: os mesmos grupos, nomes e ordem de SettingsView.swift. `ready` = já existe no Windows.
export interface Pane {
  id: string
  title: string
  /** Código na fonte Segoe Fluent Icons, que vem com o Windows 11. */
  icon: string
  ready?: boolean
  /** Tem algo para salvar: mostra a barra Reverter/Salvar. */
  editable?: boolean
  /** O que ela edita é de cada perfil. */
  perProfile?: boolean
}

const pane = (id: string, title: string, icon: number, rest: Partial<Pane> = {}): Pane => ({
  id,
  title,
  icon: String.fromCharCode(icon),
  ...rest,
})

export const GROUPS: { title: string; panes: Pane[] }[] = [
  {
    title: '',
    panes: [
      pane('wallpapers', 'Papéis de parede', 0xe91b, { ready: true, editable: true, perProfile: true }),
      pane('lockScreen', 'Tela de bloqueio', 0xe72e, { ready: true, editable: true, perProfile: true }),
      pane('widgets', 'Widgets', 0xe80a, { ready: true, editable: true, perProfile: true }),
      pane('gallery', 'Galeria de widgets', 0xf0e2, { ready: true }),
    ],
  },
  { title: 'Dados do computador', panes: [pane('metrics', 'Monitoramento', 0xe9d9, { ready: true, editable: true })] },
  { title: 'Páginas por URL', panes: [pane('screens', 'Telas e URLs', 0xe7f4, { ready: true, editable: true, perProfile: true })] },
  { title: 'Integrações', panes: [pane('accounts', 'Contas', 0xe77b, { ready: true }), pane('agents', 'Agentes de IA', 0xe99a, { ready: true })] },
  {
    title: 'Documentação',
    panes: [
      pane('wallpaperGuide', 'Guia de papéis de parede', 0xe82d, { ready: true }),
      pane('widgetGuide', 'Guia de widgets', 0xe736, { ready: true }),
      pane('params', 'Parâmetros', 0xe943, { ready: true }),
    ],
  },
]

export const FOOTER: Pane[] = [
  pane('profiles', 'Perfis', 0xe716, { ready: true }),
  pane('backup', 'Backup', 0xe7b8, { ready: true }),
  pane('energy', 'Energia', 0xe945, { ready: true, editable: true }),
  pane('language', 'Idioma e formatos', 0xe774, { ready: true, editable: true }),
  pane('about', 'Geral e Sobre', 0xe946, { ready: true }),
]
