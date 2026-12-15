import { describe, expect, it } from 'vitest'
import { createWallpaperResolver } from './definition'

const CODE = `return { name: 'Teste', render() { return null } }`

describe('createWallpaperResolver', () => {
  it('devolve o mesmo componente enquanto o papel de parede não muda (o contexto chega de novo a cada deskweb:change)', () => {
    const resolve = createWallpaperResolver(() => ({ name: 'Teste' }))
    const first = resolve({ id: 'ceu', name: 'Céu', code: CODE, css: '.a{}', options: { clock: true } })
    // Mesmo papel de parede, outro objeto (e outras opções): nada de remontar a cena.
    const again = resolve({ id: 'ceu', name: 'Céu', code: CODE, css: '.a{}', options: { clock: false } })
    expect(first).not.toBeNull()
    expect(again).toBe(first)
  })

  it('cria de novo quando o código, o CSS ou o papel de parede mudam', () => {
    let built = 0
    const resolve = createWallpaperResolver(() => ({ name: `C${++built}` }))
    const a = resolve({ id: 'ceu', name: 'Céu', code: CODE, css: '', options: {} })
    const b = resolve({ id: 'ceu', name: 'Céu', code: `${CODE} // novo`, css: '', options: {} })
    const c = resolve({ id: 'mar', name: 'Mar', code: `${CODE} // novo`, css: '', options: {} })
    expect(b).not.toBe(a)
    expect(c).not.toBe(b)
    expect(built).toBe(3)
    expect(resolve(null)).toBeNull()
  })

  it('erro de compilação ou de instância vira definição com erro', () => {
    const resolve = createWallpaperResolver(() => {
      throw new Error('quebrou')
    })
    expect(resolve({ id: 'x', name: 'X', code: CODE, options: {} })?.error).toBe('quebrou')
    expect(resolve({ id: 'y', name: 'Y', error: 'linha 3', options: {} })).toMatchObject({ component: null, error: 'linha 3' })
  })
})
