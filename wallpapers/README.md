# Galeria de papéis de parede

Papéis de parede animados que o DeskWeb exibe em **Ajustes › Galeria de papéis de parede**. O app lê o `index.json` desta pasta via `raw.githubusercontent.com` (branch `main`): publicar ou atualizar um papel de parede é só um commit, sem precisar lançar nova versão do app.

## Como publicar um papel de parede

1. Crie um arquivo `<id>.wallpaper.vue` nesta pasta seguindo o [Guia de papéis de parede](../docs/WALLPAPERS.md) e os modelos em [`web/wallpaper-templates/`](../web/wallpaper-templates/).
2. Adicione uma entrada em [`index.json`](index.json):

| Campo | O que é |
| --- | --- |
| `id` | Minúsculas, números e `-`; vira o nome do arquivo instalado (`<id>.wallpaper.vue`). |
| `name`, `description`, `category`, `version`, `icon`, `interactive`, `capabilities`, `network` | Os mesmos valores do bloco `<wallpaper>` (validados pelos testes). |
| `file` | Nome do arquivo `.wallpaper.vue` nesta pasta. |
| `changes` | Resumo do que mudou nesta versão (opcional). |
| `author` | Quem criou (opcional). |
| `github` | Usuário do GitHub (opcional, vira link para o perfil). |
| `preview` | `previews/<id>.png` (preenchido sozinho ao gerar a prévia). |
| `lockScreen` | `true` quando o bloco `<wallpaper>` tem `lockScreen` (serve para a tela de bloqueio; os testes conferem). |
| `localized` | `name`, `description` e `changes` por idioma do app: `{"en": {...}, "es": {...}}`. O que faltar aparece em português; os testes exigem todos os idiomas de `locales/`. |

   A prévia (captura em 960×600) sai no `git commit` quando o hook está ativo (`git config core.hooksPath .githooks`; precisa do Google Chrome). Para gerar na mão: `npm --prefix web run build && node scripts/make-wallpaper-previews.mjs [id ...]`.

3. Rode os testes para validar compilação, manifesto e montagem no host:

```bash
npm --prefix web test
swift test
```

Tanto `web/src/compiler/wallpaper-gallery.test.ts` quanto `Tests/DeskWebCoreTests/WallpaperCoreTests.swift` decodificam `wallpapers/index.json`, compilam cada `.wallpaper.vue` (no Vitest e no `JavaScriptCore`) e montam o componente no `WallpaperHost`.

## Testando localmente no app

Para apontar o DeskWeb para a sua pasta local de `wallpapers/` sem publicar no GitHub:

```bash
defaults write me.fwahl.deskweb wallpaperGalleryURL "file:///caminho/para/deskweb/wallpapers/"
```

Para voltar para a Galeria oficial:

```bash
defaults delete me.fwahl.deskweb wallpaperGalleryURL
```

## Instalação, atualização e edição local

- Ao instalar, o app baixa o arquivo, confirma que compila sem erros e grava em `~/Library/Application Support/DeskWeb/wallpapers/`, registrando a versão e o SHA-256.
- Quando uma versão mais nova aparece no `index.json`, a Galeria exibe o selo de atualização.
- Se você editou localmente o `.wallpaper.vue`, o app detecta a diferença pelo SHA-256 e pergunta se deseja manter uma cópia de segurança antes de atualizar, substituir ou manter a sua versão.
