# Desenvolvimento

> Esta página trata do app do Mac e do lançamento dos dois. O app do Windows está em [desktop/README.md](../desktop/README.md), e as decisões dele em [MULTIPLATAFORMA.md](MULTIPLATAFORMA.md).

Como o DeskWeb funciona por dentro, como gerar o app e como lançar uma versão. Visão geral no [README](../README.md).

## Como funciona
- Uma janela sem borda por tela, no nível `desktopWindow`: abaixo dos ícones do Finder e de todas as janelas.
- **Perfil por mesa** (Space): vale o da mesa, senão o da tela, senão o ativo. A janela da tela aparece em todas as mesas; só a mesa configurada ganha outra, presa a ela e um nível acima (`DeskID`, `Spaces.swift`). Trocar o conteúdo da janela da tela não serve: o aviso de troca do macOS só chega no fim da animação.
- Cada monitor é identificado pelo UUID do display (`CGDisplayCreateUUIDFromDisplayID`), estável entre reconexões.
- Tela nova usa o **site padrão**. A URL própria de cada tela fica gravada em `UserDefaults` (`me.fwahl.deskweb`) e volta quando ela é reconectada.
- **Modo interação** (`⌃⌥⌘I` ou menu): sobe as janelas para acima dos ícones e libera mouse e teclado. Repita o atalho para voltar. Com **Manter o modo interação sempre ligado** (Ajustes › Geral e Sobre, `interactionPinned`), fica assim sempre, os ícones do Finder saem da mesa e as pausas de Energia continuam valendo (um clique na tela pausada retoma). O botão direito troca o menu do WebKit pelo menu da mesa (`DesktopMenu.swift`, via `willOpenMenu`); se a página tratar o `contextmenu` com `preventDefault`, nenhum menu aparece.

## Menu, atalhos e ajustes
- Barra de menu: **Desativar/Ativar**, **Ajustes…**, **Modo interação**, **Recarregar todas** (`⌘R` com o menu aberto) e **Sair**.
- Atalhos globais (`⌃⌥⌘` + letra não é usado pelo macOS): **`⌃⌥⌘I`** modo interação, **`⌃⌥⌘A`** ajustes.
- **Desativar** fecha as janelas e as páginas (sem consumo); o app fica na barra com o ícone apagado. O estado é gravado.
- Janela de ajustes (SwiftUI, barra lateral): **Página padrão** (template, opções e opacidade, com prévia), **Widgets**, **Guia de widgets**, **Monitoramento**, **Parâmetros** (documentação da API), **Telas** e **Perfis** (por monitor e por mesa), **Idioma e formatos** e **Sobre** (abrir ao iniciar sessão, atualizações). Nada é gravado até **Salvar**.

## Página padrão (templates)
Usada pelas telas sem URL própria. Escolhida em Ajustes › Página padrão:

| Template | O que mostra | Ajustes |
|---|---|---|
| **Céu ao vivo** (padrão) | Céu do lugar e da hora: degradê pela altura do sol, sol e lua no caminho real do céu, fase da lua, nascer e pôr | Cidade (busca pelo nome, MapKit, sem permissão de localização; ou "Usar a localização do Mac", que pede a permissão e segue o Mac), faixa de informações e distância da borda, tela e mesa |
| **Relógio clássico** | Relógio, segundos, data, tela e mesa | Os mesmos de antes |
| **Painel do Mac** | Cartões com CPU, memória, rede, disco, energia, sistema e Docker | Grupos, ordem e layout (coleta em Monitoramento) |

A opacidade vale para os dois. O Céu é um app Vue em `web/`; o `build-app.sh` gera um único `index.html` e o coloca em `DeskWeb.app/Contents/Resources/templates/sky/`. Os cálculos de sol e lua são locais (astronomy-engine), sem rede. Para desenvolver: `npm --prefix web run dev` e abrir `http://localhost:5173/?at=2026-12-17T20:30&speed=600` (veja `web/README.md`).
- **Lab** (só em dev): `npm --prefix web run dev` e abrir `http://localhost:5173/lab.html`. Abre qualquer `.wallpaper.vue` (de `wallpapers/`) ou `.widget.vue` (de `gallery/`), compilado na hora com o compilador do app, com as opções do manifesto num painel, tamanho do widget em quadros e dados falsos do Mac (com modo "sob carga"). Nos papéis de parede de céu, o próprio painel ganha a seção "Debug da Cena" (hora, velocidade, clima, estação, lua, eventos raros, CPU e agentes). Salvar o arquivo recarrega no mesmo item. Atalhos: `H` esconde o painel, `[` e `]` trocam de item.
- `open build/DeskWeb.app --args --settings[=screens|page|widgets|metrics|params|language|about]` abre já nos ajustes.

## Build
```zsh
swift test                 # testes do núcleo (DeskWebCore)
npm --prefix web test      # testes dos templates e do compilador de widgets (Vitest)
npm --prefix web run build:compiler  # widget-compiler.js (os testes Swift da biblioteca usam)
./scripts/build-app.sh     # gera os templates (precisa do Node/npm) e build/DeskWeb.app
./scripts/check-strings.sh # traduções que faltam ou sobram em locales/*.json
open build/DeskWeb.app
```
Sair: menu do ícone → "Sair do DeskWeb" (ou `pkill -x DeskWeb`).

### Qualidade (SonarQube Cloud)
A cada push na `main` e em pull request, o CI (`.github/workflows/ci.yml`) chama primeiro o `.github/workflows/sonar.yml`. Se ele falhar ou o quality gate reprovar, os outros testes não começam. Ele roda os testes com cobertura e manda a análise para o [SonarQube Cloud](https://sonarcloud.io) (organização e projeto em `sonar-project.properties`). Para ver a cobertura localmente:
```zsh
./scripts/coverage-sonar.sh   # coverage/swift.xml (núcleo Swift) e coverage/web.info (páginas)
open web/coverage/lcov-report/index.html
```
A cobertura conta o núcleo (`DeskWebCore`) e as páginas; as telas do app (`Sources/DeskWeb`), o Lab e os scripts ficam de fora. O token fica só no segredo `SONAR_TOKEN` do repositório.

### Lançar uma versão
1. Suba a versão do Mac e do Windows para o mesmo número: `CFBundleShortVersionString` em `Resources/Info.plist` (o número do build sai da data) e `version` em `Cargo.toml`; depois, `cargo check` para atualizar o `Cargo.lock`.
2. `./scripts/release.sh`: testes, traduções, build universal (`--universal`, arm64 + x86_64), `dist/DeskWeb-<versão>.dmg` e `dist/DeskWeb-<versão>-setup.exe` (Windows), cada um com o `.sha256` e a assinatura `.sig`.
3. `./scripts/release.sh --publish`: cria o release `v<versão>` no GitHub (`gh`) com o DMG e o instalador do Windows anexados. O repositório vem de `DeskWebRepository` no `Info.plist`.

WinGet: `./scripts/winget.sh` grava em `dist/winget` a ficha da versão publicada, e `--submit` abre o pull request em [microsoft/winget-pkgs](https://github.com/microsoft/winget-pkgs) pela sua conta. O primeiro envio é à mão, e a Microsoft pede o aceite do CLA dela no próprio pull request. Depois que o DeskWeb estiver lá, o `release.sh --publish` envia cada versão nova.

Assinatura das atualizações: o app só instala com um clique o que foi assinado com a chave Ed25519 do Keychain (serviço `deskweb-updates`, conta `ed25519`). `./scripts/sign-update.swift` assina, e o `release.sh` já o chama. A chave pública fica em `DeskWebUpdateKey` (`Resources/Info.plist`) e em `UPDATE_KEY` (`core/src/updates.rs`); um teste confere que são iguais. **Guarde uma cópia da chave privada**: sem ela, quem já tem o app precisa baixar à mão uma versão com a chave nova. Num Mac novo, traga a cópia para o Keychain em vez de rodar `sign-update.swift key`, que criaria outra.

Assinatura: o build assina com o certificado autoassinado "DeskWeb Self-Signed" do Keychain (outro nome em `DESKWEB_SIGN_IDENTITY`; `-` força ad-hoc). Com o mesmo certificado, o macOS mantém as permissões (Localização, Calendários, Lembretes) entre versões; sem ele, o build sai ad-hoc e cada versão pede tudo de novo. O certificado vale até 2036. Guarde o backup (`.p12`): perder ou trocar o certificado faz todo mundo conceder as permissões mais uma vez.

Ícone: `./scripts/make-icon.sh icone-1024.png` gera `Resources/AppIcon.icns`; o build o inclui sozinho.

## Estrutura
| Caminho | Papel |
|---|---|
| `Sources/DeskWebCore` | Lógica pura e testada: URLs, telas, ajustes, formatos e idiomas, widgets, métricas, atualizações |
| `Sources/DeskWeb` | AppKit: janelas, WebKit, menu de status, atalho global; `Settings*.swift`: janela de ajustes (SwiftUI) |
| `web/` | Páginas padrão em Vue + TypeScript (Céu ao vivo, Painel do Mac, widgets embutidos) e o compilador de widgets |
| `locales/` | Traduções, um arquivo por idioma ([guia](../locales/README.md)) |
| `scripts/` | Build do app, DMG, ícone, verificação das traduções e lançamento |
| `Resources/` | `Info.plist` (`LSUIElement`: sem Dock; ATS liberado para qualquer site) e o ícone (`AppIcon.svg` é a fonte) |

Depuração da página: com o modo interação ativo, clique direito → Inspecionar Elemento.

## Backup (`.deskwebbackup`)

- `ZipArchive` (ZIP sem compressão, em memória), `Backup` (conteúdo) e `BackupFile` (formato e criptografia) ficam no `DeskWebCore`; `BackupController` cuida do andamento e `WallpaperManager.apply` troca os ajustes na hora.
- Sem senha, o arquivo é um ZIP comum com outra extensão. Com senha, o ZIP vai em um envelope AES-256-GCM, com a chave derivada por PBKDF2-SHA256 (600 mil iterações): `DWBK`, versão, iterações, sal e conteúdo.
- O que os widgets registram (`deskweb.registros.*` no `localStorage`) vai em `registros.json`. No Mac, uma página invisível lê e grava (`WidgetRecordsPage`); no Windows, a própria página dos Ajustes (`records.ts`). Com registros o formato é 2, que a 0.35.0 não abre; sem eles continua 1.
- O automático (`AutoBackup`, `core/src/auto_backup.rs`) faz um por dia sem senha e sem as contas. O app confere a cada minuto se já passou do horário, então quem estava desligado faz ao voltar; depois de uma falha, tenta em 15 minutos. Só apaga os arquivos que ele mesmo anotou naquela pasta. No Windows, uma janela invisível lê os registros, porque os Ajustes podem estar fechados. A pasta e o horário são de cada computador e não vão no backup.
- As contas só saem com senha. O token dos agentes, as permissões do macOS e o modo interação sempre ligado (que mexe no Finder) não vão no backup.
- Antes de restaurar, o estado atual vai para `~/Library/Application Support/DeskWeb/antes-da-restauracao.deskwebbackup` (permissão 600, sem senha, como os próprios ajustes; apagado depois de 7 dias), usado pelo Desfazer.
- Widgets e URLs são gravados pelo id do monitor: em outro Mac, cada tela nova recebe uma cópia do que estava em uma tela do backup, na mesma ordem.
- Mudou o formato de um jeito que versões antigas não leem? Aumente `BackupFile.formatVersion`.

## Repositório no GitHub

O aceite do [CLA](../CLA.md) é obrigatório em todo pull request de outra pessoa. Quem cobra é o workflow
[`.github/workflows/cla.yml`](../.github/workflows/cla.yml): ele comenta no pull request, espera o comentário
"Li o CLA e concordo com os termos" e grava a assinatura em `signatures/cla.json`, no branch `cla-signatures`.
Para ele bloquear de fato, configure uma vez, depois de criar o repositório:

1. **Branch das assinaturas** (o robô grava ali, fora da main):
   ```zsh
   git switch --orphan cla-signatures
   git commit --allow-empty -m "chore(cla): branch das assinaturas do CLA"
   git push -u origin cla-signatures
   git switch main
   ```
2. **Regra na main**: merge só por pull request e com a verificação `cla` verde. O dono do repositório (papel
   admin) pode pular a regra para enviar direto.
   ```zsh
   gh api -X POST repos/FernandoWahl/deskweb/rulesets --input - <<'JSON'
   {
     "name": "main protegida (CLA obrigatório)",
     "target": "branch",
     "enforcement": "active",
     "conditions": { "ref_name": { "include": ["~DEFAULT_BRANCH"], "exclude": [] } },
     "bypass_actors": [ { "actor_id": 5, "actor_type": "RepositoryRole", "bypass_mode": "always" } ],
     "rules": [
       { "type": "pull_request", "parameters": { "required_approving_review_count": 0, "dismiss_stale_reviews_on_push": false,
         "require_code_owner_review": false, "require_last_push_approval": false, "required_review_thread_resolution": false } },
       { "type": "required_status_checks", "parameters": { "strict_required_status_checks_policy": false,
         "required_status_checks": [ { "context": "cla" } ] } }
     ]
   }
   JSON
   ```
3. Em **Settings › Actions › General › Workflow permissions**, deixe **Read and write permissions** (o robô
   comenta e grava a assinatura).

O pull request de quem já aceitou passa direto. Para refazer a verificação, comente `recheck` no pull request.
