// Os arquivos de idioma (locales/<código>.json, na raiz do repositório), os mesmos do app.
const files = import.meta.glob<Record<string, string>>('../../../locales/*.json', { eager: true, import: 'default' })

/** Traduções por código de idioma ("en", "es"...; o português é a própria chave). Sem as chaves `@language`/`@region`. */
export const TABLES: Record<string, Record<string, string>> = Object.fromEntries(
  Object.entries(files).map(([path, table]) => [
    path.replace(/^.*\/|\.json$/g, ''),
    Object.fromEntries(Object.entries(table).filter(([key]) => !key.startsWith('@'))),
  ]),
)

/** Códigos com texto: o português e os que têm arquivo. */
export const LANGUAGES = ['pt', ...Object.keys(TABLES)]

