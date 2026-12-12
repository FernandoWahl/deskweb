import { describe, expect, it } from 'vitest'
import { createApp, h, nextTick } from 'vue'
import { compileWidget } from '../compiler/compile'
import type { WidgetPageDefinition } from '../deskweb/types'
import { evaluateWidget, optionsFor, widgetFor } from './registry'

function definition(source: string): WidgetPageDefinition {
  const result = compileWidget(source, 'x.widget.vue')
  if (!result.ok) throw new Error(result.message)
  return { name: result.manifest.name, code: result.code, css: result.css, min: result.manifest.size.min, max: result.manifest.size.max, defaults: { cor: 'azul' } }
}

const SOURCE = '<widget>{"name":"Teste"}</widget>\n<script setup>\nimport { computed } from "vue"\nconst p = defineProps(["options"])\nconst t = computed(() => p.options.cor.toUpperCase())\n</script>\n<template><b>{{ t }}</b></template>\n<style>b { color: red }</style>'

describe('widgetFor', () => {
  it('sem definição do app não há widget (nem os antigos embutidos)', () => {
    expect(widgetFor('clock')).toBeUndefined()
    expect(widgetFor('user:x')).toBeUndefined()
  })

  it('monta o widget de arquivo com o código do app', async () => {
    const def = widgetFor('user:x', { 'user:x': definition(SOURCE) })!
    expect(def.error).toBeUndefined()
    expect(def.css).toContain('color: red')
    const el = document.createElement('div')
    createApp({ render: () => h(def.component!, { options: optionsFor(def, { cor: 'verde' }) }) }).mount(el)
    await nextTick()
    expect(el.innerHTML).toBe('<b>VERDE</b>')
  })

  it('arquivo com erro vira aviso', () => {
    const def = widgetFor('user:x', { 'user:x': { name: 'X', min: { w: 1, h: 1 }, max: { w: 2, h: 2 }, defaults: {}, error: 'Linha 3: falhou' } })!
    expect(def.component).toBeUndefined()
    expect(def.error).toBe('Linha 3: falhou')
  })

  it('código inválido não derruba a página e é avaliado uma vez', () => {
    expect(evaluateWidget('return (').error).toBeTruthy()
    const code = 'return { render: () => null }'
    expect(evaluateWidget(code)).toBe(evaluateWidget(code))
  })

  it('opções escolhidas por cima dos padrões', () => {
    expect(optionsFor({ title: '', css: '', min: { w: 1, h: 1 }, max: { w: 1, h: 1 }, defaults: { a: 1, b: true } }, { a: 2 })).toEqual({ a: 2, b: true })
  })
})
