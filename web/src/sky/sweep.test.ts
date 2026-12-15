import { expect, it } from 'vitest'
import { computeSky } from './astro'
import { arcFor } from './geometry'
import { moonPlacement } from './skypath'

it('sol e lua andam sem saltos (3 dias, de 2 em 2 min)', () => {
  const loc = { lat: -23.5505, lon: -46.6333, city: '' }
  const arc = arcFor(1440, 900)
  let sunBefore: number | null = null
  let moonBefore: { x: number; y: number } | null = null
  let jumps = 0
  for (let t = Date.UTC(2026, 11, 10, 0); t < Date.UTC(2026, 11, 13, 0); t += 2 * 60_000) {
    const sky = computeSky(new Date(t), loc)
    const sun = sky.sunArc
    if (sun !== null && sunBefore !== null && Math.abs(sun - sunBefore) > 0.02) jumps++
    if (sun !== null && sunBefore === null && sun > 0.02 && sun < 0.98) jumps++
    sunBefore = sun

    const moon = moonPlacement(sky, loc.lat, arc)
    const p = moon.point
    if (p && moonBefore && Math.hypot(p.x - moonBefore.x, p.y - moonBefore.y) > 20) jumps++
    // Ela só aparece no horizonte (ou esmaecendo na borda), nunca do nada no meio do céu.
    if (p && !moonBefore && sky.moon.altitude > 2 && moon.visible > 0.5) jumps++
    moonBefore = p
  }
  expect(jumps).toBe(0)
}, 60_000)
