// Contas dos serviços (Accounts.swift). O pedido e a chave são de core/src/accounts.rs.

export type Service = 'github' | 'gitlab' | 'kanbanize' | 'ntfy' | 'opengym' | 'opennutrition'

/** Uma conta na lista, com a chave mascarada. */
export interface AccountRow {
  id: string
  service: Service
  name: string
  url: string
  key: string
  topics: string[]
  uses: number
  feed: { state: 'connecting' | 'connected' | 'failed'; message?: string } | null
}

/** Uma conta em edição. Sem id, é nova. */
export interface Account {
  id: string
  service: Service
  name: string
  url: string
  key: string
  topics?: string | null
  cardMinutes?: number | null
}

export interface ServiceInfo {
  title: string
  icon: string
  url: string
  placeholder: string
  urlHelp: string
  keyHelp: string
}

export const SERVICES: Record<Service, ServiceInfo> = {
  github: {
    title: 'GitHub', icon: '\ue943', url: 'https://github.com', placeholder: 'https://github.com',
    urlHelp: 'github.com ou o endereço do seu GitHub Enterprise Server.',
    keyHelp: 'Token pessoal: clássico com o escopo repo, ou fine-grained com leitura de Pull requests, Actions e Metadata.',
  },
  gitlab: {
    title: 'GitLab', icon: '\ue8ab', url: 'https://gitlab.com', placeholder: 'https://gitlab.com',
    urlHelp: 'gitlab.com ou o endereço do seu GitLab.',
    keyHelp: 'Token pessoal com o escopo read_api.',
  },
  kanbanize: {
    title: 'Kanbanize', icon: '\uf246', url: '', placeholder: 'https://empresa.kanbanize.com',
    urlHelp: 'O endereço da sua empresa no Kanbanize, ou o de um proxy que repita os caminhos /api/v2.',
    keyHelp: 'Chave de API do Kanbanize (Meu perfil › API). Vazio se o endereço for um proxy que já põe a chave.',
  },
  ntfy: {
    title: 'ntfy', icon: '\uea8f', url: 'https://ntfy.sh', placeholder: 'https://ntfy.sh',
    urlHelp: 'ntfy.sh, o endereço do seu servidor ou um ntfy na sua rede (http://localhost:8080).',
    keyHelp: 'Token de acesso (tk_…) ou usuário:senha. Vazio se o servidor não pede login.',
  },
  opengym: {
    title: 'openGym', icon: '\ue95e', url: '', placeholder: 'http://192.168.0.10:8080',
    urlHelp: 'O endereço do seu servidor, o mesmo que você abre no navegador.',
    keyHelp: 'Token do openGym (Settings › Integrations › API tokens). Marque só See em Workouts, Plans e Body weight: o DeskWeb só lê.',
  },
  opennutrition: {
    title: 'openNutrition', icon: '\uec32', url: '', placeholder: 'http://192.168.0.10:3000',
    urlHelp: 'O endereço do seu servidor, o mesmo que você abre no navegador.',
    keyHelp: 'Token do openNutrition (Settings › Connected apps) com summary:read: só os totais do dia, sem os alimentos.',
  },
}

/** Minutos que o card fica na mesa; 0 = até ser tirado. */
export const CARD_MINUTES: [number, string][] = [[10, '10 minutos'], [60, '1 hora'], [24 * 60, '1 dia'], [0, 'Até eu tirar']]
export const DEFAULT_CARD_MINUTES = 60

/** O servidor de um endereço que serve; vazio se não servir. */
export function hostOf(address: string): string {
  try {
    const { protocol, host, search, hash, username } = new URL(address.trim())
    return ['http:', 'https:'].includes(protocol) && !search && !hash && !username ? host : ''
  } catch {
    return ''
  }
}

/** "GitHub · github.com" */
export function suggestedName(service: Service, address: string): string {
  return [SERVICES[service].title, hostOf(address)].filter(Boolean).join(' · ')
}
