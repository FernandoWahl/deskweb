import ts from 'typescript'
import { describe, expect, it } from 'vitest'

/**
 * Os exemplos de `contract/fixtures` conferidos pelo compilador contra `types.ts`. Como o JSON entra como literal,
 * campo a mais, campo faltando e valor fora da lista viram erro. O app confere os mesmos arquivos em `ContractTests.swift`.
 */
const web = ts.sys.getCurrentDirectory()
const fixture = (name: string) => ts.sys.readFile(`${web}/../contract/fixtures/${name}.json`)!

/** Tudo obrigatório, em qualquer nível: campo novo em `types.ts` tem de entrar no exemplo completo. */
const FULL = `type Full<T> = T extends (infer U)[] ? Full<U>[]
  : T extends object ? (string extends keyof T ? T : { [K in keyof T]-?: Full<NonNullable<T[K]>> }) : T\n`

function errors(sources: Record<string, string>): string[] {
  const files = new Map(Object.entries(sources).map(([name, text]) => [`${web}/src/deskweb/__${name}.ts`, text]))
  const options: ts.CompilerOptions = {
    strict: true, noEmit: true, skipLibCheck: true, types: [], target: ts.ScriptTarget.ES2022,
    module: ts.ModuleKind.ESNext, moduleResolution: ts.ModuleResolutionKind.Bundler, lib: ['lib.es2022.d.ts', 'lib.dom.d.ts'],
  }
  const host = ts.createCompilerHost(options)
  const { getSourceFile, fileExists, readFile } = host
  host.fileExists = (file) => files.has(file) || fileExists(file)
  host.readFile = (file) => files.get(file) ?? readFile(file)
  host.getSourceFile = (file, target, ...rest) =>
    files.has(file) ? ts.createSourceFile(file, files.get(file)!, target) : getSourceFile(file, target, ...rest)
  const program = ts.createProgram([...files.keys()], options, host)
  return ts.getPreEmitDiagnostics(program).map((d) => `${d.file?.fileName.split('/').pop()}: ${ts.flattenDiagnosticMessageText(d.messageText, ' ')}`)
}

const check = (type: string, json: string) => `import type { DeskContext, SystemSnapshot } from './types'\n${FULL}export const value: ${type} = ${json}\n`

describe('contrato com o app', () => {
  it('os exemplos batem com types.ts', () => {
    expect(errors({
      contextFull: check('Full<DeskContext>', fixture('context-full')),
      contextMinimal: check('DeskContext', fixture('context-minimal')),
      contextWindows: check('DeskContext', fixture('context-windows')),
      systemFull: check('Full<SystemSnapshot>', fixture('system-full')),
      systemWindows: check('SystemSnapshot', fixture('system-windows')),
    })).toEqual([])
  }, 30_000)

  it('acusa campo a mais, campo faltando e valor desconhecido', () => {
    const windows = JSON.parse(fixture('context-windows'))
    const { screen: _screen, ...noScreen } = windows
    const found = errors({
      extra: check('DeskContext', JSON.stringify({ ...windows, novidade: 1 })),
      missing: check('DeskContext', JSON.stringify(noScreen)),
      value: check('DeskContext', JSON.stringify({ ...windows, platform: 'amiga' })),
    })
    expect(found.map((e) => e.split(':')[0]).sort()).toEqual(['__extra.ts', '__missing.ts', '__value.ts'])
  }, 30_000)
})
