# Galeria de widgets

Widgets prontos que o DeskWeb mostra em **Ajustes › Galeria de widgets**. O app lê o `index.json` desta pasta pelo `raw.githubusercontent.com` (branch `main`): publicar ou corrigir um widget é só um commit, sem lançar versão do app.

## Como publicar um widget

1. Escreva o `.widget.vue` (formato no [Guia de widgets](../docs/WIDGETS.md) e nos modelos em `web/widget-templates`).
2. Adicione uma entrada em `index.json`:

| Campo | O que é |
|---|---|
| `id` | Minúsculas, números e `-`; vira o nome do arquivo instalado |
| `name`, `description`, `icon`, `size`, `network`, `platform` | Os mesmos do bloco `<widget>` (o teste confere) |
| `category` | `mac`, `sky`, `time` ou `productivity`: só para as versões até a 0.34.0, que não conhecem `group` e pulam categoria desconhecida |
| `group` | Lugar no menu: `computer` (`.performance`, `.network`, `.system`), `development` (`.github`, `.gitlab`, `.kanban`, `.agents`), `time` (`.clocks`, `.calendar`), `weather` (`.forecast`, `.sky`), `productivity`, `music` ou `information`. Com subcategoria, use sempre ela: `computer.network` |
| `version` | `1.0`, `1.1`... Subir a versão avisa quem instalou |
| `file` | O arquivo nesta pasta |
| `changes` | O que mudou nesta versão (opcional, aparece no detalhe) |
| `author` | Quem fez (opcional). Ponha também no bloco `<widget>`, para aparecer na Biblioteca depois de instalado |
| `github` | Usuário do GitHub de quem fez, como `FernandoWahl` (opcional): a galeria mostra o link do perfil |
| `preview` | `previews/<id>.png` (preenchido sozinho ao gerar a prévia) |
| `localized` | `name`, `description` e `changes` por idioma do app: `{"en": {...}, "es": {...}}`. O que faltar aparece em português; os testes exigem todos os idiomas de `locales/`. |

   A prévia (só o widget, no tamanho de `size`, com fundo transparente e dados de exemplo de `scripts/widget-preview-fixtures.js`) sai no `git commit` quando o hook está ativo (`git config core.hooksPath .githooks`; precisa do Google Chrome). Para gerar na mão: `npm --prefix web run build && node scripts/make-widget-previews.mjs [id ... | --missing]`. Widget de conta novo: ponha as respostas de exemplo no `widget-preview-fixtures.js`, só com dados inventados.

3. Rode `npm --prefix web test`: `web/src/compiler/gallery.test.ts` compila e renderiza cada widget e confere o índice.

## Instalar e atualizar

- Instalar baixa o arquivo, confere que compila e grava na pasta de widgets do usuário. O app guarda a versão e o SHA-256 do arquivo.
- Versão nova no índice: selo na galeria e na Biblioteca. Atualizar sobrescreve o mesmo arquivo, então o widget fica nas telas, no lugar e com as opções.
- Se o usuário editou o arquivo, o app pergunta: guardar a dele como cópia e atualizar, descartar as mudanças, ou manter a dele e não avisar desta versão.
- `network: true` aparece como "Usa a internet". Para testar outra fonte: `defaults write me.fwahl.deskweb galleryURL file:///caminho/gallery/`.
