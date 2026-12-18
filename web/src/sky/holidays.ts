// Datas comemorativas nos céus: enfeites que ficam a temporada inteira e o momento de cada data.
// Hora local do lugar (a mesma do relógio da cena). O Debug da Cena força uma data com `?holiday=`.

/** O que o Debug da Cena pode forçar: uma data, nenhuma (`none`) ou a data real (`auto`). */
export type HolidayOverride = 'auto' | 'none' | 'christmas' | 'christmaseve' | 'newyear'

export const HOLIDAY_OVERRIDES: readonly { id: Exclude<HolidayOverride, 'auto'>; label: string }[] = [
  { id: 'christmas', label: 'Temporada de Natal' },
  { id: 'christmaseve', label: 'Véspera de Natal (Papai Noel)' },
  { id: 'newyear', label: 'Réveillon (fogos)' },
  { id: 'none', label: 'Sem datas' },
]

export function parseHolidayOverride(value: string | null | undefined): HolidayOverride {
  return value === 'none' || value === 'christmas' || value === 'christmaseve' || value === 'newyear' ? value : 'auto'
}

export interface Festive {
  /** Temporada de Natal (15/12 a 6/1, Dia de Reis): luzinhas, guirlandas e árvore na janela. */
  christmas: boolean
  /** Noite de Natal (24/12 às 18h até 25/12 às 6h): o Papai Noel passa com certeza uma vez. */
  christmasEve: boolean
  /** Réveillon (31/12 às 23h50 até 1/1 às 0h40): fogos em todos os céus. */
  newYear: boolean
  /** Segundos que faltam para a meia-noite no último minuto do ano; fora dele, null. */
  countdown: number | null
  /** "Feliz Ano Novo!" nos primeiros 10 minutos do ano. */
  happyNewYear: boolean
}

export const NO_FESTIVE: Festive = { christmas: false, christmasEve: false, newYear: false, countdown: null, happyNewYear: false }

/** Temporada de Natal: 15/12 até 6/1. */
export function isChristmasSeason(date: Date): boolean {
  const [m, d] = [date.getMonth(), date.getDate()]
  return (m === 11 && d >= 15) || (m === 0 && d <= 6)
}

/** Noite de Natal: 24/12 das 18h até 25/12 às 6h. */
export function isChristmasEve(date: Date): boolean {
  const [m, d, h] = [date.getMonth(), date.getDate(), date.getHours()]
  return m === 11 && ((d === 24 && h >= 18) || (d === 25 && h < 6))
}

/** Fogos: de 31/12 às 23h50 até 1/1 às 0h40. */
export function isNewYear(date: Date): boolean {
  const [m, d, h, min] = [date.getMonth(), date.getDate(), date.getHours(), date.getMinutes()]
  return (m === 11 && d === 31 && h === 23 && min >= 50) || (m === 0 && d === 1 && h === 0 && min < 40)
}

/** No último minuto do ano, quantos segundos faltam (60 a 1); fora dele, null. */
export function newYearCountdown(date: Date): number | null {
  const [m, d, h, min] = [date.getMonth(), date.getDate(), date.getHours(), date.getMinutes()]
  if (m !== 11 || d !== 31 || h !== 23 || min !== 59) return null
  return 60 - date.getSeconds()
}

function isHappyNewYear(date: Date): boolean {
  return date.getMonth() === 0 && date.getDate() === 1 && date.getHours() === 0 && date.getMinutes() < 10
}

/** As datas valendo agora. `enabled` é a opção "Datas comemorativas" do papel de parede. */
export function festiveFor(date: Date, enabled = true, override: HolidayOverride = 'auto'): Festive {
  if (override === 'none') return NO_FESTIVE
  if (override === 'christmas') return { ...NO_FESTIVE, christmas: true }
  if (override === 'christmaseve') return { ...NO_FESTIVE, christmas: true, christmasEve: true }
  if (override === 'newyear') return { ...NO_FESTIVE, christmas: true, newYear: true, countdown: newYearCountdown(date), happyNewYear: isHappyNewYear(date) }
  if (!enabled) return NO_FESTIVE
  return {
    christmas: isChristmasSeason(date),
    christmasEve: isChristmasEve(date),
    newYear: isNewYear(date),
    countdown: newYearCountdown(date),
    happyNewYear: isHappyNewYear(date),
  }
}

/** Papai Noel fora da noite de Natal: raro, nas noites da temporada (≈ 1 a cada 8 h de noite fechada). */
export const SANTA_CHECK_SECONDS = 600
export const SANTA_CHANCE = 0.02

/** Na noite de Natal, perto da meia-noite (23h30 a 0h30), o Papai Noel passa com certeza (uma vez). */
export function isSantaHour(date: Date): boolean {
  const [m, d, h, min] = [date.getMonth(), date.getDate(), date.getHours(), date.getMinutes()]
  return m === 11 && ((d === 24 && h === 23 && min >= 30) || (d === 25 && h === 0 && min < 30))
}

export function shouldSpawnSanta(festive: Festive, date: Date, flewAtMidnight: boolean, rand: () => number = Math.random): boolean {
  if (festive.christmasEve && isSantaHour(date) && !flewAtMidnight) return true
  return festive.christmas && rand() < SANTA_CHANCE
}

/** Cores das luzinhas de Natal, na ordem do fio. */
export const XMAS_BULBS = ['#ff4d4d', '#ffd84d', '#4dd2ff', '#7dff6b', '#ff8bd8'] as const
