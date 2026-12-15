// Runtime exposto aos papéis de parede da Galeria (*.wallpaper.vue).
// Cada papel compilado é instanciado como: new Function('Vue', '__deskweb__', code)(Vue, deskwebModules)
import * as Vue from 'vue'
import type { Component } from 'vue'
import { MoonPhase } from 'astronomy-engine'
import { formatBytes, formatDuration, formatPercent, formatRate } from '../deskweb/format'
import { fmt } from '../i18n/format'
import { t } from '../i18n/messages'
import { computeSky, phaseName } from '../sky/astro'
import { BOX, mountainShadePath, smoothLine, waveBand } from '../sky/landscapes'
import { agentActivity, litByCpu, momentsFor, networkTrafficLevel, seasonFor, walkFrames } from '../sky/life'
import MoonDisc from '../sky/MoonDisc.vue'
import { REDUCE_MOTION_CLASS, reduceMotion, useRecurring, useSmoothAnimation } from '../sky/recurring'
import { blendFor, mixHex, resolveColors } from '../sky/scene'
import SkyScene from '../sky/SkyScene.vue'
import SkyBackdrop from './SkyBackdrop.vue'

export const deskwebModules = {
  sky: {
    SkyScene,
    SkyBackdrop,
    MoonDisc,
    BOX,
    mixHex,
    blendFor,
    resolveColors,
    smoothLine,
    waveBand,
    mountainShadePath,
    walkFrames,
    litByCpu,
    networkTrafficLevel,
    agentActivity,
    momentsFor,
    seasonFor,
    useRecurring,
    useSmoothAnimation,
    reduceMotion,
    REDUCE_MOTION_CLASS,
  },
  astro: {
    computeSky,
    phaseName,
    MoonPhase,
  },
  format: {
    fmt,
    t,
    formatBytes,
    formatDuration,
    formatPercent,
    formatRate,
  },
} as const

export interface WallpaperDefinition {
  id: string
  title: string
  component: Component | null
  css: string
  error?: string
}

export interface WallpaperProps {
  options: Record<string, unknown>
  system: unknown
  context: unknown
  weather: unknown
  location: { lat: number; lon: number; city: string }
  format: ReturnType<typeof fmt>
  reducedMotion: boolean
  screen: { width: number; height: number }
}

/**
 * Instancia o componente Vue a partir do JS compilado por `compileWallpaper`.
 * `modules` só muda no Lab (dev), que troca o SkyScene por um com o Debug da Cena.
 */
export function instantiateWallpaper(code: string, modules: typeof deskwebModules = deskwebModules): Component {
  const factory = new Function('Vue', '__deskweb__', code) as (v: typeof Vue, d: typeof deskwebModules) => Component
  return factory(Vue, modules)
}
