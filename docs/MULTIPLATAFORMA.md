# DeskWeb no Windows e no Linux: plano de migração

> Estado: proposta. Nada daqui foi implementado ainda. Revisado em 23/12/2026, com o app na 0.32.2.

O objetivo é levar o DeskWeb para Windows e Linux sem manter três apps inteiros. Tudo o que não depende do sistema operacional vai para um código comum aos três; o que depende (janela atrás dos ícones, tocando agora, tela de bloqueio…) fica numa camada fina por sistema, atrás de uma interface única.

A primeira versão para Windows e Linux não precisa ter tudo: ver [Escopo da primeira versão](#escopo-da-primeira-versão-windows-e-linux).

## Onde estamos

| Parte | Linhas | Linguagem | Roda fora do Mac? |
|---|---|---|---|
| `web/` (céus, widgets, Lab, compilador dos `.vue`) | ~24,9 mil | TypeScript + Vue | Sim |
| `gallery/` e `wallpapers/` (widgets e papéis de parede da galeria) | ~9,9 mil | Vue | Sim |
| `Sources/DeskWebCore` (ajustes, galeria, tempo, backup, API local, MCP, ntfy…) | ~8,3 mil | Swift + Foundation | Em parte: não usa AppKit (o backup usa CryptoKit e CommonCrypto, da Apple), mas não há onde rodá-lo no Windows/Linux sem reescrever |
| `Sources/DeskWeb` (janelas, ajustes e apresentação em SwiftUI, menu, WebKit) | ~16,3 mil | Swift + AppKit/SwiftUI | Não |
| `locales/*.json` | — | JSON | Sim (já é comum ao app e à web) |

Linhas sem contar os testes.

Já há dois precedentes de código comum: as traduções em JSON e o compilador dos `.widget.vue`/`.wallpaper.vue`, escrito em TypeScript e rodado pelo app no JavaScriptCore (`WidgetLibrary.swift` e `WallpaperLibrary.swift`).

## Decisão de linguagens

Três camadas, cada uma com uma linguagem:

| Camada | Linguagem | O que fica nela | Onde roda |
|---|---|---|---|
| **Regras e páginas** | TypeScript | Tudo o que é lógica pura: contrato do `window.deskweb`, conversão do tempo, regras da galeria, migrações, formulário de opções, formatos, traduções, compilador | Na página (WebView) nos três sistemas; no Mac também no JavaScriptCore, como o compilador já faz |
| **Núcleo (serviços)** | Rust | O que faz entrada e saída sem depender do sistema: ajustes e perfis em disco, agenda de buscas (tempo, ISS, atualizações), baixar e instalar da galeria, backup, API local, MCP, métricas comuns (crate `sysinfo`), Docker | Windows e Linux diretamente (o app em Tauri é Rust); no Mac pela ponte UniFFI (Swift chama Rust) |
| **Nativo (adaptadores)** | Swift no Mac, Rust no Windows e no Linux | Janela atrás dos ícones, monitores e mesas, tocando agora, tela de bloqueio, agenda e lembretes, localização, bandeja/menu, iniciar com o sistema | Um adaptador por sistema, todos com a mesma interface (trait em Rust) |

### Por que essas

- **TypeScript para as regras:** é a linguagem de ~60% do projeto (contando a galeria), já roda nos três sistemas (toda WebView roda JS) e o app do Mac já executa TS no JavaScriptCore. Regra escrita uma vez, testada uma vez (Vitest).
- **Rust para os serviços:** o casco do Windows/Linux será Tauri, que é Rust, então os serviços em Rust não custam uma linguagem a mais lá. O Mac pode usá-los aos poucos pela UniFFI (a ponte que a Mozilla usa no Firefox para iOS) sem largar o Swift. O crate `sysinfo` já entrega CPU, memória, disco, rede e bateria nos três sistemas, o que elimina boa parte do `SystemMetrics`.
- **Swift continua no Mac:** a interface em SwiftUI e as integrações (WebKit, EventKit, MediaRemote, papel de parede por mesa) funcionam e estão polidas. Trocar por Tauri no Mac seria reescrever ~16 mil linhas para ficar igual ou pior.

### Alternativas consideradas

| Opção | Por que não |
|---|---|
| Tudo em Electron (Mac incluso) | ~150 MB e muita memória para um app que fica ligado o tempo todo; perde o acabamento nativo do Mac |
| Núcleo em TypeScript rodando em Node/Bun ao lado do app | Mais um runtime para empacotar e manter vivo em segundo plano; o Tauri já traz Rust |
| Swift no Windows/Linux | Dá para fazer (o Arc para Windows foi escrito em Swift, com `swift-winrt`), mas as ferramentas, a interface e a WebView ainda são imaturas fora do Mac, e no Linux quase não há o que usar |
| Núcleo inteiro em Rust, inclusive as regras | Regras puras ficam mais simples e mais testadas no TS, perto de quem as usa (as páginas) |

## Arquitetura alvo

```
┌──────────────────────────── web/ (TypeScript + Vue) ────────────────────────────┐
│ céus · widgets · Lab · compilador · formulário de opções · regras · contrato    │
└───────────────────────────────▲─────────────────────────────────────────────────┘
                                │ window.deskweb (contrato em JSON Schema)
┌───────────────────────────────┴──────── núcleo (Rust) ──────────────────────────┐
│ ajustes · perfis · galeria · tempo/ISS · atualizações · API local · MCP ·       │
│ backup · métricas (sysinfo) · Docker · monta o DeskContext de cada tela         │
└───────────────────────────────▲─────────────────────────────────────────────────┘
                                │ trait Platform (uma implementação por sistema)
┌──────────────┬────────────────┴───────────┬─────────────────────────────────────┐
│ macOS (Swift)│ Windows (Rust + WinRT)      │ Linux (Rust + X11/Wayland + D-Bus)  │
│ app atual    │ Tauri                       │ Tauri                               │
└──────────────┴─────────────────────────────┴─────────────────────────────────────┘
```

### A interface com o nativo (`Platform`)

Cada sistema implementa o mesmo conjunto. O que um sistema não tem devolve "não disponível", e a página esconde o recurso (o contexto ganha `platform` e `capabilities`).

| Capacidade | macOS | Windows | Linux | Primeira versão Win/Linux |
|---|---|---|---|---|
| Janela da página atrás dos ícones, por monitor | `NSWindow` no nível do papel de parede | WorkerW (como Lively e Wallpaper Engine) | X11: `_NET_WM_WINDOW_TYPE_DESKTOP`; Wayland: layer-shell (KDE, Sway, Hyprland) | Sim |
| Monitores (lista, nome, mudanças) | `NSScreen` | `EnumDisplayMonitors` | X11 RandR / Wayland outputs | Sim |
| Mesa atual (Space / desktop virtual) | `SpaceResolver` | `IVirtualDesktopManager` (documentada, mas só diz em que mesa está uma janela; mesa atual e aviso de troca dependem de interface não documentada) | `_NET_CURRENT_DESKTOP` (X11) | Não |
| Métricas além do `sysinfo` (temperatura, Wi-Fi) | IOKit, CoreWLAN | WMI, WLAN API | `/sys`, NetworkManager | Básico |
| Tocando agora | MediaRemote (helper atual) | Global System Media Transport Controls | MPRIS (D-Bus) | Não |
| Tela de bloqueio | Papel de parede do macOS | `LockScreen.SetImageFileAsync` (WinRT); a verificar na prova de conceito se funciona num app desktop sem identidade de pacote (MSIX) | Depende do ambiente | Não |
| Agenda e lembretes | EventKit | — (Outlook/Google por conta) | — | Não |
| E-mails (widget Caixa de entrada) | Apple Mail por AppleScript, com permissão de Automação | — (conta por IMAP ou Outlook) | — (conta por IMAP) | Não |
| Localização | CoreLocation | `Windows.Devices.Geolocation` | GeoClue | Não (cidade digitada) |
| Bandeja/menu e iniciar com o sistema | Barra de menu, `SMAppService` | Bandeja, registro | Bandeja (StatusNotifierItem), `.desktop` em autostart | Sim |
| Atalhos globais e modo interação (página na frente, ⌃⌥⌘I) | `GlobalHotKey`, nível da janela | `RegisterHotKey`, trazer a janela do WorkerW para a frente | X11: `XGrabKey`; Wayland: depende do ambiente (portal de atalhos globais, quando houver) | Não |
| Abrir `.deskwebbackup` com dois cliques | Tipo registrado no `Info.plist` | Associação de extensão no instalador (registro) | Tipo MIME e `.desktop` no pacote | Não |
| Hooks dos agentes de IA (`deskweb-hook`) | Script de shell | Script em PowerShell ou executável pequeno | Script de shell | Não |

## Para onde vai cada parte do core atual

| Arquivo (`Sources/DeskWebCore`) | Destino | Observação |
|---|---|---|
| `DeskContext` | Contrato em JSON Schema + tipos gerados | Fonte única para Swift, TS e Rust |
| `Weather`, `PlaceName`, `Satellite` | TS (URL e conversão) + núcleo (agenda das buscas) | Uma busca por app, não por tela. A espera depois de um 429 da Open-Meteo (hoje em `WeatherMonitor`) vai junto |
| `WeatherCache` | Núcleo | Última leitura em disco, para reabrir sem rede ou com a Open-Meteo recusando. A pasta de cache é a de cada sistema |
| `Formats`, `Localization` | TS (regras) + nativo (ler a preferência do sistema) | `locales/` já é comum |
| `ParamCatalog`, `ReleaseNotes`, `URLInput` | TS | Dados e validação |
| `Catalog`, `Gallery`, `WallpaperGallery`, `WallpaperMigration`, `RetiredWidgets` | TS (regras) + núcleo (baixar e gravar) | Galeria fica para depois da primeira versão. A fila do "Baixar todos" (`GalleryBulkInstall`) é regra pura: vai para o TS |
| `WidgetLibrary`, `WallpaperLibrary`, `Widgets` | Núcleo (arquivos) + TS (compilar, já é) | |
| `PageSettings`, `Profiles`, `ProfileAutomation`, `ScreenStore` | Núcleo | Formato em disco igual nos três |
| `Backup`, `BackupFile`, `ZipArchive`, `RestoreUndo` | Núcleo | Ver [Backup entre sistemas](#backup-entre-sistemas) |
| `Energy`, `LockScreen` (regras) | Núcleo | O "aplicar" é nativo |
| `SystemMetrics`, `Docker` | Núcleo (`sysinfo`, API do Docker) + nativo (extras) | Docker no Windows fala por named pipe (`npipe:////./pipe/docker_engine`), não por socket |
| `Updates` | Núcleo | Cada sistema com o seu instalador |
| `LocalAPI`, `LocalHTTP`, `MCPServer`, `Agents`, `Inbox`, `Accounts`, `GitHubProfile`, `Ntfy` | Núcleo | Depois da primeira versão. A assinatura do ntfy é só rede: das partes mais fáceis de levar |
| `AgentIntegrations` | Núcleo (editar os arquivos de configuração) + nativo (o script do hook) | O `deskweb-hook` é shell e usa `__CFBundleIdentifier`; no Windows precisa de outra versão |
| `NowPlaying`, `Agenda`, `CurrentLocation`, `SpaceResolver`, `DeskShortcut` | Modelo no contrato + fonte nativa | |
| `Lab` | Continua no Mac | Ferramenta de desenvolvimento |

### Backup entre sistemas

O `.deskwebbackup` pode ser o caminho para levar os ajustes de um Mac para um PC, e o formato não depende da Apple:

- **Arquivo:** ZIP sem compressão com JSON e os arquivos das bibliotecas. Com senha, o ZIP vai num envelope AES-256-GCM com chave por PBKDF2-SHA256. Em Rust, há crates para tudo isso (`zip`, `aes-gcm`, `pbkdf2`).
- **Telas:** o id do monitor já muda de um Mac para outro, e `BackupProfiles.adapted(to:)` redistribui o que estava em cada tela. A mesma regra serve entre sistemas.
- **O que não existe no outro sistema:** ao restaurar, os ajustes só do Mac são ignorados com aviso, nunca com erro, e continuam no arquivo se ele voltar para um Mac.
- **Cópia do "Desfazer":** fica sem senha no disco, com permissão 600, por até 7 dias. No Windows, a proteção equivalente é a permissão (ACL) da pasta do usuário.
- **Garantia:** um backup de exemplo com senha entra em `contract/fixtures/`, e o Swift e o Rust têm de abri-lo.

### Desempenho das cenas

As cenas foram ajustadas medindo o WebKit do Mac, e as regras valem para o código comum:

- Animar `transform` e `opacity` em elementos HTML; o que anima dentro de `<svg>` anda a 12 quadros por segundo (`web/src/sky/pace.ts`).
- Nada de ouvintes `animationstart`/`animationend`/`animationiteration`; use `v-finished` (`web/src/sky/finished.ts`). Um teste impede a volta deles.

As duas peças usam só a Web Animations API, que é padrão. O ganho, porém, só foi medido no WebKit do Mac: no WebView2 (Chromium) e no WebKitGTK é preciso medir de novo, inclusive com chuva, que é o caso mais pesado.

A leitura das métricas também saiu da thread principal no Mac. No núcleo em Rust, ela já nasce numa thread própria, e só o que o sistema exigir roda na da interface.

## Fases

Cada fase deixa o Mac funcionando e publicável. Nada de "big bang".

### Fase 0 · Contrato (1 a 2 dias)
- `DeskContext` descrito em JSON Schema em `contract/`, com exemplos (`contract/fixtures/*.json`).
- Um `.deskwebbackup` de exemplo, com senha e dados fictícios, entre os exemplos.
- Testes no Swift e no TS lendo os mesmos exemplos: se um lado mudar sem o outro, o teste quebra.
- Ganho imediato no Mac: hoje `DeskContext.swift` e `types.ts` são mantidos à mão, em paralelo.

### Fase 1 · Regras para o TypeScript (1 a 2 semanas)
- Tempo, lugar e ISS: URL e conversão em TS; o Swift passa a rodá-las no JavaScriptCore (mesmo esquema do compilador).
- Formulário de opções do papel de parede em Vue, a partir do manifesto (base: o editor de opções do Lab).
- Regras da galeria em TS.
- Critério: o Mac continua igual, com os mesmos testes passando.

### Fase 2 · Núcleo em Rust (2 a 3 semanas)
- Crate `deskweb-core` em `core/`: ajustes, perfis, agenda de buscas, métricas (`sysinfo`), montagem do contexto.
- Trait `Platform` com um adaptador falso para testes.
- Ponte UniFFI gerando o pacote Swift; o Mac troca um serviço por vez (primeiro as métricas e a agenda do tempo), sempre com a mesma interface Swift por fora.
- Decisão a tomar no fim da fase: se a ponte pesar demais no build do Mac, o Mac fica em Swift e o núcleo serve só Windows/Linux, com o contrato garantindo que os três se comportam igual.

### Fase 3 · Prova de conceito no Windows (3 a 5 dias)
- App Tauri em `desktop/` mostrando o Céu atrás dos ícones num monitor, com contexto vindo do núcleo.
- Responde à pergunta mais arriscada: a janela atrás dos ícones funciona bem (ícones clicáveis, Win+D, troca de papel de parede, vários monitores)?
- Mede a CPU das cenas no WebView2, com tempo limpo e com chuva, e compara com o Mac.

### Fase 4 · Primeira versão Windows (2 a 3 semanas)
- Escopo da seção abaixo, instalador `.msi` e `winget`.

### Fase 5 · Linux (1 a 2 semanas)
- X11, KDE, Sway e Hyprland. AppImage e `.deb`. GNOME com Wayland fica fora.

### Fase 6 · Release e CI (paralela às fases 4 e 5)
- GitHub Actions com macOS, Windows e Ubuntu: testes do TS, do Rust e do Swift; artefatos de cada sistema no mesmo release.
- Assinatura no Windows (certificado de código; sem ele o SmartScreen avisa) e verificação no Linux.

## Escopo da primeira versão Windows e Linux

**Entra:** os 10 céus, o Relógio e o Painel atrás dos ícones, por monitor (o Painel, hoje `painel-mac`, ganha um nome neutro e esconde pelo `capabilities` as métricas que o sistema não dá); opções do papel de parede; tempo pelo Open-Meteo com cidade digitada; métricas básicas; bandeja (trocar papel de parede, pausar, sair); iniciar com o sistema.

**Fica para depois:** widgets e galeria, modo interação, tocando agora, tela de bloqueio, mesas, agenda, e-mails, API local, MCP, ntfy, perfis, contas, backup e restauração, apresentação da primeira abertura, atualização automática.

O backup deve entrar junto com perfis, widgets e contas: antes disso, quase nada do arquivo teria onde ser restaurado.

Versões: Mac segue a numeração atual até a 1.0.0. Windows e Linux saem como prévia (por exemplo, `-preview`) até cobrirem o principal.

## Riscos

| Risco | Como lidar |
|---|---|
| WorkerW muda numa atualização do Windows | Prova de conceito primeiro (fase 3); acompanhar Lively Wallpaper, que é open source e enfrenta o mesmo |
| GNOME com Wayland não deixa janela atrás dos ícones | Fora da primeira versão; depois, avaliar uma extensão do GNOME |
| Ponte UniFFI complica o build do Mac (SwiftPM + binário Rust universal) | Decisão no fim da fase 2 (ver acima) |
| Testar em três sistemas | VMs (UTM/Parallels com Windows ARM) e CI com os três |
| WebView diferente em cada sistema (WebView2 no Windows, WebKitGTK no Linux) | As cenas já evitam recursos exóticos; medir a CPU em cada uma (ver [Desempenho das cenas](#desempenho-das-cenas)); rodar as prévias também no CI do Windows |
| Backup de um sistema não abrir em outro | Mesmo arquivo de exemplo testado no Swift e no Rust; versão do formato no manifesto |
| Custo da assinatura no Windows | Começar sem assinatura (aviso do SmartScreen) e decidir depois |

## Próximo passo

Fase 0: contrato em JSON Schema com exemplos e testes nos dois lados. Vale mesmo que o Windows demore, porque já protege o Mac.
