// Núcleo comum do compilador de widgets (compile.ts) e de papéis de parede (wallpaper-compile.ts).
// Compila um arquivo .vue de bloco único para o que a página precisa: o JS do componente (já com o
// template compilado), o CSS e o manifesto validado. Roda no app, dentro do JavaScriptCore, e nos
// testes (Vitest).
//
// O JS sai como o corpo de uma função que recebe os módulos permitidos e devolve o componente, por
// exemplo `new Function('Vue', code)(Vue)`. Por isso os imports viram `const { ... } = <módulo>`.
import { babelParse, compileScript, compileStyle, compileTemplate, parse, type SFCDescriptor } from '@vue/compiler-sfc'
import { ManifestError } from './manifest'

export interface CompileFailure {
  ok: false
  /** Mensagem para quem escreveu o arquivo */
  message: string
  /** Linha no arquivo (1 = primeira), quando dá para saber */
  line?: number
}

export interface CompiledSfc<M> {
  ok: true
  manifest: M
  code: string
  css: string
}

/** O que muda entre widget e papel de parede. */
export interface SfcProfile<M> {
  /** Nome nas mensagens: "o widget", "o papel de parede". */
  noun: string
  /** Bloco com a configuração (`<widget>`, `<wallpaper>`) e o exemplo do que vai nele. */
  block: string
  blockHint: string
  /** Módulos que o arquivo pode importar e a expressão que os substitui no código gerado. */
  modules: Record<string, string>
  /** Mensagem para um import fora de `modules`. */
  forbiddenImport: (source: string) => string
  /**
   * `<style scoped>` vale de verdade? Os widgets ficam num Shadow DOM (o CSS já é isolado); os papéis de
   * parede são montados no DOM da página e precisam do id do escopo.
   */
  scopedStyles: boolean
  parseManifest: (text: string) => M
}

class SfcError extends Error {
  constructor(message: string, readonly line?: number) {
    super(message)
  }
}

interface Located {
  message?: string
  loc?: { start?: { line?: number }; line?: number }
}

/** Linha de um erro do compilador do Vue ou do Babel, já somada ao início do bloco (`offset`). */
function lineOf(error: unknown, offset = 0): number | undefined {
  const loc = (error as Located)?.loc
  const line = loc?.start?.line ?? loc?.line
  return typeof line === 'number' ? line + offset : undefined
}

function firstLine(message: string): string {
  return (message.split('\n')[0] ?? '').trim()
}

function hash(text: string): string {
  let h = 5381
  for (let i = 0; i < text.length; i++) h = ((h << 5) + h + text.charCodeAt(i)) | 0
  return (h >>> 0).toString(16)
}

/** Linha (no arquivo) onde começa o conteúdo de um bloco, menos 1: some à linha dentro do bloco. */
function blockOffset(block: { loc: { start: { line: number } } }): number {
  return block.loc.start.line - 1
}

function checkLanguages(descriptor: SFCDescriptor, noun: string) {
  const blocks = [descriptor.script, descriptor.scriptSetup, descriptor.template, ...descriptor.styles]
  for (const block of blocks) {
    if (!block) continue
    if (block.src) throw new SfcError(`<${block.type} src="..."> não é aceito: ${noun} é um arquivo só`, block.loc.start.line)
    if (block.lang && !['js', 'html', 'css'].includes(block.lang)) {
      throw new SfcError(`<${block.type} lang="${block.lang}"> não é aceito nesta versão: use JavaScript, HTML e CSS`, block.loc.start.line)
    }
  }
}

/** Só imports dos módulos permitidos (o arquivo roda sem empacotador). Erra na linha do import proibido. */
function checkImports<M>(descriptor: SFCDescriptor, profile: SfcProfile<M>) {
  for (const block of [descriptor.script, descriptor.scriptSetup]) {
    if (!block) continue
    let program
    try {
      program = babelParse(block.content, { sourceType: 'module' }).program
    } catch (error) {
      throw new SfcError(`Erro de sintaxe no <script>: ${firstLine((error as Error).message)}`, lineOf(error, blockOffset(block)))
    }
    for (const node of program.body) {
      if (node.type !== 'ImportDeclaration') continue
      if (!(node.source.value in profile.modules)) {
        throw new SfcError(profile.forbiddenImport(node.source.value), lineOf(node, blockOffset(block)))
      }
      if (node.importKind === 'type') {
        throw new SfcError('import type é TypeScript, que não é aceito nesta versão', lineOf(node, blockOffset(block)))
      }
    }
  }
}

/** Troca os `import { a, b as c } from 'vue'` por `const { a, b: c } = Vue` e tira os `export`. */
function toFunctionBody<M>(moduleCode: string, profile: SfcProfile<M>, scopeId?: string): string {
  const program = babelParse(moduleCode, { sourceType: 'module' }).program
  let out = ''
  let last = 0
  const header: string[] = []
  for (const node of program.body) {
    if (node.type === 'ImportDeclaration') {
      const target = profile.modules[node.source.value]
      if (!target) throw new SfcError(profile.forbiddenImport(node.source.value))
      const parts: string[] = []
      for (const spec of node.specifiers) {
        if (spec.type === 'ImportSpecifier') {
          const imported = spec.imported.type === 'Identifier' ? spec.imported.name : spec.imported.value
          parts.push(imported === spec.local.name ? imported : `${imported}: ${spec.local.name}`)
        } else {
          header.push(`const ${spec.local.name} = ${target}`) // import * as X / import X from '...'
        }
      }
      if (parts.length) header.push(`const { ${parts.join(', ')} } = ${target}`)
      out += moduleCode.slice(last, node.start!)
      last = node.end!
    } else if (node.type === 'ExportNamedDeclaration' && node.declaration) {
      out += moduleCode.slice(last, node.start!)
      last = node.declaration.start!
    } else if (node.type === 'ExportNamedDeclaration' || node.type === 'ExportDefaultDeclaration' || node.type === 'ExportAllDeclaration') {
      throw new SfcError(`${capitalize(profile.noun)} não pode exportar nada além do componente`)
    }
  }
  out += moduleCode.slice(last)
  const scope = scopeId ? `\n__sfc__.__scopeId = ${JSON.stringify(scopeId)}` : ''
  return `"use strict";\n${header.join(';\n')};\n${out.trim()}${scope}\nreturn __sfc__`
}

function capitalize(text: string): string {
  return text.charAt(0).toUpperCase() + text.slice(1)
}

function runScript(descriptor: SFCDescriptor, id: string, inlineTemplate: boolean): string {
  const block = (descriptor.scriptSetup ?? descriptor.script)!
  try {
    return compileScript(descriptor, { id, inlineTemplate, genDefaultAs: '__sfc__', isProd: true, sourceMap: false }).content
  } catch (error) {
    const message = firstLine((error as Error).message ?? String(error))
    const where = inlineTemplate && /template/i.test(message) ? '<template>' : '<script>'
    // Erros do template compilado junto vêm com a linha dentro do template.
    const offset = where === '<template>' && descriptor.template ? blockOffset(descriptor.template) : blockOffset(block)
    throw new SfcError(`Erro no ${where}: ${message}`, lineOf(error, offset))
  }
}

function compileComponent<M>(descriptor: SFCDescriptor, filename: string, id: string, profile: SfcProfile<M>): string {
  const template = descriptor.template
  if (!template && !descriptor.script && !descriptor.scriptSetup) throw new SfcError('O arquivo precisa de um <template>')
  const scopeId = profile.scopedStyles && descriptor.styles.some((style) => style.scoped) ? id : undefined

  if (descriptor.scriptSetup) {
    // O template entra dentro do setup (inlineTemplate): um bloco de código só.
    return toFunctionBody(runScript(descriptor, id, true), profile, scopeId)
  }

  const script = descriptor.script ? runScript(descriptor, id, false) : 'const __sfc__ = {}'
  if (!template) return toFunctionBody(script, profile, scopeId)
  const compiled = compileTemplate({ source: template.content, filename, id, isProd: true })
  if (compiled.errors.length) {
    const error = compiled.errors[0]!
    const message = typeof error === 'string' ? error : error.message
    throw new SfcError(`Erro no <template>: ${firstLine(message)}`, typeof error === 'string' ? template.loc.start.line : lineOf(error, blockOffset(template)))
  }
  return toFunctionBody(`${script}\n${compiled.code}\n__sfc__.render = render`, profile, scopeId)
}

function compileCss<M>(descriptor: SFCDescriptor, filename: string, id: string, profile: SfcProfile<M>): string {
  const parts: string[] = []
  for (const style of descriptor.styles) {
    const scoped = profile.scopedStyles && Boolean(style.scoped)
    const result = compileStyle({ source: style.content, filename, id, scoped, isProd: true })
    if (result.errors.length) {
      throw new SfcError(`Erro no <style>: ${firstLine(result.errors[0]!.message)}`, lineOf(result.errors[0], blockOffset(style)) ?? style.loc.start.line)
    }
    parts.push(result.code.trim())
  }
  return parts.join('\n')
}

function readManifest<M>(descriptor: SFCDescriptor, profile: SfcProfile<M>): M {
  const blocks = descriptor.customBlocks.filter((b) => b.type === profile.block)
  if (blocks.length === 0) throw new SfcError(`Falta o bloco <${profile.block}> com a configuração (${profile.blockHint})`)
  if (blocks.length > 1) throw new SfcError(`Há mais de um bloco <${profile.block}>`, blocks[1]!.loc.start.line)
  try {
    return profile.parseManifest(blocks[0]!.content)
  } catch (error) {
    if (error instanceof ManifestError) throw new SfcError(`Configuração: ${error.message}`, blocks[0]!.loc.start.line)
    throw error
  }
}

export function compileSfc<M>(source: string, filename: string, profile: SfcProfile<M>): CompiledSfc<M> | CompileFailure {
  try {
    const { descriptor, errors } = parse(source, { filename, sourceMap: false })
    if (errors.length) {
      const error = errors[0]!
      throw new SfcError(`Erro de estrutura: ${firstLine(error.message)}`, lineOf(error))
    }
    const manifest = readManifest(descriptor, profile)
    checkLanguages(descriptor, profile.noun)
    checkImports(descriptor, profile)
    const id = `data-v-${hash(filename)}`
    const code = compileComponent(descriptor, filename, id, profile)
    const css = compileCss(descriptor, filename, id, profile)
    return { ok: true, manifest, code, css }
  } catch (error) {
    if (error instanceof SfcError) return { ok: false, message: error.message, line: error.line }
    return { ok: false, message: firstLine(error instanceof Error ? error.message : String(error)), line: lineOf(error) }
  }
}
