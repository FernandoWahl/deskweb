// @vitest-environment happy-dom
import { afterEach, describe, expect, it } from 'vitest'
import { REDUCE_MOTION_CLASS, reduceMotion } from './recurring'

describe('reduceMotion', () => {
  afterEach(() => document.documentElement.classList.remove(REDUCE_MOTION_CLASS))

  it('segue o pedido do app (Ajustes › Energia)', () => {
    expect(reduceMotion()).toBe(false)
    document.documentElement.classList.add(REDUCE_MOTION_CLASS)
    expect(reduceMotion()).toBe(true)
  })
})
