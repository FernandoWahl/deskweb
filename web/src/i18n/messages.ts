// Textos das páginas padrão. A chave é o texto em português (como no app Swift); `{nome}` marca o que entra no lugar.
// As traduções ficam em locales/<código>.json, na raiz do repositório: os mesmos arquivos do app. Idioma novo é
// só um arquivo novo lá (ver README). Falta uma tradução: aparece o português (scripts/check-strings.sh avisa).
import { currentFormat } from './format'
import { TABLES } from './locales'

export { LANGUAGES, TABLES } from './locales'

export type Params = Record<string, string | number>

function fill(text: string, params?: Params): string {
  if (!params) return text
  return text.replace(/\{(\w+)\}/g, (match, name: string) => (name in params ? String(params[name]) : match))
}

/** Traduz para o idioma da página (`format.language`). Reativo dentro de computed/template. */
export function t(key: string, params?: Params, language = currentFormat.value.language): string {
  const text = TABLES[language]?.[key] ?? key
  return fill(text, params)
}
