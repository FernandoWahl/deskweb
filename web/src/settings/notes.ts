// Notas de um release: o Markdown simples de scripts/release-notes.sh, como em ReleaseNotes.swift.
export interface Block {
  kind: 'heading' | 'bullet' | 'text'
  /** Trechos da linha; `bold` nos que estavam entre **. */
  parts: { text: string; bold: boolean }[]
}

/** Negrito vira destaque; de um link fica só o texto. */
function inline(text: string): Block['parts'] {
  const plain = text.replace(/\[([^[\]]+)\]\([^)[]*\)/g, '$1').replace(/`([^`]+)`/g, '$1')
  return plain
    .split('**')
    .map((part, i) => ({ text: part, bold: i % 2 === 1 }))
    .filter((p) => p.text)
}

export function parseNotes(markdown: string): Block[] {
  return markdown
    .split(/\r?\n/)
    .map((line) => line.trim())
    .map((line): Block => {
      if (line.startsWith('#')) return { kind: 'heading', parts: inline(line.replace(/^#+\s*/, '')) }
      if (/^[-*] /.test(line)) return { kind: 'bullet', parts: inline(line.slice(2).trim()) }
      return { kind: 'text', parts: inline(line) }
    })
    .filter((b) => b.parts.length)
}
