// Compila um arquivo .widget.vue para o que a página precisa: o JS do componente (já com o template
// compilado) e o CSS. Roda no app, dentro do JavaScriptCore, e nos testes (Vitest).
//
// O JS sai como o corpo de uma função que recebe o Vue e devolve o componente:
//   new Function('Vue', code)(Vue)
// Por isso o widget só pode importar de 'vue': esses imports viram `const { ... } = Vue`.
import { babelParse, compileScript, compileStyle, compileTemplate, parse, type SFCDescriptor } from '@vue/compiler-sfc'
import { parseManifest, ManifestError, type WidgetManifest } from './manifest'

export interface CompiledWidget {
  ok: true
  manifest: WidgetManifest
  code: string
  css: string
}

export interface CompileFailure {
  ok: false
  /** Mensagem para quem escreveu o arquivo */
  message: string
  /** Linha no arquivo (1 = primeira), quando dá para saber */
  line?: number
}

export type CompileResult = CompiledWidget | CompileFailure

class WidgetError extends Error {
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

function checkLanguages(descriptor: SFCDescriptor) {
  const blocks = [descriptor.script, descriptor.scriptSetup, descriptor.template, ...descriptor.styles]
  for (const block of blocks) {
    if (!block) continue
    if (block.src) throw new WidgetError(`<${block.type} src="..."> não é aceito: o widget é um arquivo só`, block.loc.start.line)
    if (block.lang && !['js', 'html', 'css'].includes(block.lang)) {
      throw new WidgetError(`<${block.type} lang="${block.lang}"> não é aceito nesta versão: use JavaScript, HTML e CSS`, block.loc.start.line)
    }
  }
}

/** Só imports de 'vue' (o widget roda sem empacotador). Erra na linha do import proibido. */
function checkImports(descriptor: SFCDescriptor) {
  for (const block of [descriptor.script, descriptor.scriptSetup]) {
    if (!block) continue
    let program
    try {
      program = babelParse(block.content, { sourceType: 'module' }).program
    } catch (error) {
      throw new WidgetError(`Erro de sintaxe no <script>: ${firstLine((error as Error).message)}`, lineOf(error, blockOffset(block)))
    }
    for (const node of program.body) {
      if (node.type === 'ImportDeclaration' && node.source.value !== 'vue') {
        throw new WidgetError(`Só dá para importar de 'vue' (o arquivo importa '${node.source.value}')`, lineOf(node, blockOffset(block)))
      }
      if (node.type === 'ImportDeclaration' && node.importKind === 'type') {
        throw new WidgetError('import type é TypeScript, que não é aceito nesta versão', lineOf(node, blockOffset(block)))
      }
    }
  }
}

/** Troca os `import { a, b as c } from 'vue'` por `const { a, b: c } = Vue` e tira os `export`. */
function toFunctionBody(moduleCode: string): string {
  const program = babelParse(moduleCode, { sourceType: 'module' }).program
  let out = ''
  let last = 0
  const header: string[] = []
  for (const node of program.body) {
    if (node.type === 'ImportDeclaration') {
      const parts: string[] = []
      for (const spec of node.specifiers) {
        if (spec.type === 'ImportSpecifier') {
          const imported = spec.imported.type === 'Identifier' ? spec.imported.name : spec.imported.value
          parts.push(imported === spec.local.name ? imported : `${imported}: ${spec.local.name}`)
        } else if (spec.type === 'ImportNamespaceSpecifier') {
          header.push(`const ${spec.local.name} = Vue`)
        } else {
          header.push(`const ${spec.local.name} = Vue`) // import Vue from 'vue'
        }
      }
      if (parts.length) header.push(`const { ${parts.join(', ')} } = Vue`)
      out += moduleCode.slice(last, node.start!)
      last = node.end!
    } else if (node.type === 'ExportNamedDeclaration' && node.declaration) {
      out += moduleCode.slice(last, node.start!)
      last = node.declaration.start!
    } else if (node.type === 'ExportNamedDeclaration' || node.type === 'ExportDefaultDeclaration' || node.type === 'ExportAllDeclaration') {
      throw new WidgetError('O widget não pode exportar nada além do componente')
    }
  }
  out += moduleCode.slice(last)
  return `"use strict";\n${header.join(';\n')};\n${out.trim()}\nreturn __sfc__`
}

function compileComponent(descriptor: SFCDescriptor, filename: string, id: string): string {
  const template = descriptor.template
  if (!template && !descriptor.script && !descriptor.scriptSetup) throw new WidgetError('O arquivo precisa de um <template>')

  if (descriptor.scriptSetup) {
    // O template entra dentro do setup (inlineTemplate): um bloco de código só.
    const script = runScript(descriptor, id, true)
    return toFunctionBody(script)
  }

  const script = descriptor.script ? runScript(descriptor, id, false) : 'const __sfc__ = {}'
  if (!template) return toFunctionBody(script)
  const compiled = compileTemplate({ source: template.content, filename, id, isProd: true })
  if (compiled.errors.length) {
    const error = compiled.errors[0]!
    const message = typeof error === 'string' ? error : error.message
    throw new WidgetError(`Erro no <template>: ${firstLine(message)}`, typeof error === 'string' ? template.loc.start.line : lineOf(error, blockOffset(template)))
  }
  return toFunctionBody(`${script}\n${compiled.code}\n__sfc__.render = render`)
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
    throw new WidgetError(`Erro no ${where}: ${message}`, lineOf(error, offset))
  }
}

function compileCss(descriptor: SFCDescriptor, filename: string, id: string): string {
  const parts: string[] = []
  for (const style of descriptor.styles) {
    // `scoped` não muda nada: o CSS do widget já fica isolado no Shadow DOM dele.
    const result = compileStyle({ source: style.content, filename, id, scoped: false, isProd: true })
    if (result.errors.length) {
      throw new WidgetError(`Erro no <style>: ${firstLine(result.errors[0]!.message)}`, lineOf(result.errors[0], blockOffset(style)) ?? style.loc.start.line)
    }
    parts.push(result.code.trim())
  }
  return parts.join('\n')
}

export function compileWidget(source: string, filename = 'widget.widget.vue'): CompileResult {
  try {
    const { descriptor, errors } = parse(source, { filename, sourceMap: false })
    if (errors.length) {
      const error = errors[0]!
      throw new WidgetError(`Erro de estrutura: ${firstLine(error.message)}`, lineOf(error))
    }
    const blocks = descriptor.customBlocks.filter((b) => b.type === 'widget')
    if (blocks.length === 0) throw new WidgetError('Falta o bloco <widget> com a configuração (nome, tamanhos...)')
    if (blocks.length > 1) throw new WidgetError('Há mais de um bloco <widget>', blocks[1]!.loc.start.line)
    let manifest: WidgetManifest
    try {
      manifest = parseManifest(blocks[0]!.content)
    } catch (error) {
      if (error instanceof ManifestError) throw new WidgetError(`Configuração: ${error.message}`, blocks[0]!.loc.start.line)
      throw error
    }

    checkLanguages(descriptor)
    checkImports(descriptor)
    const id = `data-v-${hash(filename)}`
    const code = compileComponent(descriptor, filename, id)
    const css = compileCss(descriptor, filename, id)
    return { ok: true, manifest, code, css }
  } catch (error) {
    if (error instanceof WidgetError) return { ok: false, message: error.message, line: error.line }
    return { ok: false, message: firstLine(error instanceof Error ? error.message : String(error)), line: lineOf(error) }
  }
}
