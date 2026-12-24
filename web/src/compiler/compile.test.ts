// @vitest-environment node
import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'
import * as Vue from 'vue'
import { renderToString } from 'vue/server-renderer'
import { describe, expect, it } from 'vitest'
import { compileWidget, type CompiledWidget, type CompileFailure } from './compile'
import { defaultOptions, parseManifest } from './manifest'

const TEMPLATES = join(__dirname, '../../widget-templates')

function ok(source: string): CompiledWidget {
  const result = compileWidget(source, 'teste.widget.vue')
  if (!result.ok) throw new Error(`não compilou: ${result.message} (linha ${result.line})`)
  return result
}

function failure(source: string): CompileFailure {
  const result = compileWidget(source, 'teste.widget.vue')
  if (result.ok) throw new Error('compilou, mas devia falhar')
  return result
}

async function render(widget: CompiledWidget, props: Record<string, unknown>): Promise<string> {
  const component = new Function('Vue', widget.code)(Vue)
  return renderToString(Vue.createSSRApp({ render: () => Vue.h(component, props) }))
}

const MANIFEST = '<widget>\n{ "name": "Teste", "size": { "default": [2, 1] } }\n</widget>\n'
const size = { cols: 2, rows: 1, width: 250, height: 120 }

describe('compileWidget', () => {
  it.each(readdirSync(TEMPLATES).filter((f) => f.endsWith('.widget.vue')))('compila e renderiza o modelo %s', async (file) => {
    const widget = ok(readFileSync(join(TEMPLATES, file), 'utf8'))
    expect(widget.manifest.name).not.toBe('')
    const html = await render(widget, { size, options: defaultOptions(widget.manifest), system: {}, context: null })
    expect(html).toContain('class="card')
  })

  it('o contador mostra os dias até a data escolhida', async () => {
    const widget = ok(readFileSync(join(TEMPLATES, 'contador-de-dias.widget.vue'), 'utf8'))
    const target = new Date()
    target.setDate(target.getDate() + 10)
    const date = `${target.getFullYear()}-${String(target.getMonth() + 1).padStart(2, '0')}-${String(target.getDate()).padStart(2, '0')}`
    const html = await render(widget, { size, options: { ...defaultOptions(widget.manifest), data: date, titulo: 'Lisboa' }, system: {}, context: null })
    expect(html).toContain('>10</b>')
    expect(html).toContain('para Lisboa')
  })

  it('a métrica do Mac lê o Monitoramento', async () => {
    const widget = ok(readFileSync(join(TEMPLATES, 'metrica-do-mac.widget.vue'), 'utf8'))
    const html = await render(widget, { size, options: defaultOptions(widget.manifest), system: { cpu: { usage: 91.6 } }, context: null })
    expect(html).toContain('92')
    expect(html).toContain('alto')
  })

  it('troca os imports de vue por const { } = Vue e devolve o componente', () => {
    const widget = ok(`${MANIFEST}<script setup>\nimport { ref as r, computed } from 'vue'\nconst n = r(1)\nconst d = computed(() => n.value * 2)\n</script>\n<template><b>{{ d }}</b></template>`)
    expect(widget.code).not.toMatch(/\bimport\b/)
    expect(widget.code).not.toMatch(/\bexport\b/)
    expect(widget.code).toContain('ref: r')
    expect(widget.code.trim().endsWith('return __sfc__')).toBe(true)
  })

  it('aceita só template, e <script> comum', async () => {
    expect(await render(ok(`${MANIFEST}<template><i>oi</i></template>`), {})).toBe('<i>oi</i>')
    const plain = ok(`${MANIFEST}<script>\nexport default { data: () => ({ n: 3 }) }\n</script>\n<template><i>{{ n }}</i></template>`)
    expect(await render(plain, {})).toBe('<i>3</i>')
  })

  it('junta o CSS dos blocos <style>', () => {
    const widget = ok(`${MANIFEST}<template><i/></template>\n<style>i { color: red }</style>\n<style scoped>b { color: blue }</style>`)
    expect(widget.css).toContain('color: red')
    expect(widget.css).toContain('color: blue')
    expect(widget.css).not.toContain('data-v')
  })

  it('sem o bloco <widget>', () => {
    expect(failure('<template><i/></template>').message).toContain('Falta o bloco <widget>')
  })

  it('JSON inválido aponta a linha do bloco', () => {
    const f = failure('\n\n<widget>\n{ "name": }\n</widget>\n<template><i/></template>')
    expect(f.message).toContain('JSON')
    expect(f.line).toBe(3)
  })

  it('import de outro pacote, na linha certa', () => {
    const f = failure(`${MANIFEST}<script setup>\nimport { ref } from 'vue'\nimport axios from 'axios'\n</script>\n<template><i/></template>`)
    expect(f.message).toContain("'axios'")
    expect(f.line).toBe(6)
  })

  it('erro de sintaxe no script, com linha', () => {
    const f = failure(`${MANIFEST}<script setup>\nconst a = 1\nconst b = }\n</script>\n<template><i/></template>`)
    expect(f.message).toContain('<script>')
    expect(f.line).toBe(6)
  })

  it('erro no template', () => {
    const f = failure(`${MANIFEST}<script setup>\nconst a = 1\n</script>\n<template>\n<div>\n<b>{{ a </b>\n</div>\n</template>`)
    expect(f.message).toMatch(/template|estrutura/i)
    expect(f.line).toBeGreaterThanOrEqual(8)
  })

  it('TypeScript e src externo não são aceitos', () => {
    expect(failure(`${MANIFEST}<script setup lang="ts">\nconst a: number = 1\n</script>\n<template><i/></template>`).message).toContain('lang="ts"')
    expect(failure(`${MANIFEST}<template src="./x.html"></template>`).message).toContain('src')
  })
})

describe('parseManifest', () => {
  it('normaliza tamanhos e opções na ordem do arquivo', () => {
    const m = parseManifest(JSON.stringify({
      name: ' Relógio ',
      size: { default: [9, 1], min: [2, 1], max: [4, 2] },
      options: {
        b: { type: 'choice', choices: ['x', { value: 'y', label: 'Ípsilon' }] },
        a: { type: 'number', min: 1, max: 5 },
        c: { type: 'toggle', default: true },
      },
    }))
    expect(m.name).toBe('Relógio')
    expect(m.icon).toBe('square.dashed')
    expect(m.size.default).toEqual({ w: 4, h: 1 }) // limitado ao máximo
    expect(m.options.map((o) => o.key)).toEqual(['b', 'a', 'c'])
    expect(m.options[0]).toMatchObject({ label: 'b', default: 'x', choices: [{ value: 'x', label: 'x' }, { value: 'y', label: 'Ípsilon' }] })
    expect(m.options[1]!.default).toBe(1)
    expect(m.network).toBe(false)
    expect(defaultOptions(m)).toEqual({ b: 'x', a: 1, c: true })
  })

  it.each([
    [{}, '"name"'],
    [{ name: 'x', size: { min: [3, 1], max: [2, 1] } }, 'maior'],
    [{ name: 'x', size: { default: [0, 1] } }, 'size.default'],
    [{ name: 'x', options: { a: { type: 'slider' } } }, 'type'],
    [{ name: 'x', options: { a: { type: 'choice', choices: ['p'], default: 'q' } } }, 'choices'],
    [{ name: 'x', options: { a: { type: 'color', default: 'red' } } }, '#rrggbb'],
    [{ name: 'x', options: { a: { type: 'date', default: '15/01/2027' } } }, 'AAAA-MM-DD'],
    [{ name: 'x', options: { 'meu-campo': { type: 'text' } } }, 'meu-campo'],
    [{ name: 'x', network: 'sim' }, 'network'],
    [{ name: 'x', options: { a: { type: 'text', secret: 'sim' } } }, 'a.secret'],
    [{ name: 'x', options: { a: { type: 'text', secret: true, multiline: true } } }, 'ao mesmo tempo'],
    [{ name: 'x', options: { a: { type: 'text', format: 'date' } } }, 'a.format'],
    [{ name: 'x', options: { a: { type: 'text', format: 'time', default: '9h' } } }, 'HH:MM'],
    [{ name: 'x', options: { a: { type: 'text', help: 3 } } }, 'a.help'],
    [{ name: 'x', options: { a: { type: 'text', account: 'jira' } } }, 'a.account'],
    [{ name: 'x', options: { a: { type: 'text', account: 'github', secret: true } } }, '"account"'],
  ])('rejeita %j', (raw, message) => {
    expect(() => parseManifest(JSON.stringify(raw))).toThrow(message)
  })

  it('autor e usuário do GitHub (aceita @nome e o endereço do perfil)', () => {
    const m = parseManifest(JSON.stringify({ name: 'x', author: ' Ana Souza ', github: 'https://github.com/ana-souza/' }))
    expect(m.author).toBe('Ana Souza')
    expect(m.github).toBe('ana-souza')
    expect(parseManifest(JSON.stringify({ name: 'x', github: '@ana' })).github).toBe('ana')
    const sem = parseManifest(JSON.stringify({ name: 'x', author: '', github: '' }))
    expect('author' in sem || 'github' in sem).toBe(false)
    expect(() => parseManifest(JSON.stringify({ name: 'x', github: 'não é usuário' }))).toThrow('"github"')
    expect(() => parseManifest(JSON.stringify({ name: 'x', github: 'a--b' }))).toThrow('"github"')
  })

  it('conta: "account" numa opção de texto; em outro tipo é ignorado', () => {
    const m = parseManifest(JSON.stringify({
      name: 'x',
      options: { conta: { type: 'text', label: 'Conta', account: 'kanbanize' }, n: { type: 'number', account: 'github' } },
    }))
    expect(m.options[0]).toEqual({ key: 'conta', type: 'text', label: 'Conta', default: '', account: 'kanbanize' })
    expect('account' in m.options[1]!).toBe(false)
  })

  it('aceita secret, multiline, hora, unidade, grupo, ajuda e obrigatório', () => {
    const m = parseManifest(JSON.stringify({
      name: 'x',
      options: {
        chave: { type: 'text', secret: true, required: true, group: 'Conexão', help: 'Fica só neste widget.' },
        texto: { type: 'text', multiline: true, required: false },
        hora: { type: 'text', format: 'time', default: '09:30' },
        foco: { type: 'number', unit: 'min', group: 'Ciclo' },
        cor: { type: 'color', secret: true, unit: 'x' },
      },
    }))
    expect(m.options[0]).toEqual({ key: 'chave', type: 'text', label: 'chave', default: '', secret: true, required: true, group: 'Conexão', help: 'Fica só neste widget.' })
    expect(m.options[1]).toEqual({ key: 'texto', type: 'text', label: 'texto', default: '', multiline: true })
    expect(m.options[2]).toMatchObject({ format: 'time', default: '09:30' })
    expect(m.options[3]).toMatchObject({ unit: 'min', group: 'Ciclo' })
    // Atributos de outro tipo são ignorados.
    expect(m.options[4]).toEqual({ key: 'cor', type: 'color', label: 'cor', default: '#ffffff' })
  })
})

describe('"open" do manifesto', () => {
  it('aceita link com esquema conhecido ou app:<id>', () => {
    expect(parseManifest(JSON.stringify({ name: 'x', open: 'app:com.apple.ActivityMonitor' })).open).toBe('app:com.apple.ActivityMonitor')
    expect(parseManifest(JSON.stringify({ name: 'x', open: 'x-apple.systempreferences:com.apple.Battery-Settings.extension' })).open).toBeTruthy()
    expect(parseManifest(JSON.stringify({ name: 'x', open: 'https://example.com' })).open).toBe('https://example.com')
    expect(parseManifest(JSON.stringify({ name: 'x' })).open).toBeUndefined()
  })

  it('recusa esquemas perigosos e ids inválidos', () => {
    for (const open of ['javascript:alert(1)', 'file:///etc/passwd', 'app:semponto', 'app:../../bin/sh', 'sem esquema']) {
      expect(() => parseManifest(JSON.stringify({ name: 'x', open }))).toThrow('"open"')
    }
  })
})

describe('"platform" do manifesto', () => {
  const platformOf = (value?: string) => parseManifest(JSON.stringify({ name: 'x', platform: value })).platform

  it('guarda só a restrição a um sistema', () => {
    expect(platformOf('mac')).toBe('mac')
    expect(platformOf('windows')).toBe('windows')
    expect(platformOf('all')).toBeUndefined()
    expect(platformOf()).toBeUndefined()
    expect(() => platformOf('linux')).toThrow('"platform" precisa ser')
  })
})
