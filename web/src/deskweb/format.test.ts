import { describe, expect, it } from 'vitest'
import { formatBytes, formatDuration, formatPercent, formatRate } from './format'

describe('format', () => {
  it('bytes', () => {
    expect(formatBytes(512)).toBe('512 B')
    expect(formatBytes(1536)).toBe('1,5 KB')
    expect(formatBytes(24 * 1024 ** 3)).toBe('24,0 GB')
    expect(formatBytes(undefined)).toBe('—')
    expect(formatBytes(-1)).toBe('—')
  })

  it('taxa', () => {
    expect(formatRate(1024 * 1024 * 1.5)).toBe('1,5 MB/s')
    expect(formatRate(null)).toBe('—')
  })

  it('porcentagem', () => {
    expect(formatPercent(47.6)).toBe('48%')
    expect(formatPercent(Number.NaN)).toBe('—')
  })

  it('duração', () => {
    expect(formatDuration(40)).toBe('40s')
    expect(formatDuration(12 * 60)).toBe('12min')
    expect(formatDuration(3 * 3600 + 5 * 60)).toBe('3h 05min')
    expect(formatDuration(2 * 86_400 + 3 * 3600)).toBe('2d 3h')
    expect(formatDuration(undefined)).toBe('—')
  })
})
