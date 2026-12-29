// Menu lateral: os mesmos grupos, nomes e ordem de SettingsView.swift.
export interface Pane {
  id: string
  title: string
  /** Código na fonte Segoe Fluent Icons, que vem com o Windows 11. */
  icon: string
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
      pane('wallpapers', 'Papéis de parede', 0xe91b, { editable: true, perProfile: true }),
      // pane('themes', 'Temas', 0xe790), // com os temas de volta, tire de HIDDEN
      pane('lockScreen', 'Tela de bloqueio', 0xe72e, { editable: true, perProfile: true }),
      pane('widgets', 'Widgets', 0xe80a, { editable: true, perProfile: true }),
      pane('gallery', 'Galeria de widgets', 0xf0e2),
    ],
  },
  { title: 'Telas e perfis', panes: [pane('screens', 'Telas', 0xe7f4, { editable: true, perProfile: true }), pane('profiles', 'Perfis', 0xe716)] },
  { title: 'Dados do computador', panes: [pane('metrics', 'Monitoramento', 0xe9d9, { editable: true })] },
  { title: 'Agentes de IA', panes: [pane('agents', 'Agentes', 0xe99a), pane('mcp', 'MCP', 0xe968)] },
  { title: 'Integrações', panes: [pane('accounts', 'Contas', 0xe77b)] },
  {
    title: 'Documentação',
    panes: [
      pane('wallpaperGuide', 'Guia de papéis de parede', 0xe82d),
      pane('widgetGuide', 'Guia de widgets', 0xe736),
      pane('params', 'Parâmetros', 0xe943),
    ],
  },
]

/** Fora do menu de propósito: os temas serão refeitos. A tela ainda abre com um arquivo `.deskwebtheme`. */
export const HIDDEN: Pane[] = [pane('themes', 'Temas', 0xe790)]

export const FOOTER: Pane[] = [
  pane('backup', 'Backup', 0xe7b8),
  pane('energy', 'Energia', 0xe945, { editable: true }),
  pane('language', 'Idioma e formatos', 0xe774, { editable: true }),
  pane('about', 'Geral e Sobre', 0xe946),
]
