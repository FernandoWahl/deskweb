// Compila um arquivo .wallpaper.vue para JS + CSS + manifesto validado.
// Diferente dos widgets (que só importam 'vue'), um papel de parede também pode importar
// helpers do Host: 'deskweb/sky', 'deskweb/astro' e 'deskweb/format'.
//
// O JS gerado é o corpo de uma função:
//   new Function('Vue', '__deskweb__', code)(Vue, deskwebModules)
import { babelParse, compileScript, compileStyle, compileTemplate, parse, type SFCDescriptor } from '@vue/compiler-sfc'
import { ManifestError } from './manifest'
import { parseWallpaperManifest, type WallpaperManifest } from './wallpaper-manifest'
import type { CompileFailure } from './compile'

export interface CompiledWallpaper {
  ok: true
  manifest: WallpaperManifest
  code: string
  css: string
}

export type CompileWallpaperResult = CompiledWallpaper | CompileFailure

const ALLOWED_MODULES: Record<string, string> = {
  vue: 'Vue',
  'deskweb/sky': '__deskweb__.sky',
  'deskweb/astro': '__deskweb__.astro',
  'deskweb/format': '__deskweb__.format',
}

class WallpaperCompileError extends Error {
  constructor(message: string, readonly line?: number) {
    super(message)
  }
}

interface Located {
  message?: string
  loc?: { start?: { line?: number }; line?: number }
}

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

function blockOffset(block: { loc: { start: { line: number } } }): number {
  return block.loc.start.line - 1
}

function checkLanguages(descriptor: SFCDescriptor) {
  const blocks = [descriptor.script, descriptor.scriptSetup, descriptor.template, ...descriptor.styles]
  for (const block of blocks) {
    if (!block) continue
    if (block.src) {
      throw new WallpaperCompileError(`<${block.type} src="..."> não é aceito: o papel de parede é um arquivo só`, block.loc.start.line)
    }
    if (block.lang && !['js', 'html', 'css'].includes(block.lang)) {
      throw new WallpaperCompileError(
        `<${block.type} lang="${block.lang}"> não é aceito nesta versão: use JavaScript, HTML e CSS`,
        block.loc.start.line,
      )
    }
  }
}

function checkImports(descriptor: SFCDescriptor) {
  for (const block of [descriptor.script, descriptor.scriptSetup]) {
    if (!block) continue
    let program
    try {
      program = babelParse(block.content, { sourceType: 'module' }).program
    } catch (error) {
      throw new WallpaperCompileError(`Erro de sintaxe no <script>: ${firstLine((error as Error).message)}`, lineOf(error, blockOffset(block)))
    }
    for (const node of program.body) {
      if (node.type === 'ImportDeclaration') {
        if (node.importKind === 'type') {
          throw new WallpaperCompileError('import type é TypeScript, que não é aceito nesta versão', lineOf(node, blockOffset(block)))
        }
        const source = node.source.value
        if (!(source in ALLOWED_MODULES)) {
          const allowed = Object.keys(ALLOWED_MODULES).map((m) => `'${m}'`).join(', ')
          throw new WallpaperCompileError(
            `Import '${source}' não é permitido (disponíveis: ${allowed})`,
            lineOf(node, blockOffset(block)),
          )
        }
      }
    }
  }
}

function toFunctionBody(moduleCode: string, scopeId?: string): string {
  const program = babelParse(moduleCode, { sourceType: 'module' }).program
  let out = ''
  let last = 0
  const header: string[] = []
  for (const node of program.body) {
    if (node.type === 'ImportDeclaration') {
      const target = ALLOWED_MODULES[node.source.value]
      if (!target) {
        throw new WallpaperCompileError(`Import '${node.source.value}' não é permitido`)
      }
      const parts: string[] = []
      for (const spec of node.specifiers) {
        if (spec.type === 'ImportSpecifier') {
          const imported = spec.imported.type === 'Identifier' ? spec.imported.name : spec.imported.value
          parts.push(imported === spec.local.name ? imported : `${imported}: ${spec.local.name}`)
        } else if (spec.type === 'ImportNamespaceSpecifier') {
          header.push(`const ${spec.local.name} = ${target}`)
        } else {
          header.push(`const ${spec.local.name} = ${target}`)
        }
      }
      if (parts.length) header.push(`const { ${parts.join(', ')} } = ${target}`)
      out += moduleCode.slice(last, node.start!)
      last = node.end!
    } else if (node.type === 'ExportNamedDeclaration' && node.declaration) {
      out += moduleCode.slice(last, node.start!)
      last = node.declaration.start!
    } else if (node.type === 'ExportNamedDeclaration' || node.type === 'ExportDefaultDeclaration' || node.type === 'ExportAllDeclaration') {
      throw new WallpaperCompileError('O papel de parede não pode exportar nada além do componente')
    }
  }
  out += moduleCode.slice(last)
  // <style scoped>: o papel é montado no DOM da página (sem Shadow DOM), então o componente precisa levar o id do escopo.
  const scope = scopeId ? `\n__sfc__.__scopeId = ${JSON.stringify(scopeId)}` : ''
  return `"use strict";\n${header.join(';\n')};\n${out.trim()}${scope}\nreturn __sfc__`
}

function runScript(descriptor: SFCDescriptor, id: string, inlineTemplate: boolean): string {
  const block = (descriptor.scriptSetup ?? descriptor.script)!
  try {
    return compileScript(descriptor, { id, inlineTemplate, genDefaultAs: '__sfc__', isProd: true, sourceMap: false }).content
  } catch (error) {
    const message = firstLine((error as Error).message ?? String(error))
    const where = inlineTemplate && /template/i.test(message) ? '<template>' : '<script>'
    const offset = where === '<template>' && descriptor.template ? blockOffset(descriptor.template) : blockOffset(block)
    throw new WallpaperCompileError(`Erro no ${where}: ${message}`, lineOf(error, offset))
  }
}

function compileComponent(descriptor: SFCDescriptor, filename: string, id: string): string {
  const template = descriptor.template
  if (!template && !descriptor.script && !descriptor.scriptSetup) {
    throw new WallpaperCompileError('O arquivo precisa de um <template>')
  }

  const scopeId = descriptor.styles.some((style) => style.scoped) ? id : undefined
  if (descriptor.scriptSetup) {
    const script = runScript(descriptor, id, true)
    return toFunctionBody(script, scopeId)
  }

  const script = descriptor.script ? runScript(descriptor, id, false) : 'const __sfc__ = {}'
  if (!template) return toFunctionBody(script, scopeId)
  const compiled = compileTemplate({ source: template.content, filename, id, isProd: true })
  if (compiled.errors.length) {
    const error = compiled.errors[0]!
    const message = typeof error === 'string' ? error : error.message
    throw new WallpaperCompileError(
      `Erro no <template>: ${firstLine(message)}`,
      typeof error === 'string' ? template.loc.start.line : lineOf(error, blockOffset(template)),
    )
  }
  return toFunctionBody(`${script}\n${compiled.code}\n__sfc__.render = render`, scopeId)
}

function compileCss(descriptor: SFCDescriptor, filename: string, id: string): string {
  const parts: string[] = []
  for (const style of descriptor.styles) {
    const result = compileStyle({ source: style.content, filename, id, scoped: Boolean(style.scoped), isProd: true })
    if (result.errors.length) {
      throw new WallpaperCompileError(
        `Erro no <style>: ${firstLine(result.errors[0]!.message)}`,
        lineOf(result.errors[0], blockOffset(style)) ?? style.loc.start.line,
      )
    }
    parts.push(result.code.trim())
  }
  return parts.join('\n')
}

export function compileWallpaper(source: string, filename = 'papel.wallpaper.vue'): CompileWallpaperResult {
  try {
    const { descriptor, errors } = parse(source, { filename, sourceMap: false })
    if (errors.length) {
      const error = errors[0]!
      throw new WallpaperCompileError(`Erro de estrutura: ${firstLine(error.message)}`, lineOf(error))
    }
    const blocks = descriptor.customBlocks.filter((b) => b.type === 'wallpaper')
    if (blocks.length === 0) throw new WallpaperCompileError('Falta o bloco <wallpaper> com a configuração (name, options...)')
    if (blocks.length > 1) throw new WallpaperCompileError('Há mais de um bloco <wallpaper>', blocks[1]!.loc.start.line)

    let manifest: WallpaperManifest
    try {
      manifest = parseWallpaperManifest(blocks[0]!.content)
    } catch (error) {
      if (error instanceof ManifestError) {
        throw new WallpaperCompileError(`Configuração: ${error.message}`, blocks[0]!.loc.start.line)
      }
      throw error
    }

    checkLanguages(descriptor)
    checkImports(descriptor)
    const id = `data-v-${hash(filename)}`
    const code = compileComponent(descriptor, filename, id)
    const css = compileCss(descriptor, filename, id)
    return { ok: true, manifest, code, css }
  } catch (error) {
    if (error instanceof WallpaperCompileError) return { ok: false, message: error.message, line: error.line }
    return { ok: false, message: firstLine(error instanceof Error ? error.message : String(error)), line: lineOf(error) }
  }
}
