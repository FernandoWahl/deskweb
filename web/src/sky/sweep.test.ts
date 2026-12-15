import { expect, it } from 'vitest'
import { computeSky } from './astro'
import { arcFor } from './geometry'
import { moonPlacement, sunPlacement } from './skypath'

it('sol e lua andam sem saltos (3 dias, de 2 em 2 min)', () => {
  const loc = { lat: -23.5505, lon: -46.6333, city: '' }
  const arc = arcFor(1440, 900)
  let sunBefore: { x: number; y: number } | null = null
  let moonBefore: { x: number; y: number } | null = null
  let jumps = 0
  for (let t = Date.UTC(2026, 11, 10, 0); t < Date.UTC(2026, 11, 13, 0); t += 2 * 60_000) {
    const sky = computeSky(new Date(t), loc)
    const sun = sunPlacement(sky, loc.lat, arc).point
    if (sun && sunBefore && Math.hypot(sun.x - sunBefore.x, sun.y - sunBefore.y) > 20) jumps++
    // O sol só aparece no horizonte, nunca do nada no meio do céu.
    if (sun && !sunBefore && sky.sunAltitude > 2) jumps++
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
