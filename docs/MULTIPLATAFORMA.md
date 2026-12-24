# DeskWeb no Windows: plano

> Estado: fase 0 pronta (contrato). No Windows, as fases 1 a 3 e a lista "Depois da prévia" estão prontas e funcionam no 11 24H2, em máquina virtual; faltam a publicação e os testes que pedem um PC. Revisado em 24/12/2026, com o app na 0.32.2.
>
> **Foco: só Windows.** Linux e a passagem do Mac para o núcleo comum ficam para [depois](#depois-do-windows).

O objetivo é levar o DeskWeb para o Windows sem manter dois apps inteiros. As páginas (céus, relógio, painel) são as mesmas do Mac; o que depende do sistema (janela atrás dos ícones, bandeja, métricas) fica numa camada fina em Rust. O app do Mac continua em Swift, como está.

As decisões abaixo já deixam espaço para o Linux, mas nada é feito para ele agora. A primeira versão não precisa ter tudo: ver [Escopo da primeira versão](#escopo-da-primeira-versão-no-windows).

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
| **Núcleo (serviços)** | Rust | O que faz entrada e saída sem depender do sistema: ajustes e perfis em disco, agenda de buscas (tempo, ISS, atualizações), baixar e instalar da galeria, backup, API local, MCP, métricas comuns (crate `sysinfo`), Docker | Windows (o app em Tauri é Rust). Depois, Linux e, se valer a pena, o Mac pela ponte UniFFI (Swift chama Rust) |
| **Nativo (adaptadores)** | Swift no Mac, Rust no Windows e no Linux | Janela atrás dos ícones, monitores e mesas, tocando agora, tela de bloqueio, agenda e lembretes, localização, bandeja/menu, iniciar com o sistema | Um adaptador por sistema, todos com a mesma interface (trait em Rust) |

### Por que essas

- **TypeScript para as regras:** é a linguagem de ~60% do projeto (contando a galeria), já roda nos três sistemas (toda WebView roda JS) e o app do Mac já executa TS no JavaScriptCore. Regra escrita uma vez, testada uma vez (Vitest).
- **Rust para os serviços:** o casco do Windows/Linux será Tauri, que é Rust, então os serviços em Rust não custam uma linguagem a mais lá. Mais tarde, o Mac pode usá-los aos poucos pela UniFFI (a ponte que a Mozilla usa no Firefox para iOS) sem largar o Swift. O crate `sysinfo` já entrega CPU, memória, disco, rede e bateria nos três sistemas, o que elimina boa parte do `SystemMetrics`.
- **Swift continua no Mac:** a interface em SwiftUI e as integrações (WebKit, EventKit, MediaRemote, papel de parede por mesa) funcionam e estão polidas. Trocar por Tauri no Mac seria reescrever ~16 mil linhas para ficar igual ou pior.

### Alternativas consideradas

| Opção | Por que não |
|---|---|
| Tudo em Electron (Mac incluso) | ~150 MB e muita memória para um app que fica ligado o tempo todo; perde o acabamento nativo do Mac |
| Núcleo em TypeScript rodando em Node/Bun ao lado do app | Mais um runtime para empacotar e manter vivo em segundo plano; o Tauri já traz Rust |
| Swift no Windows/Linux | Dá para fazer (o Arc para Windows foi escrito em Swift, com `swift-winrt`), mas as ferramentas, a interface e a WebView ainda são imaturas fora do Mac, e no Linux quase não há o que usar |
| Núcleo inteiro em Rust, inclusive as regras | Regras puras ficam mais simples e mais testadas no TS, perto de quem as usa (as páginas) |

## Arquitetura alvo

O desenho completo. Nesta etapa só entram as páginas, o núcleo e a coluna do Windows; o Mac liga-se às páginas direto, pelo contrato, sem passar pelo núcleo.

```
┌──────────────────────────── web/ (TypeScript + Vue) ────────────────────────────┐
│ céus · widgets · Lab · compilador · formulário de opções · regras · contrato    │
└───────────────────────────────▲─────────────────────────────────────────────────┘
                                │ window.deskweb (contrato: contract/)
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

Cada sistema implementa o mesmo conjunto. O que um sistema não tem devolve "não disponível", e a página esconde o recurso (o campo não vem no contexto, ou vem `null`).

| Capacidade | macOS | Windows | Linux | Primeira versão no Windows |
|---|---|---|---|---|
| Janela da página atrás dos ícones, por monitor | `NSWindow` no nível do papel de parede | WorkerW (como Lively e Wallpaper Engine) | X11: `_NET_WM_WINDOW_TYPE_DESKTOP`; Wayland: layer-shell (KDE, Sway, Hyprland) | Sim |
| Monitores (lista, nome, mudanças) | `NSScreen` | `EnumDisplayMonitors` | X11 RandR / Wayland outputs | Sim |
| Mesa atual (Space / desktop virtual) | `SpaceResolver` | `IVirtualDesktopManager` (documentada, mas só diz em que mesa está uma janela; mesa atual e aviso de troca dependem de interface não documentada) | `_NET_CURRENT_DESKTOP` (X11) | Não |
| Métricas além do `sysinfo` (temperatura, Wi-Fi) | IOKit, CoreWLAN | WMI, WLAN API | `/sys`, NetworkManager | Básico |
| Tocando agora | MediaRemote (helper atual) | Global System Media Transport Controls | MPRIS (D-Bus) | Não |
| Tela de bloqueio | Papel de parede do macOS | `LockScreen.SetImageFileAsync` (WinRT); a verificar na prova de conceito se funciona num app desktop sem identidade de pacote (MSIX) | Depende do ambiente | Não |
| Agenda e lembretes | EventKit | Calendários por endereço `.ics`; sem lembretes | — | Não |
| E-mails (widget Caixa de entrada) | Apple Mail por AppleScript, com permissão de Automação | — (conta por IMAP ou Outlook) | — (conta por IMAP) | Não |
| Localização | CoreLocation | `Windows.Devices.Geolocation` | GeoClue | Não (cidade digitada) |
| Bandeja/menu e iniciar com o sistema | Barra de menu, `SMAppService` | Bandeja, registro | Bandeja (StatusNotifierItem), `.desktop` em autostart | Sim |
| Atalhos globais e modo interação (página na frente, ⌃⌥⌘I) | `GlobalHotKey`, nível da janela | `RegisterHotKey`, trazer a janela do WorkerW para a frente | X11: `XGrabKey`; Wayland: depende do ambiente (portal de atalhos globais, quando houver) | Não |
| Abrir `.deskwebbackup` com dois cliques | Tipo registrado no `Info.plist` | Associação de extensão no instalador (registro) | Tipo MIME e `.desktop` no pacote | Não |
| Hooks dos agentes de IA (`deskweb-hook`) | Script de shell | Script em PowerShell ou executável pequeno | Script de shell | Não |

## Para onde vai cada parte do core atual

Destino final de cada parte. Para o Windows, só é escrito o que está no [escopo da primeira versão](#escopo-da-primeira-versão-no-windows); os arquivos em Swift continuam no Mac.

| Arquivo (`Sources/DeskWebCore`) | Destino | Observação |
|---|---|---|
| `DeskContext` | Contrato em `contract/` | Os mesmos exemplos testados no Swift, no TS e, na fase 2, no Rust |
| `Weather`, `PlaceName`, `Satellite` | Núcleo (URL, conversão e agenda das buscas) | Uma busca por app, não por tela. A espera depois de um 429 da Open-Meteo (hoje em `WeatherMonitor`) vai junto |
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

As duas peças usam só a Web Animations API, que é padrão. O ganho, porém, só foi medido no WebKit do Mac: no WebView2 (Chromium) é preciso medir de novo, inclusive com chuva, que é o caso mais pesado.

A leitura das métricas também saiu da thread principal no Mac. No núcleo em Rust, ela já nasce numa thread própria, e só o que o sistema exigir roda na da interface.

## Fases

A ordem põe o maior risco na frente: antes de escrever o núcleo, provar que a janela atrás dos ícones funciona. O Mac continua funcionando e publicável em todas elas.

O código é escrito com IA, então o plano não tem prazo por fase: o ritmo depende do que só uma pessoa, ou um PC com Windows, resolve.

| Fase | O que depende de uma pessoa |
|---|---|
| 0 · Contrato | Só revisar |
| 1 · Prova de conceito | Rodar num Windows 11 e dizer se a janela atrás dos ícones funciona bem |
| 2 · Núcleo | Só revisar: os testes rodam no Mac |
| 3 · Primeira versão | Usar no dia a dia e aprovar o visual |
| 4 · Release e CI | Contas e segredos do GitHub, envio ao `winget` e decisão sobre a assinatura |

### Fase 0 · Contrato (pronta)
- Exemplos em `contract/fixtures/*.json`, lidos pelos testes do Swift e do TS: se um lado mudar sem o outro, o teste quebra. O Rust entra nos mesmos exemplos na fase 2.
- O contexto ganhou `platform`, e as métricas que só o Mac tem viraram opcionais. O Painel esconde o que falta.
- Sem JSON Schema: seria uma terceira descrição mantida à mão. O compilador do TypeScript confere os exemplos contra `types.ts`.
- Sem `capabilities`: campo ausente ou `null` já diz o que o sistema não tem. Entra se alguma tela precisar.

### Fase 1 · Prova de conceito
- App Tauri em `desktop/` mostrando um céu atrás dos ícones, com um contexto fixo tirado dos exemplos do contrato.
- Verifica: ícones clicáveis, Win+D, troca do papel de parede do sistema, dois monitores com escalas diferentes, conectar e desconectar monitor, suspender e voltar, reinício do Explorer.
- Mede a CPU das cenas no WebView2, com tempo limpo e com chuva.
- **Decisão no fim:** se a janela atrás dos ícones não for confiável, o plano para aqui e é revisto antes de gastar com o núcleo.

Resultado em 23/12/2026, no Windows 11 24H2 (26100, ARM, app x64 emulado) dentro do UTM. Código e roteiro em [desktop/](../desktop/README.md).

| Teste | Resultado |
|---|---|
| Céu atrás dos ícones | Passou (arranjo novo do 24H2, com a janela dentro do `Progman`) |
| Selecionar e abrir ícones | Passou; arrastar e botão direito não testados |
| Win+D, ida e volta | Passou |
| Troca do papel de parede do sistema | Passou |
| Reinício do Explorer | Passou: a cena volta sozinha |
| Troca de resolução | Passou |
| Sair | Passou: o papel de parede do Windows volta |
| Dois monitores com escalas diferentes, conectar e desconectar | Falta |
| Suspender e voltar | Falta |
| Windows 11 anterior ao 24H2 (arranjo clássico) | Falta |

CPU em 1024x768, com o Céu · Montanhas à noite, em 20 s: 5,3% da máquina com céu limpo e 7,2% com chuva, em 4 núcleos, com cerca de 400 MB de memória. Como é emulação dentro de máquina virtual, serve só para comparar uma cena com a outra; a referência tem de vir de um PC.

### Fase 2 · Núcleo em Rust, só para o Windows
- Crate em `core/`: ajustes em disco, clima (busca, última leitura guardada e espera depois de um 429), métricas (`sysinfo`) e montagem do contexto.
- Conversão do tempo, busca de cidade e formatos também em Rust, e não em TypeScript como o plano previa: a página continua recebendo o contrato pronto, sem uma etapa a mais. Os casos de `contract/cases/` rodam no Swift e no Rust e garantem o mesmo resultado.
- Trait `Platform` com um adaptador falso para testes, que rodam também no Mac.
- Sem ponte UniFFI.

**Situação (23/12/2026):** pronta e testada no Windows 11 24H2 em máquina virtual: Painel com métricas reais, troca de papel de parede pela bandeja, escolha gravada em disco, clima ao vivo e aviso no registro quando não há internet. O clima real chegou em 2 s, com as nuvens na cena. Faltam a bateria em um notebook e a órbita da ISS, que ainda não é buscada.

### Fase 3 · Primeira versão
- O escopo da seção abaixo, com a janela de ajustes em Vue (o formulário de opções parte do editor do Lab).
- Instalador `.exe` (NSIS, `desktop/installer.nsi`), gerado no próprio Mac por `scripts/build-desktop.sh`: por usuário, sem pedir administrador, em português, inglês e espanhol. O `.msi` só se gera no Windows e fica para depois, se fizer falta; o `winget` aceita o `.exe`.
- A janela de ajustes segue a do Mac em layout e organização: mesmo menu lateral, mesmas seções e nomes, mesma ordem, e nada é gravado até Salvar. A aparência (fonte, cores, ícones e controles) é a do Windows. Um teste compara o menu com `SettingsView.swift`.

**Situação (24/12/2026):** todas as seções dos Ajustes funcionam, e a lista "Depois da prévia" está pronta. Há pausa manual, por bateria, por economia de bateria e por tela coberta. O instalador foi testado instalando, atualizando com o app aberto e desinstalando: os ajustes ficam e o papel de parede do Windows volta. Não testados: bateria em notebook, tela bloqueada e dois monitores.

### Fase 4 · Release e CI (junto com a fase 3)
- GitHub Actions (`.github/workflows/ci.yml`), em push na `main` e em pull request: primeiro o Sonar e, se o quality gate passar, testes das páginas no Linux, do Swift e das traduções no Mac, do Rust no Windows.
- O instalador é gerado no Linux, para não depender da fila de Macs do GitHub, e um job no Windows instala, abre, atualiza e desinstala de verdade (`desktop/scripts/testar-instalador.ps1`). O `.exe` fica como artefato da execução.
- Uma versão só para os dois sistemas: a do `Info.plist` e a do `Cargo.toml` da raiz sobem juntas (um teste falha se divergirem), e o `scripts/release.sh` anexa o DMG e o instalador ao mesmo release.
- Assinatura de código: sem ela o SmartScreen avisa. A primeira versão sai sem assinatura.

## Escopo da primeira versão no Windows

**Sistema:** Windows 11, x64. ARM64 e Windows 10 ficam para depois da prova de conceito.

**Entra:**
- os 10 céus, o Relógio e o Painel atrás dos ícones, por monitor (o Painel, hoje `painel-mac`, ganha um nome neutro e esconde as métricas que o sistema não dá);
- opções do papel de parede;
- tempo pelo Open-Meteo, com cidade digitada;
- métricas básicas;
- bandeja (trocar papel de parede, pausar, sair) e iniciar com o Windows;
- pausa com a tela bloqueada, para não gastar CPU à toa;
- português, inglês e espanhol, com as traduções de `locales/`.

**Ficou para depois, no Windows:** o que está na lista abaixo.

### Depois da prévia

Na ordem em que entram (decidido em 23/12/2026):

1. Telas e URLs e a Documentação: Guia de papéis de parede, Guia de widgets e Parâmetros (prontas).
2. Modo interação (pronto).
3. Aviso de versão nova e "O que há de novo" (prontos). Só conta o release que traz o instalador do Windows.
4. Tela de bloqueio: foto do papel de parede da tela principal (pronta).
5. Mesas virtuais, órbita da ISS e o resto do Painel: GPU, uso, sinal do Wi-Fi e Docker (pronto).
6. Tocando agora (pronto).
7. Agentes de IA, API local e MCP (prontos; o MCP lê, cria, põe e tira widgets como no Mac).
8. Perfis (prontos); backup e restauração (prontos).
9. Widgets, Galeria de widgets e papéis de parede da pessoa e da galeria (prontos; cada widget diz no manifesto em que sistemas funciona), com o que eles usam: contas, agenda, ntfy e "Usar a localização do computador" (prontos). Ficam só no Mac os widgets de e-mail, lembretes, estado térmico e memória swap, por dependerem de apps ou medidas do macOS.
10. Apresentação da primeira abertura (pronta).

**Telas e URLs no Windows:** a página da pessoa recebe no endereço os mesmos parâmetros `deskweb_*` do Mac, fora os que o Windows não tem (a tela Parâmetros de cada sistema lista só os dele), e os dados ao vivo em `window.deskweb`. Ela não alcança os comandos do app nem baixa arquivos, e uma janela nova só abre no navegador, com clique. Uma URL que não abre mostra um aviso e é tentada de novo a cada minuto. Cada tela é reconhecida pelo modelo do monitor e pela porta em que está ligado.

**Modo interação no Windows:** liga pela bandeja, por `Ctrl+Alt+Win+I` ou em Geral e Sobre (sempre ligado). A janela da página troca de lugar com os ícones: fica na frente deles e atrás de todas as outras janelas. Ligado pela bandeja ou pelo atalho, nada pausa; sempre ligado, as pausas de Energia continuam valendo. Na página padrão, um link abre no navegador; nas URLs da pessoa, só os que pedem janela nova. O botão direito abre o menu do DeskWeb, menos em campos de texto e quando a página trata o clique.

**Agentes de IA no Windows:** a conexão local tem as mesmas rotas do Mac (`docs/API.md`). No lugar do script de shell, os agentes chamam o `deskweb-hook.exe`, instalado ao lado do app: é um programa de console porque o PowerShell não espera a resposta de um programa de janela. O comando vai sem aspas, com `/` e com o caminho curto da pasta, a única forma que vale em bash, cmd e PowerShell. O desinstalador tira os hooks. Porta e token ficam em `%APPDATA%\app.deskweb.desktop\agent-connection.json`.

**Perfis no Windows:** o arquivo de ajustes guarda a lista no formato do Mac, com o perfil ativo também nos campos de antes, então quem já usava fica com tudo no Padrão. As regras de Wi-Fi precisam da Localização ligada, porque sem ela o Windows 11 não informa o nome da rede.

**Backup no Windows:** é o mesmo arquivo `.deskwebbackup` do Mac, nos dois sentidos. Os exemplos em `contract/fixtures/` (`mac.deskwebbackup` e `windows.deskwebbackup`) são abertos pelos testes do outro sistema. O instalador registra a extensão; com o app já aberto, a segunda cópia entrega o arquivo à primeira e sai. Os arquivos ficam em `%APPDATA%\app.deskweb.desktop\widgets` e `papeis-de-parede`, com `galeria.json` ao lado.

**Widgets no Windows:** o compilador de widgets do Mac (`widget-compiler.js`) roda dentro do app em um motor JavaScript próprio (QuickJS), sem navegador, e a biblioteca é a pasta `%APPDATA%\app.deskweb.desktop\widgets`, relida a cada 3 s. A grade segue as regras do Mac, com o espaço dos ícones à esquerda, onde o Windows os põe. Atalhos de apps, pastas e arquivos usam os ícones do Explorador; o que se arrasta para a mesa vira atalho, e a Lixeira é a do Windows. Os links dos widgets para apps do Mac abrem o equivalente (Monitor de Atividade → Gerenciador de Tarefas, por exemplo). Um teste desenha toda a galeria com os dados que o Windows envia.

**Galeria no Windows:** lê o mesmo `gallery/index.json` da `main` (uma vez por dia, com a busca automática ligada, e ao abrir a tela) e guarda a última lista para abrir sem rede. O que é de outro sistema (`platform`) não aparece. Um arquivo só entra se compilar; versão, SHA-256 e a versão dispensada ficam em `galeria.json`, no formato do Mac. Criar, importar (botão ou soltar na janela), exportar, apagar e baixar todos funcionam como no Mac. Os widgets da galeria com textos neutros só chegam ao Windows depois que esta branch entrar na `main`: até lá, a galeria publicada ainda mostra textos do Mac e `NaN` na divisão da CPU.

**Contas e ntfy no Windows:** as mesmas contas do Mac (GitHub, GitLab, Kanbanize e ntfy), no `settings.json` e no backup. `deskweb.fetch` sai do app, com as mesmas regras de caminho, método, cabeçalhos e tamanho; a página nunca recebe a chave. Os endereços podem ser `http://`, para servidores na rede da pessoa. Cada conta do ntfy com tópicos mantém uma conexão, que volta sozinha de onde parou, e as mensagens aparecem em Avisos mesmo com a conexão local desligada.

**Localização no Windows:** "Usar a localização do computador" fica nas opções do papel de parede, como no Mac. O app pergunta ao serviço de Localização do Windows a cada 15 minutos e, a 500 m do último lugar, busca o clima de novo (`desktop/src/location.rs`). A posição fica só na memória e só vai para a Open-Meteo. O Windows nem sempre diz a cidade: sem ela, aparece "Local atual". `DESKWEB_LOCAL=-8.05,-34.9` finge um lugar, para testar.

**Apresentação no Windows:** abre sozinha só numa instalação nova e volta se o app fechar no meio; depois, pela bandeja (`web/src/settings/IntroApp.vue`). As cinco etapas são as do Mac. Em Permissões só há Localização e Abrir ao iniciar sessão: a agenda entra por endereço `.ics`, em Monitoramento.

**Agenda no Windows:** o Windows não tem uma agenda comum a todos os apps, como o Calendário do Mac, então cada calendário entra pelo endereço `.ics` dele (Google, Outlook, iCloud ou qualquer outro), em Monitoramento › Agenda. O app lê a cada 15 minutos e abre as repetições (`core/src/ics.rs`); os eventos chegam aos widgets no mesmo formato do Mac e valem para "Durante reuniões" e "Pular feriados". Os endereços são secretos: no backup, vão junto das contas, com senha. Convites recusados não dá para reconhecer pelo arquivo. Lembretes ficam só no Mac.

**Papéis de parede no Windows:** os oficiais vêm embutidos e funcionam sem internet. A pessoa pode pôr os seus em `%APPDATA%\app.deskweb.desktop\papeis-de-parede` ou baixar da galeria; um arquivo com o nome de um oficial entra no lugar dele, e removê-lo traz o oficial de volta. O app lê a pasta a cada 3 segundos (`desktop/src/scenes.rs`, `core/src/catalog.rs`). Os textos que citam o Mac são trocados na instalação pela mesma lista de `prepare-ui.mjs`.

**Guias no Windows:** têm os textos do Mac, com um aviso de que os nomes são os de lá. Um teste compara os textos e a lista de parâmetros com o código do Mac, e outro confere os parâmetros com o endereço real (`contract/fixtures/url-windows.json`).

Versões: Mac e Windows saem com o mesmo número, no mesmo release (ver a fase 4).

## Depois do Windows

- **Linux:** X11, KDE, Sway e Hyprland; AppImage e `.deb`. Reaproveita o núcleo e o app em Tauri; muda o adaptador nativo. GNOME com Wayland não deixa pôr janela atrás dos ícones: fica fora, ou depende de uma extensão.
- **Mac no núcleo comum:** regras em TypeScript no JavaScriptCore (como o compilador já faz) e serviços em Rust pela UniFFI, um de cada vez. Só vale se manter as duas versões das regras começar a dar trabalho.

## Riscos

| Risco | Como lidar |
|---|---|
| WorkerW muda numa atualização do Windows | Prova de conceito antes do núcleo (fase 1); acompanhar Lively Wallpaper, que é open source e enfrenta o mesmo |
| Testar sem um PC com Windows | Máquina virtual (UTM/Parallels, Windows ARM) serve para começar; dois monitores e CPU só valem medidos num PC de verdade |
| Regras do tempo e dos formatos em duas linguagens (Swift no Mac, Rust no Windows) | Mesmos casos (`contract/cases/`) testados nos dois lados |
| WebView diferente do Mac (WebView2, que é Chromium) | As cenas já evitam recursos exóticos; medir a CPU no WebView2 (ver [Desempenho das cenas](#desempenho-das-cenas)); rodar as prévias também no CI do Windows |
| Backup de um sistema não abrir em outro | Mesmo arquivo de exemplo testado no Swift e no Rust; versão do formato no manifesto |
| Custo da assinatura no Windows | Começar sem assinatura (aviso do SmartScreen) e decidir depois |

## Próximo passo

Juntar a branch `windows` na `main` e publicar o primeiro release com o instalador do Windows. Antes, terminar os testes que faltam (lista em [desktop/README.md](../desktop/README.md#testar-no-windows-11)), de preferência num PC com Windows 11 e dois monitores.
