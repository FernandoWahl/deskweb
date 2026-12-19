// Datas comemorativas nos céus: enfeites que ficam a temporada inteira e o momento de cada data.
// Hora local do lugar (a mesma do relógio da cena). O Debug da Cena força uma data com `?holiday=`.

/** O que o Debug da Cena pode forçar: uma data, nenhuma (`none`) ou a data real (`auto`). */
export type HolidayOverride = 'auto' | 'none' | 'christmas' | 'christmaseve' | 'newyear' | 'halloween' | 'junina' | 'easter' | 'carnaval'

export const HOLIDAY_OVERRIDES: readonly { id: Exclude<HolidayOverride, 'auto'>; label: string }[] = [
  { id: 'christmas', label: 'Temporada de Natal' },
  { id: 'christmaseve', label: 'Véspera de Natal (Papai Noel)' },
  { id: 'newyear', label: 'Réveillon (fogos)' },
  { id: 'halloween', label: 'Halloween (abóboras e morcegos)' },
  { id: 'junina', label: 'Festa junina (bandeirinhas e fogueira)' },
  { id: 'easter', label: 'Páscoa (ovos e coelhos)' },
  { id: 'carnaval', label: 'Carnaval (serpentina e confete)' },
  { id: 'none', label: 'Sem datas' },
]

export function parseHolidayOverride(value: string | null | undefined): HolidayOverride {
  return HOLIDAY_OVERRIDES.some((h) => h.id === value) ? (value as HolidayOverride) : 'auto'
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
  /** Semana do Halloween (24 a 31/10): abóboras acesas nas portas e morcegos à noite. */
  halloween: boolean
  /** Festa junina (junho, só em lugar do Brasil): bandeirinhas e fogueira. */
  junina: boolean
  /** Semana Santa (Domingo de Ramos ao Domingo de Páscoa): ovos coloridos perto das casas e coelhos de dia. */
  easter: boolean
  /** Carnaval (sábado a terça, só em lugar do Brasil): serpentina e confete nas casas, janelas coloridas na Cidade. */
  carnaval: boolean
}

export const NO_FESTIVE: Festive = {
  christmas: false,
  christmasEve: false,
  newYear: false,
  countdown: null,
  happyNewYear: false,
  halloween: false,
  junina: false,
  easter: false,
  carnaval: false,
}

/** Semana do Halloween: 24 a 31/10. */
export function isHalloween(date: Date): boolean {
  return date.getMonth() === 9 && date.getDate() >= 24
}

/** Festa junina: o mês de junho inteiro. */
export function isJunina(date: Date): boolean {
  return date.getMonth() === 5
}

/** Domingo de Páscoa do ano (cômputo gregoriano anônimo), à meia-noite local. */
export function easterSunday(year: number): Date {
  const a = year % 19
  const b = Math.floor(year / 100)
  const c = year % 100
  const d = Math.floor(b / 4)
  const e = b % 4
  const f = Math.floor((b + 8) / 25)
  const g = Math.floor((b - f + 1) / 3)
  const h = (19 * a + b - d - g + 15) % 30
  const i = Math.floor(c / 4)
  const k = c % 4
  const l = (32 + 2 * e + 2 * i - h - k) % 7
  const m = Math.floor((a + 11 * h + 22 * l) / 451)
  const month = Math.floor((h + l - 7 * m + 114) / 31)
  const day = ((h + l - 7 * m + 114) % 31) + 1
  return new Date(year, month - 1, day)
}

/** Dias de calendário entre a data e o Domingo de Páscoa do mesmo ano (negativo = antes). */
function daysFromEaster(date: Date): number {
  const easter = easterSunday(date.getFullYear())
  const day = new Date(date.getFullYear(), date.getMonth(), date.getDate())
  return Math.round((day.getTime() - easter.getTime()) / 86_400_000)
}

/** Semana Santa: do Domingo de Ramos (Páscoa − 7) ao Domingo de Páscoa. */
export function isEasterSeason(date: Date): boolean {
  const d = daysFromEaster(date)
  return d >= -7 && d <= 0
}

/** Carnaval: do sábado (Páscoa − 50) à terça-feira gorda (Páscoa − 47). */
export function isCarnaval(date: Date): boolean {
  const d = daysFromEaster(date)
  return d >= -50 && d <= -47
}

/**
 * Contorno simplificado do Brasil (longitude, latitude), a partir do Oiapoque. O litoral fica um pouco mar
 * adentro (lá não há vizinho para confundir); nas fronteiras erra por algumas dezenas de km: basta para saber se a festa junina faz sentido no lugar da cena.
 */
const BRAZIL: readonly (readonly [number, number])[] = [
  [-51.0, 4.8], [-49.5, 2.0], [-47.5, -0.3], [-44.0, -1.8], [-39.5, -2.3], [-34.6, -4.8], [-34.2, -7.5],
  [-34.8, -9.9], [-36.8, -12.0], [-38.4, -14.0], [-38.5, -17.9], [-40.3, -22.4], [-42.0, -23.4], [-44.5, -23.8],
  [-47.8, -26.3], [-48.2, -28.8], [-50.0, -31.4], [-53.2, -34.1], [-53.6, -32.5], [-55.6, -30.9], [-57.6, -30.2], [-55.9, -28.0],
  [-54.6, -25.6], [-54.3, -24.0], [-55.4, -24.0], [-55.7, -22.3], [-57.8, -22.1], [-58.2, -20.1], [-57.6, -17.6],
  [-60.2, -16.3], [-60.0, -13.5], [-61.9, -13.4], [-65.2, -11.0], [-69.6, -11.0], [-72.4, -10.0], [-73.8, -7.4],
  [-72.9, -5.3], [-70.0, -4.2], [-69.4, -1.1], [-70.0, 0.6], [-67.0, 2.0], [-64.0, 1.0], [-62.0, 4.1],
  [-60.0, 5.2], [-57.2, 2.0], [-54.0, 2.2],
]

/** O ponto está no Brasil? (raio cruzando o contorno) */
export function inBrazil(lat: number, lon: number): boolean {
  let inside = false
  for (let i = 0, j = BRAZIL.length - 1; i < BRAZIL.length; j = i++) {
    const [xi, yi] = BRAZIL[i]!
    const [xj, yj] = BRAZIL[j]!
    if (yi > lat !== yj > lat && lon < ((xj - xi) * (lat - yi)) / (yj - yi) + xi) inside = !inside
  }
  return inside
}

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
export function festiveFor(date: Date, enabled = true, override: HolidayOverride = 'auto', brazil = false): Festive {
  if (override === 'none') return NO_FESTIVE
  if (override === 'christmas') return { ...NO_FESTIVE, christmas: true }
  if (override === 'christmaseve') return { ...NO_FESTIVE, christmas: true, christmasEve: true }
  if (override === 'halloween') return { ...NO_FESTIVE, halloween: true }
  if (override === 'junina') return { ...NO_FESTIVE, junina: true }
  if (override === 'easter') return { ...NO_FESTIVE, easter: true }
  if (override === 'carnaval') return { ...NO_FESTIVE, carnaval: true }
  if (override === 'newyear') return { ...NO_FESTIVE, christmas: true, newYear: true, countdown: newYearCountdown(date), happyNewYear: isHappyNewYear(date) }
  if (!enabled) return NO_FESTIVE
  return {
    christmas: isChristmasSeason(date),
    christmasEve: isChristmasEve(date),
    newYear: isNewYear(date),
    countdown: newYearCountdown(date),
    happyNewYear: isHappyNewYear(date),
    halloween: isHalloween(date),
    junina: brazil && isJunina(date),
    easter: isEasterSeason(date),
    carnaval: brazil && isCarnaval(date),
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

/** Cores do Carnaval: serpentina, confete e janelas da Cidade. */
export const CARNIVAL_COLORS = ['#ff3d8b', '#ffd23f', '#2ec4f1', '#7be04a', '#b46cff', '#ff7a2f'] as const
