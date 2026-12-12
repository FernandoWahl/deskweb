import * as Vue from 'vue'
import type { Component } from 'vue'
import type { DeskContext, SystemSnapshot, WidgetOptionValue, WidgetPageDefinition } from '../deskweb/types'
import baseCss from './widget.css?inline'
import type { Size } from './layout'
import type { Formatter } from '../i18n/format'
import { t } from '../i18n/messages'

/** O que todo widget recebe. */
export interface WidgetProps {
  /** Tamanho em quadros e em px */
  size: { cols: number; rows: number; width: number; height: number }
  /** Opções escolhidas nos Ajustes (com os padrões do arquivo) */
  options: Record<string, WidgetOptionValue>
  /** Métricas do Monitoramento (grupos desligados não vêm) */
  system: SystemSnapshot
  /** Tela, mesa, ajustes e clima */
  context: DeskContext | null
  /** Idioma e formatos do app: format.time(d), format.date(d), format.temperature(°C), format.locale... */
  format: Formatter
}

export interface WidgetDefinition {
  title: string
  /** Ausente quando o widget de arquivo não compilou (aí vem `error`). */
  component?: Component
  /** CSS do widget; vai para dentro do Shadow DOM dele, junto com a base comum. */
  css: string
  min: Size
  max: Size
  defaults: Record<string, WidgetOptionValue>
  error?: string
}

// O app manda o mesmo código a cada `deskweb:change`: avalia uma vez por código.
const evaluated = new Map<string, { component?: Component; error?: string }>()

/** Roda o código compilado pelo app: o corpo de uma função que recebe o Vue e devolve o componente. */
export function evaluateWidget(code: string): { component?: Component; error?: string } {
  const cached = evaluated.get(code)
  if (cached) return cached
  let result: { component?: Component; error?: string }
  try {
    const component = new Function('Vue', code)(Vue) as Component
    result = component ? { component } : { error: t('o arquivo não gerou um componente') }
  } catch (error) {
    result = { error: error instanceof Error ? error.message : String(error) }
  }
  evaluated.set(code, result)
  return result
}

/** Widget de arquivo, pelas definições que o app mandou para esta tela. */
export function widgetFor(id: string, definitions?: Record<string, WidgetPageDefinition>): WidgetDefinition | undefined {
  const def = definitions?.[id]
  if (!def) return undefined
  const base = { title: def.name, css: baseCss + (def.css ?? ''), min: def.min, max: def.max, defaults: def.defaults ?? {} }
  if (!def.code) return { ...base, error: def.error ?? t('não compilou') }
  const { component, error } = evaluateWidget(def.code)
  return { ...base, component, error }
}

/** Opções da instância por cima dos padrões do arquivo. */
export function optionsFor(definition: WidgetDefinition, chosen?: Record<string, WidgetOptionValue>) {
  return { ...definition.defaults, ...(chosen ?? {}) }
}
