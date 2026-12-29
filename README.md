<p align="center">
  <img src="Resources/AppIcon-1024.png" width="128" height="128" alt="Ícone do DeskWeb">
</p>

<h1 align="center">DeskWeb</h1>

<p align="center">Uma mesa viva para macOS e Windows 11: papéis de parede que seguem o céu do seu lugar em tempo real, widgets de clima, agenda, sistema, GitHub e GitLab, seus agentes de IA à vista e perfis que trocam sozinhos. Ou qualquer página web de fundo, uma por monitor.</p>

<p align="center">
  <a href="https://github.com/FernandoWahl/deskweb/releases">Baixar</a> ·
  <a href="docs/API.md">API para páginas</a> ·
  <a href="docs/DESENVOLVIMENTO.md">Desenvolvimento</a> ·
  <a href="locales/README.md">Traduzir</a> ·
  <a href="https://github.com/sponsors/FernandoWahl">Apoiar ❤️</a> ·
  <a href="README.en.md">English</a>
</p>

![Céu ao vivo: pôr do sol sobre as montanhas, com relógio, nascer e pôr do sol, lua e tempo](docs/images/ceu.png)

## O que é

O DeskWeb fica na barra de menu do Mac (ou na bandeja do Windows, perto do relógio) e põe uma página web atrás dos ícones da mesa, no lugar do papel de parede. Pode ser um site, um painel, um projeto seu em `localhost` ou um arquivo HTML. Cada monitor tem a sua URL, e a página sabe em que tela e em qual mesa (Space) está.

Sem URL configurada, ele mostra uma das páginas que já vêm com o app:

| Página | O que mostra |
|---|---|
| **Céu ao vivo** | O céu do seu lugar na hora certa: cor pela altura do sol, sol e lua no caminho real do céu (altura e direção de verdade para o lugar e a data), fase da lua, nascer e pôr, tempo agora e paisagens (montanhas, dunas, mar, cidade…) |
| **Painel do Mac** (no Windows, **Painel do sistema**) | CPU, memória, rede, disco, energia, sistema e Docker em cartões que se atualizam sozinhos |
| **Relógio clássico** | Relógio, data e o número da tela e da mesa |

O Céu tem 10 paisagens, e cada uma muda com a hora, o tempo, a estação e a lua:

![Quatro cenas do Céu: cidade à noite, dunas no pôr do sol, glaciar ao amanhecer e estação sob chuva ao meio-dia](docs/images/cenas.png)

Um dia inteiro em cada papel de parede, da madrugada à noite seguinte:

<table>
  <tr><td align="center"><img src="docs/images/gifs/ceu-montanhas.gif" width="400" alt="Céu · Montanhas"><br><sub>Céu · Montanhas</sub></td><td align="center"><img src="docs/images/gifs/ceu-colinas.gif" width="400" alt="Céu · Colinas"><br><sub>Céu · Colinas</sub></td></tr>
  <tr><td align="center"><img src="docs/images/gifs/ceu-dunas.gif" width="400" alt="Céu · Dunas"><br><sub>Céu · Dunas</sub></td><td align="center"><img src="docs/images/gifs/ceu-mar.gif" width="400" alt="Céu · Mar"><br><sub>Céu · Mar</sub></td></tr>
  <tr><td align="center"><img src="docs/images/gifs/ceu-cidade.gif" width="400" alt="Céu · Cidade"><br><sub>Céu · Cidade</sub></td><td align="center"><img src="docs/images/gifs/ceu-floresta.gif" width="400" alt="Céu · Floresta"><br><sub>Céu · Floresta</sub></td></tr>
  <tr><td align="center"><img src="docs/images/gifs/ceu-lago.gif" width="400" alt="Céu · Lago"><br><sub>Céu · Lago</sub></td><td align="center"><img src="docs/images/gifs/ceu-campo.gif" width="400" alt="Céu · Campo"><br><sub>Céu · Campo</sub></td></tr>
  <tr><td align="center"><img src="docs/images/gifs/ceu-estacao.gif" width="400" alt="Céu · Estação Central"><br><sub>Céu · Estação Central</sub></td><td align="center"><img src="docs/images/gifs/ceu-glaciar.gif" width="400" alt="Céu · Glaciar"><br><sub>Céu · Glaciar</sub></td></tr>
  <tr><td align="center"><img src="docs/images/gifs/relogio-classico.gif" width="400" alt="Relógio clássico"><br><sub>Relógio clássico</sub></td><td align="center"><img src="docs/images/gifs/painel-mac.gif" width="400" alt="Painel do Mac"><br><sub>Painel do Mac</sub></td></tr>
</table>

![Painel do Mac: cartões de CPU, memória, rede, disco, energia e sistema](docs/images/painel.png)

## Widgets

São 65 widgets prontos na galeria (Ajustes › Galeria de widgets), 62 deles também no Windows, instalados com um clique e posicionados numa grade por cima da página. Cada um tem as suas opções, e você pode escrever os seus num arquivo `.widget.vue`.

![Widgets da galeria: clima agora, previsão de 5 dias, calendário, pomodoro, relógio mundial, sol do dia, rede, fase da lua, bateria e cotação](docs/images/widgets.png)

## Recursos

Os recursos valem para os dois sistemas, com os nomes e atalhos do Mac; o que muda está em [Diferenças no Windows](#diferenças-no-windows).

- **Cada monitor do seu jeito** (Ajustes › Telas): um mapa mostra os monitores no lugar em que estão. Cada um segue o perfil ativo ou fica com um perfil fixo, e mostra o papel de parede, fotos e vídeos só dele, um site ou nada. Dá para pôr um apelido, e tudo é lembrado quando o monitor é reconectado. No Mac, uma mesa (Space) também pode ter um perfil só dela; as outras continuam iguais à tela. Para levar um widget de um monitor para outro, arraste em **Editar widgets** ou use **Mover para** no botão direito.
- **Widgets** numa grade por cima da página: os da galeria (relógio, CPU, clima, GitLab e outros) e os que você escrever num arquivo `.widget.vue` (com guia nos Ajustes e no [docs/WIDGETS.md](docs/WIDGETS.md)).
- **Fotos e vídeos como fundo**: arraste arquivos ou uma pasta para a mesa no modo interação, ou escolha em Ajustes › Papéis de parede › Fotos e vídeos. Trocam por tempo, com os widgets por cima; vídeos tocam sempre sem som. Os arquivos ficam onde estão: o que sair do lugar é pulado.
  <!-- Temas escondidos até serem refeitos:
  - **Temas** (Ajustes › Temas): Dev, Minimalista e Foco põem papel de parede, widgets e posições num clique, num perfil novo. **Compartilhar minha mesa** salva a sua num `.deskwebtheme`, sem contas, chaves, cidade, URLs nem textos, que abre no Mac e no Windows.
  -->
- **Dados do Mac para a página**: tela, mesa, ajustes, tempo e métricas do sistema, por JavaScript (`window.deskweb`) ou na URL. Veja a [API](docs/API.md).
- **Modo interação** (`⌃⌥⌘I`): a página passa para a frente e aceita mouse e teclado; o mesmo atalho devolve ao fundo. Também pode ficar **sempre ligado** (Ajustes › Geral e Sobre), sem os ícones do Finder na mesa. O botão direito abre o **menu da mesa**: adicionar widget no quadro clicado, opções, tamanho, duplicar e remover o widget, papel de parede, perfil, pausar, recarregar e copiar a imagem da mesa; em cima de um link, abrir no navegador e copiar.
- **Apps, pastas e arquivos na mesa**: arraste do Finder ou do Dock para a mesa no modo interação, ou use Adicionar app… e Adicionar pasta… no botão direito. Um clique abre; o menu da pasta mostra o conteúdo e abre no Terminal. Os widgets também têm links: PRs, MRs, pipelines, cards do kanban e reuniões (botão Entrar) abrem no navegador, e os do Mac abrem o app ou o ajuste do assunto.
- **Backup e restauração** (Ajustes › Backup, ou no fim da apresentação): escolha o que guardar (perfis, papéis de parede, widgets e o que você registra neles, ajustes e contas) em um arquivo `.deskwebbackup`. Com as contas, a senha é obrigatória e o arquivo vai criptografado. Dá para desfazer a última restauração. Na aba **Automático**, o app faz um por dia na pasta e no horário que você escolher e guarda os últimos (2, se você não mudar).
- **Idioma e formatos**: português, inglês e espanhol; data, hora 12/24 h e °C/°F. A troca vale na hora, inclusive nos Ajustes.
- **Galeria de widgets**: 65 widgets prontos (relógio, CPU e outras métricas do Mac, clima e céu, agenda e lembretes do Mac, tempo e datas, produtividade, água, café, hábitos e outros contadores do dia, os perfis do próprio DeskWeb, treino e nutrição do openGym e do openNutrition, agentes de IA, GitHub, GitLab e kanban do Kanbanize/Businessmap) para instalar com um clique, com aviso de versão nova.
- **Contas**: cadastre uma vez o endereço e a chave do GitHub, do GitLab, do Kanbanize, do openGym e do openNutrition em Ajustes › Contas e escolha a conta nas opções de cada widget. O app faz a chamada, então não precisa de proxy, e os widgets nunca veem a chave.
- **ntfy**: assine tópicos do [ntfy](https://ntfy.sh) numa conta (ntfy.sh, servidor próprio ou um na sua rede) e cada mensagem vira um card no widget **Avisos na mesa**. Scripts também podem publicar direto no DeskWeb no formato do ntfy (`POST /v1/ntfy/<tópico>`). Veja a [API](docs/API.md#ntfy).
- **Agentes de IA**: mostra na mesa o que cada sessão do Claude Code, do Codex, do Cursor e do Antigravity (`agy`) está fazendo, recebe cards de scripts, do n8n e da CI por uma conexão local com token, e deixa um agente mexer na mesa pelo MCP (cards, widgets e, se liberado, URLs e perfis). Veja a [API](docs/API.md#agentes-de-ia-cards-e-mcp-0150).
- **Perfis**: página, widgets e URLs que trocam juntos, pela barra de menu ou nos Ajustes (ex.: Trabalho e Pessoal). Também trocam sozinhos pela rede Wi-Fi e pelo horário, e cada perfil escolhe o que fazer durante reuniões da agenda (menos movimento, outro perfil ou pausa). Uma tela com perfil fixo não troca junto.
- **Energia**: pausa a página quando a mesa está coberta, na bateria, no Modo de Pouca Energia ou com o Mac quente, e reduz o movimento fora da tomada. Cada regra pode ser desligada.
- **Tela de bloqueio**: uma foto parada do céu, sem relógio nem faixa de informações, vira o papel de parede do macOS e aparece na tela de bloqueio e na de login. Atualiza a cada 2, 5, 10 ou 15 minutos e ao bloquear; ao desligar, volta o papel de parede de antes.
- **Leve**: desativar fecha todas as páginas. Tudo roda no seu computador; a rede só é usada pelas páginas que você abrir e pelo tempo, quando ligado.

### Diferenças no Windows

- **Agenda**: cada calendário entra pelo endereço `.ics` dele (Google, Outlook, iCloud ou outro), em Ajustes › Monitoramento › Agenda.
- **Tela de bloqueio**: a foto entra só na tela de bloqueio; o papel de parede do Windows não muda.
- **Só no Mac**: os widgets de lembretes, estado térmico e memória swap.
- **Perfis por Wi-Fi**: precisam da Localização do Windows ligada; sem ela, o Windows não informa o nome da rede.
- **Backup**: o arquivo `.deskwebbackup` abre nos dois sistemas.

## Instalar

### No Mac

Com o [Homebrew](https://brew.sh):

```zsh
brew install --cask fernandowahl/tap/deskweb
```

O cask já libera o app no Gatekeeper; depois é só o passo 3. Sem Homebrew:

1. Baixe o `DeskWeb-<versão>.dmg` em [Releases](https://github.com/FernandoWahl/deskweb/releases), abra e arraste o **DeskWeb** para **Aplicativos**.
2. Na primeira vez o macOS avisa que não consegue verificar o app. O DeskWeb é assinado só localmente, sem conta paga da Apple e sem notarização. Feche o aviso, abra **Ajustes do Sistema › Privacidade e Segurança**, role até o fim e clique em **Abrir Mesmo Assim**. Isso vale uma vez por versão.
   Pelo Terminal, o mesmo efeito:
   ```zsh
   xattr -dr com.apple.quarantine /Applications/DeskWeb.app
   ```
3. O ícone aparece na barra de menu. Os ajustes ficam em **Ajustes…** (`⌃⌥⌘A`), e em **Sobre** você liga **Abrir ao iniciar sessão**.

Requer macOS 13 (Ventura) ou mais novo, em Mac com Apple Silicon ou Intel.

### No Windows

1. Baixe o `DeskWeb-<versão>-setup.exe` em [Releases](https://github.com/FernandoWahl/deskweb/releases) e abra. A instalação é só para o seu usuário e não pede administrador.
2. O instalador não tem assinatura digital, então o SmartScreen pode avisar: clique em **Mais informações › Executar assim mesmo**.
3. O ícone aparece na bandeja, perto do relógio (talvez dentro da setinha **^**). Os ajustes ficam em **Ajustes…** (`Ctrl+Alt+Win+A`), e em **Geral e Sobre** você liga **Abrir ao iniciar sessão**.

Requer Windows 11 de 64 bits e o Microsoft Edge WebView2 Runtime, que já vem com o Windows 11. O Windows 10 não é suportado.

Para remover, use **Configurações › Aplicativos** do Windows: o papel de parede de antes volta, e o desinstalador pergunta se apaga também os ajustes.

### Atualizações

O app consulta os releases deste repositório uma vez por dia. Quando há versão nova, o menu do ícone mostra **Atualização disponível**. Clique nele e em **Atualizar agora**: o app baixa a versão, confere a assinatura, instala e reabre, com os ajustes de antes. Quem instalou pelo Homebrew atualiza com `brew upgrade --cask deskweb`. Da 0.33.0 para trás, a troca ainda é à mão: baixe o arquivo novo pela página do release e instale por cima. A consulta automática pode ser desligada em **Ajustes › Geral e Sobre**.

## Atalhos

| Mac | Windows | O que faz |
|---|---|---|
| `⌃⌥⌘I` | `Ctrl+Alt+Win+I` | Liga e desliga o modo interação |
| `⌃⌥⌘A` | `Ctrl+Alt+Win+A` | Abre os Ajustes |
| `⌘R` (com o menu aberto) | **Recarregar páginas**, na bandeja | Recarrega todas as páginas |

## Para quem faz páginas

A página recebe tela, mesa, idioma, formatos e métricas do computador em `window.deskweb`, com o evento `deskweb:change` a cada mudança:

```js
addEventListener('deskweb:change', (e) => {
  console.log(e.detail.screen.index, e.detail.space.index, e.detail.format.locale)
})
```

Referência completa e parâmetros na URL: [docs/API.md](docs/API.md). Para escrever widgets, com exemplos e checklist: [docs/WIDGETS.md](docs/WIDGETS.md).

## Lab

O Lab é uma página de desenvolvimento para ver e testar qualquer papel de parede ou widget no navegador, sem gerar o app. Ele compila o `.wallpaper.vue` ou o `.widget.vue` na hora com o mesmo compilador do app e recarrega quando o arquivo é salvo.

```zsh
npm --prefix web run dev
open http://localhost:5173/lab.html
```

O app também roda o Lab sozinho: 4 cliques no ícone em Ajustes › Geral e Sobre liberam a seção **Desenvolvedor**, com **Manter o Lab ativo** e **Abrir o Lab** (que também aparece no menu da barra). A pasta do projeto vem do `scripts/build-app.sh`; o build do release (`--universal`) não leva nada disso.

A seção **Simulação** tem um Mac inventado completo: clima com previsão de 7 dias (ligue **Clima ao vivo** no céu), agenda, lembretes e caixa de entrada, mais **Tocando música** (os controles dos widgets tocam, pausam, avançam e pulam) e **Agentes de IA**.

Nos céus, o painel **Debug da Cena** controla a hora (com atalhos para aurora, dia, pôr do sol, noite, Natal, Réveillon e constelações conhecidas), a velocidade do tempo, o clima, a estação, o lugar, a lua, as datas comemorativas, as constelações, eclipses, chuvas de meteoros, superlua, a ISS e os eventos raros. A seção **Simulação** liga Mac sob carga, menos movimento, modo reunião e tela de bloqueio.

![Lab: Céu das montanhas no pôr do sol, com o painel de debug da cena ao lado](docs/images/lab-ceu.png)

**Comparar lado a lado** abre a mesma cena duas vezes: A segue o debug, e B troca o clima ou a hora. Os botões **Gravar 10 s** e **30 s** salvam um vídeo da cena.

![Lab comparando o Céu do mar: à esquerda o fim de tarde limpo, à direita a mesma hora com tempestade](docs/images/lab-comparar.png)

Na aba **Widgets**, você escolhe o tamanho em quadros, mexe nas opções do manifesto e vê o widget com dados falsos do Mac, por cima de um papel de parede ou de um fundo liso.

![Lab mostrando o widget Resumo do Mac em 2×2, com as opções de estilo ao lado](docs/images/lab-widget.png)

As URLs guardam o estado (por exemplo `lab.html?tab=wallpaper&wallpaper=ceu-mar&cmp=1&cmpWeather=storm`), então dá para mandar um link de uma cena exata. Atalhos: `H` esconde o painel, `[` e `]` trocam de item.

## Desenvolvimento

O app do Mac é Swift (AppKit e SwiftUI) com Swift Package Manager; o do Windows é Rust com Tauri ([desktop/README.md](desktop/README.md)); as páginas padrão são Vue 3 + Vite.

```zsh
swift test                    # testes do app do Mac
cargo test --workspace        # testes do app do Windows (rodam também no Mac)
npm --prefix web ci && npm --prefix web test   # testes das páginas
./scripts/build-app.sh        # gera build/DeskWeb.app
open build/DeskWeb.app
./scripts/build-desktop.sh    # gera o instalador do Windows em build/windows/
```

Precisa de Xcode (ou das Command Line Tools) e de Node.js; para o Windows, também de Rust, mingw-w64 e makensis. Detalhes, estrutura do código e como lançar uma versão: [docs/DESENVOLVIMENTO.md](docs/DESENVOLVIMENTO.md).

## Traduções

Cada idioma é um arquivo em [`locales/`](locales/README.md), com o texto em português como chave. O mesmo arquivo traduz o app e as páginas. Para um idioma novo, basta copiar `en.json`, traduzir e gerar o app: ele aparece sozinho no seletor.

## Apoie o projeto

O DeskWeb é gratuito e feito no meu tempo livre. Se ele é útil para você, considere [patrocinar pelo GitHub Sponsors](https://github.com/sponsors/FernandoWahl): ajuda a manter o projeto e a ter mais horas para novidades e correções. Obrigado!

## Contribuindo

Pull requests são bem-vindos. Veja o [CONTRIBUTING.md](CONTRIBUTING.md): **toda contribuição exige aceitar o [CLA](CLA.md)**, comentando no primeiro pull request a frase que o robô pede.

## Licença

[PolyForm Noncommercial 1.0.0](LICENSE.md). O uso não comercial é livre, e o uso comercial é exclusivo do autor.

Feito por [Fernando Wahl](https://github.com/FernandoWahl).
