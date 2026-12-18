import { describe, expect, it } from 'vitest'
import { installMock } from './mock'
import { MockPlayer, localDay, mockWeather } from './mockContext'

describe('mockWeather', () => {
  it('traz 7 dias por hora a partir de hoje 0h e o "agora" da hora atual', () => {
    const now = new Date(2026, 11, 18, 15, 20)
    const w = mockWeather(now)
    expect(w.hourly).toHaveLength(7 * 24)
    expect(w.hourly?.[0]?.time).toBe('2026-12-18T00:00')
    expect(w.daily?.map((d) => d.date)).toEqual(['2026-12-18', '2026-12-19', '2026-12-20', '2026-12-21', '2026-12-22', '2026-12-23', '2026-12-24'])
    expect(w.updatedAt).toBe('2026-12-18T15:00')
    expect(w.temperature).toBe(w.hourly?.[15]?.temperature)
    expect(localDay(now)).toBe('2026-12-18')
  })
})

describe('MockPlayer', () => {
  const clockAt = () => {
    let t = 1_000_000
    return { now: () => t, advance: (s: number) => (t += s * 1000) }
  }

  it('anda com o tempo enquanto toca e para no pause', () => {
    const c = clockAt()
    const p = new MockPlayer(c.now)
    c.advance(10)
    expect(p.snapshot().elapsed).toBe(40)
    p.command('pause')
    c.advance(10)
    expect(p.snapshot()).toMatchObject({ playing: false, rate: 0, elapsed: 40 })
    p.command('toggle')
    expect(p.snapshot().playing).toBe(true)
  })

  it('pula, avança, volta e passa para a próxima ao fim da faixa', () => {
    const c = clockAt()
    const p = new MockPlayer(c.now)
    const first = p.snapshot().title
    expect(p.command('seek', 100)).toBe(true)
    expect(p.snapshot().elapsed).toBe(100)
    expect(p.command('seek')).toBe(false)
    p.command('previous') // passou de 3 s: volta ao começo
    expect(p.snapshot()).toMatchObject({ title: first, elapsed: 0 })
    p.command('next')
    const second = p.snapshot().title
    expect(second).not.toBe(first)
    p.command('previous') // no começo: volta uma faixa
    expect(p.snapshot().title).toBe(first)
    c.advance(10_000)
    expect(p.snapshot().title).toBe(second)
  })
})

describe('installMock com música', () => {
  it('responde a deskweb.media e avisa a página com deskweb:change', () => {
    const stop = installMock(window, 60_000, false, { music: true, agents: true })
    const events: boolean[] = []
    const on = (e: WindowEventMap['deskweb:change']) => events.push(e.detail.nowPlaying?.playing === true)
    window.addEventListener('deskweb:change', on)
    expect(window.deskweb?.weather?.hourly).toHaveLength(7 * 24)
    expect(window.deskweb?.agents).toHaveLength(3)
    expect(window.deskweb?.nowPlaying?.playing).toBe(true)
    expect(window.deskweb?.media?.('pause')).toBe(true)
    expect(events).toEqual([false])
    window.removeEventListener('deskweb:change', on)
    stop()
    const stopQuiet = installMock(window, 60_000)
    expect(window.deskweb?.nowPlaying).toBeNull()
    expect(window.deskweb?.media).toBeUndefined()
    stopQuiet()
  })
})
