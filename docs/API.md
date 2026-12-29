# API para páginas e widgets

O que uma página aberta no DeskWeb recebe do app, e como escrever widgets. Visão geral no [README](../README.md).


## Parâmetros na URL (no carregamento)
| Parâmetro | Exemplo | Significado |
|---|---|---|
| `deskweb_screen` | `FB1E424F-…` | UUID estável do monitor |
| `deskweb_screen_name` | `DELL P2419H` | Nome do monitor |
| `deskweb_screen_index` | `2` | Ordem da tela (1 = principal) |
| `deskweb_space` | `3` | "Mesa N" do Mission Control (ausente em app de tela cheia) |
| `deskweb_space_id` | `42` | Id interno do Space |
| `deskweb_space_count` | `6` | Total de mesas da tela |
| `deskweb_reduced_motion` | `0` / `1` | Movimento reduzido pedido em Ajustes › Energia (sempre ou só na bateria) |
| `deskweb_opacity` | `0.85` | Opacidade da janela (0.2 a 1) |
| `deskweb_widget_opacity` | `0.8` | Opacidade só dos widgets da página padrão (0.2 a 1) |
| `deskweb_clock` / `_seconds` / `_date` / `_context` | `1` / `0` | Relógio clássico |
| `deskweb_template` | `sky` | Template da página padrão (`sky`, `classic` ou `panel`) |
| `deskweb_city` / `_lat` / `_lon` | `Curitiba` / `-25.4191` / `-49.2655` | Céu: cidade e coordenadas |
| `deskweb_info` / `_info_bottom` / `_sky_context` | `1` / `90` / `0` | Céu: faixa de informações, distância da borda (pt), tela e mesa |
| `deskweb_sky_clock` / `_sky_date` / `_sky_place` | `1` / `1` / `1` | Céu: hora, data e cidade no alto |
| `deskweb_landscape` | `mountains` | Céu: paisagem (`mountains`, `hills`, `dunes`, `sea`, `city`, `forest`, `lake`, `field`) |
| `deskweb_sun_path` | `1` | Céu: pontilhado do caminho do sol |
| `deskweb_weather` / `_weather_effects` / `_weather_info` | `0` / `1` / `1` | Céu: clima ao vivo (Open-Meteo, buscado pelo app a cada 15 min), efeitos na cena, item Tempo na faixa. O tempo chega só no JavaScript, em `window.deskweb.weather` |
| `deskweb_panel_groups` | `cpu,memory,network` | Painel do Mac: cartões exibidos (grupos do Monitoramento) |
| `deskweb_panel_layout` / `_panel_clock` / `_panel_charts` / `_panel_alerts` | `grid` / `1` / `1` / `1` | Painel: disposição (`grid` ou `column`), relógio e data, gráficos do último minuto, alertas |

## Widgets (0.10.0)
Na página padrão (Céu ao vivo ou Painel do Mac) há uma camada de widgets por tela, dividida em quadros quase quadrados que ocupam a área útil inteira, com o mesmo espaço (12 pt) entre linhas e entre colunas: a altura útil é dividida pelas linhas (automático, com quadros entre o mínimo e o máximo escolhidos em Ajustes › Widgets, padrão 80 a 112 pt, ou de 3 a 12) e a largura pelas colunas que deixam o quadro mais perto de quadrado; telas maiores têm mais quadros. Em `grid`, `cell` é a altura do quadro e `cellWidth`, a largura (0.28). No canto superior direito fica um espaço para os ícones da mesa, escolhido por tela (0 a 4 colunas × 1 linha até a altura toda; padrão 1 × 1). Em Ajustes › Widgets há também "Mostrar os ícones na mesa", que muda o `CreateDesktop` do Finder e o reinicia; desligado, nada fica reservado. Widgets se adicionam em **Ajustes › Widgets** ou no próprio modo **Editar widgets** (barra de menu ou Ajustes): nele dá para arrastar, mudar o tamanho, abrir as opções (engrenagem), remover (×, com segundo clique para confirmar) e adicionar (o widget novo já abre as opções), e levar um widget para outra tela, arrastando para além da borda ou com **Mover para** no botão direito (ele entra no perfil que vale naquela tela, com o tamanho e as opções) (0.35); ao soltar, a página manda a disposição ao app (`window.webkit.messageHandlers.deskweb`, aceito só da página padrão), que grava por tela. A camada chega à página em `window.deskweb.widgets` (`grid`, `items`, `editing` e `incoming`, onde cai um widget arrastado de outra tela). Todos os widgets são arquivos `.widget.vue`; o Relógio e a CPU, que vinham dentro do app até a 0.15, estão na galeria (quem usava ganha os arquivos ao atualizar, com a mesma posição).

## Widgets próprios (`.widget.vue`, 0.11.0)
Um widget é um arquivo só: componente Vue 3 (`<script setup>` em JavaScript, `<template>`, `<style>`) mais um bloco `<widget>` com a configuração em JSON:
```html
<widget>
{ "name": "Contador de dias", "description": "...", "icon": "calendar",
  "size": { "default": [2, 1], "min": [2, 1], "max": [4, 2] },
  "options": { "titulo": { "type": "text", "label": "Título", "default": "Férias" } },
  "network": false }
</widget>
```
- Props: `size` (`cols`, `rows`, `width`, `height`), `options` (o escolhido em "Opções…"), `system` (Monitoramento) e `context` (tela, ajustes, clima). Tipos de opção: `text`, `number` (`min`, `max`, `step`), `toggle`, `choice` (`choices`), `date` (`AAAA-MM-DD`), `color` (`#rrggbb`).
- Só imports de `'vue'`; TypeScript, `src` e `lang` não são aceitos. O CSS fica no Shadow DOM do widget; a classe `.card` (fundo de vidro) já vem pronta.
- Ficam em `~/Library/Application Support/DeskWeb/widgets`. Ajustes › Galeria de widgets: Novo widget (modelos em `web/widget-templates`), Importar (ou arrastar o arquivo), Abrir pasta, Recarregar; por widget: Editar no app padrão, Mostrar no Finder, Exportar, Apagar (vai para o Lixo e sai das telas). O "Contador de dias" continua como modelo em Novo widget. Salvar o arquivo atualiza as telas sozinho (FSEvents).
- Guia completo dentro do app: **Ajustes › Guia de widgets** (formato, opções, todos os campos de `system` e `context`, estilo, regras e erros comuns, com exemplos para copiar).
- O app compila com `widget-compiler.js` (gerado de `web/src/compiler`, roda no JavaScriptCore) e manda à página o código pronto em `widgets.definitions`; erros aparecem nos Ajustes e no lugar do widget, com a linha.

A query e o `#fragmento` originais são preservados; `deskweb_*` antigos são substituídos.
O Space na URL é o do momento do carregamento: a página **não** recarrega ao trocar de Space.

## Idioma e formatos (0.12.0)
**Ajustes › Idioma e formatos** (no pé da barra lateral): idioma do app (igual ao sistema ou um dos instalados: Português, English, Español), região, estilo da data (automática, curta, média, longa, ISO 8601), hora (igual ao sistema, 24 h, 12 h), temperatura (°C/°F; o vento acompanha em km/h ou mph) e primeiro dia da semana.
- Tudo muda na hora ao salvar, sem reabrir: Ajustes, menu da barra, páginas padrão e widgets. O idioma também vai no `AppleLanguages` do próprio app, para os textos do macOS (painéis de arquivo) na próxima abertura.
- JS: `window.deskweb.format` = `{ locale, language, hourCycle, temperatureUnit, windUnit, dateStyle, firstWeekday }`.
- URL: `deskweb_locale`, `deskweb_lang`, `deskweb_hour` (24/12), `deskweb_temp` (c/f), `deskweb_date_style`, `deskweb_week_start`.
- Widgets: a prop `format` traz `format.time(d)`, `format.date(d)`, `format.temperature(°C)` (já converte), `format.wind(km/h)` e `format.number(n)`.
- **Traduções: um arquivo por idioma em [`locales/`](../locales/README.md)** (`en.json`, `es.json`), com o texto em português como chave. O mesmo arquivo serve o app e as páginas. Idioma novo = arquivo novo; o seletor o mostra sozinho. `./scripts/check-strings.sh` lista o que falta traduzir.
- No código: `String(localized: "…", bundle: .ui)` em Swift (o `Text("…")` do SwiftUI segue sozinho) e `t('…')` nas páginas.

## Galeria de widgets (0.14.0)
**Ajustes › Galeria de widgets**: widgets prontos da pasta [`gallery/`](../gallery/README.md) do repositório, lidos pelo `index.json` (uma vez por dia junto com a busca de atualização, e ao abrir a galeria). Instalar grava o `.widget.vue` na pasta de widgets; o app guarda a versão e o SHA-256 em `galleryInstalls` (UserDefaults) para avisar de versão nova e de arquivo editado. Atualizar sobrescreve o mesmo arquivo: as telas mantêm o widget, o lugar e as opções. A última lista fica em `~/Library/Application Support/DeskWeb/gallery-index.json`, para abrir sem rede.

## Perfis (0.13.0)
**Ajustes › Perfis** (no pé da barra lateral) e o submenu **Perfil** da barra de menu. Um perfil guarda a página padrão e os ajustes dela, os widgets de cada tela e as URLs (padrão e por tela). Idioma, Energia, Monitoramento e os arquivos `.widget.vue` valem para todos.
- Trocar de perfil muda as telas na hora (`deskweb:change` com os ajustes novos; a página recarrega se a URL ou o template mudar).
- Página padrão, Widgets e Telas mostram qual perfil estão editando e permitem editar outro sem ativá-lo.
- Na atualização, a configuração anterior vira o perfil **Padrão** (não pode ser apagado). As chaves antigas (`defaultURL`, `pageSettings`, `widgets`, `screens`) ficam intactas, como cópia para voltar a uma versão sem perfis.
- Gravação: `profiles` (lista), `activeProfile`, e os globais `formats` e `energy`, no `UserDefaults` do app.
- Gravação da troca automática: `profileSchedule` (`enabled`, `wifiRules`, `rules`, `fallbackProfile`, `holidayCalendar`) e, em cada perfil, `meeting` (`action`, `targetProfile`, `calendars`).

### Trocar o perfil sozinho (0.25.0)
Em **Ajustes › Perfis**, um único interruptor liga as regras. A decisão é feita assim, de cima para baixo:
1. **Troca manual** (menu, Ajustes, atalho ou MCP): vale até o trecho mudar, ou seja, até você trocar de rede com regra ou uma regra de horário começar ou terminar. O menu ganha **Voltar à troca automática**.
2. **Wi-Fi**: "conectado à rede X → perfil Y". Vale acima das regras de horário. Se duas regras citam a mesma rede, vale a primeira da lista. O macOS só informa o nome da rede (`CoreWLAN`) a apps com permissão de **Localização**. O DeskWeb pede essa permissão só quando existe regra de Wi-Fi; a posição em si só é usada com "Usar a localização do Mac" ligado (Ajustes › Papéis de parede).
3. **Horário**: dias da semana e faixa de horas (pode passar da meia-noite; conta a partir do dia em que começa). Na sobreposição vale a regra mais curta e, no empate, a de cima. A regra que perde mostra um aviso. **Pular feriados** usa um calendário de feriados assinado no app Calendário.
4. **Fora das regras**: o perfil escolhido (Padrão no início).

Depois, vale o **Durante reuniões** do perfil escolhido. Conta como reunião um evento com hora marcada, não "livre" (`availability`) e de um dos calendários escolhidos (vazio = todos). Reuniões com até 1 min de intervalo contam como uma só.
- **Menos movimento**: as páginas recebem `calm: true` no contexto. Os Céus acalmam o vento e tiram raios, rajadas, estrelas cadentes e o OVNI.
- **Trocar de perfil**: vai para o perfil escolhido e volta sozinho no fim. O "Durante reuniões" do destino não vale. Se o destino for apagado, a ação volta para "Nada muda". Uma troca manual no meio da reunião vale até o trecho mudar, e o app não volta para o perfil de antes.
- **Pausar o papel de parede**: a Energia pausa com o motivo "Pausado: em reunião".

O relógio confere a cada 30 s, além de reagir quando a agenda ou a rede mudam. A agenda é lida para reuniões e feriados mesmo com **Monitoramento › Calendários** desligado, mas só vai para a página quando ele está ligado. O menu mostra o motivo: "Perfil: Foco · por regra até 15:00", "· no Wi-Fi …" ou "· reunião até 10:30".

## Energia (0.13.0)
**Ajustes › Energia** (no pé da barra lateral) decide quando pausar as páginas e quanto movimento elas têm. Cada regra pode ser desligada:
- Pausar quando a mesa estiver coberta (por tela, pela oclusão da janela), na bateria (nunca, abaixo de 20% ou sempre), no Modo de Pouca Energia e com o Mac quente (`thermalState` sério ou crítico). Tela bloqueada, protetor de tela e monitor apagado pausam sempre; o modo interação nunca pausa.
- Pausar = a janela mostra a última imagem da página e esconde o `WKWebView`: o WebKit trata a página como oculta (`document.hidden`, `visibilitychange`), para `requestAnimationFrame` e animações, segura os timers e suspende vídeo e áudio. Isso vale para qualquer página, inclusive por URL. Retomar é na hora; pausar espera 2 s para não piscar.
- Menu da barra: o motivo da pausa, **Retomar agora** (ignora o motivo até ele mudar) e **Pausar agora**. Ponto laranja no ícone enquanto pausado.
- Movimento: completo ou reduzido, e um valor separado para a bateria. Reduzido liga nas páginas padrão as mesmas regras do "Reduzir movimento" do macOS (classe `deskweb-reduce-motion` no `<html>`). Páginas por URL recebem `window.deskweb.reducedMotion` e `deskweb_reduced_motion`.

## Agentes de IA, cards e MCP (0.15.0)
**Ajustes › Agentes** e **Ajustes › MCP** ligam a mesma conexão local: um servidor HTTP só em `127.0.0.1` (porta 47823, editável), com token obrigatório. Desligada (o padrão), nada escuta na rede. Toda rota, menos `GET /v1/health`, exige `Authorization: Bearer <token>` (ou `X-DeskWeb-Token`). Pedidos com `Origin` (vindos de um navegador) e com `Host` de fora do Mac são recusados.

O token fica nos ajustes do app (chave `agents` do `UserDefaults`) e, para os hooks, no arquivo `~/Library/Application Support/DeskWeb/connection` (permissão 600), ao lado do script `deskweb-hook`.

### Sessões de agentes
- `POST /v1/agents/events?source=claude` — o JSON que o hook do Claude Code recebe, sem mudar nada. `SessionStart` = parada, `UserPromptSubmit` e `PreToolUse` = trabalhando (com o pedido ou a ferramenta), `Notification` = esperando você, `Stop` = terminou, `SessionEnd` tira da lista. Desde a 0.35.1, `SubagentStart` e `SubagentStop` contam os subagentes, e `TaskCreated`, `TaskCompleted` e as ferramentas `TodoWrite` e `TaskUpdate` dão o andamento da lista de tarefas. Quem conectou antes precisa clicar em **Atualizar**.
- `POST /v1/agents/events?source=codex` — o JSON do `notify` do Codex (`agent-turn-complete`) = terminou.
- `POST /v1/agents/events?source=cursor&event=<evento>` — o JSON dos hooks do Cursor (editor e `cursor-agent`). `sessionStart` = parada, `beforeSubmitPrompt`, `preToolUse` e `beforeShellExecution` = trabalhando, `stop` = terminou (ou erro, com `status: "error"`), `sessionEnd` tira da lista. A conversa vem de `conversation_id`; a pasta, de `workspace_roots`.
- `POST /v1/agents/events?source=agy&event=<evento>` — o JSON dos hooks do Antigravity (`agy`). O nome do evento vem na query, porque o JSON pode não trazer: `PreInvocation` e `PreToolUse` = trabalhando, `Stop` = terminou. A conversa vem de `conversation_id` (ou `conversationId`); sem ela, todas as sessões do agy viram uma só.
- `POST /v1/agents/events?source=gemini` (0.35.1) — o JSON dos hooks do Gemini CLI. `SessionStart` = parada, `BeforeAgent` e `BeforeTool` = trabalhando, `Notification` = esperando você, `AfterAgent` = terminou, `SessionEnd` tira da lista.
- `POST /v1/agents/events?source=copilot` (0.35.1) — o JSON dos hooks do Copilot CLI, com os nomes de evento do Claude Code. `Notification` só conta como espera em `permission_prompt` e `elicitation_dialog`; `ErrorOccurred` = erro, se não der para recuperar.
- O script `deskweb-hook` manda a pasta onde o agente roda no cabeçalho `X-DeskWeb-Cwd`, usado quando o JSON não traz a pasta, e o id do app em que ele roda (`__CFBundleIdentifier`: iTerm, Terminal, VS Code...) em `X-DeskWeb-App`. A sessão guarda esse id em `app`, e o widget Agentes usa para trazer o app para a frente num clique. No iTerm vai também a sessão (`ITERM_SESSION_ID`, em `X-DeskWeb-Terminal`): o clique abre a aba certa (0.35.1).
- `POST /v1/agents/events` (sem `source`) — formato próprio, para qualquer agente: `{"source":"cursor","session":"abc","project":"loja","state":"working","detail":"Rodando testes"}`. `state`: `working`, `waiting`, `done`, `error`, `idle` ou `end`.
- `GET /v1/agents` — as sessões. Terminadas, paradas ou com erro somem depois do tempo escolhido nos Ajustes (30 min); qualquer uma some após 12 h sem evento.
- **Conectar**, em Ajustes › Agentes, acrescenta ao `~/.claude/settings.json` um hook por evento que chama `deskweb-hook` (backup em `settings.json.deskweb-backup`; instalar de novo não duplica; **Remover** tira só os do DeskWeb). No Codex, **Conectar** acrescenta `notify = ["…/deskweb-hook", "codex"]` ao `~/.codex/config.toml`, sem mexer se já houver um `notify` de outro programa. Os botões do **Cursor** e do **Antigravity** acrescentam um hook por evento ao `~/.cursor/hooks.json` e o grupo `deskweb` ao `~/.gemini/config/hooks.json` (backup ao lado; **Remover** tira só os do DeskWeb). O script devolve a esses dois a resposta neutra que eles leem na saída (`{}`, `{"continue":true}` ou `{"decision":""}`), e nunca bloqueia nada. O **Gemini CLI** ganha um hook por evento no `~/.gemini/settings.json`; o **Copilot CLI** e o **OpenCode**, um arquivo só do DeskWeb (`~/.copilot/hooks/deskweb.json` e o plugin `~/.config/opencode/plugins/deskweb.js`), que **Remover** apaga.
- O menu **…** de cada sessão dá apelido, fixa ou silencia o projeto (a pasta e o que está dentro dela) e silencia só a sessão, até ela terminar. O que está silenciado sai dos widgets e fica em **Silenciados**, nos Ajustes.

### Cards (avisos na mesa)
```zsh
curl -s http://127.0.0.1:47823/v1/cards \
  -H "Authorization: Bearer $DESKWEB_TOKEN" \
  -d '{"id":"backup","title":"Backup atrasado","text":"Último há 3 dias","level":"warning","source":"backup.sh","ttl":3600}'
```
- `title` é obrigatório (até 120 caracteres); `text`, `source`, `icon` (SF Symbol), `url` e `id` são opcionais. O mesmo `id` atualiza o card. `url` (0.29) é o link aberto ao clicar no título do card, só com `https:`, `http:`, `mailto:` e outros esquemas seguros; também vale no `post_card` do MCP.
- `progress` (0.35.1), de 0 a 100, mostra uma barra de andamento. `buttons` (0.35.1), até 4 textos de até 40 caracteres, vira botões no card (clicáveis no modo interação); o clique aparece em `answer`, no `GET /v1/cards`, e o card respondido some em 10 minutos. Como o texto, valem até a próxima atualização do card, que também limpa a resposta.
- `level`: `info`, `ok`, `warning` ou `error` (também aceita `alerta` e `erro`). `ttl` em segundos; sem `ttl`, fica até ser tirado.
- `GET /v1/cards`, `DELETE /v1/cards/<id>`, `DELETE /v1/cards` (todos). No máximo 50 cards; os mais antigos saem.

### ntfy
Mensagens do [ntfy](https://ntfy.sh) também viram cards, de dois jeitos:

**Assinando tópicos** (não precisa da conexão local): em Ajustes › Contas, adicione uma conta do **ntfy** com o endereço (`https://ntfy.sh`, o seu servidor ou um ntfy na sua rede, como `http://localhost:8080`), a chave se o servidor pedir login (token `tk_…` ou `usuário:senha`), os **tópicos** separados por vírgula e o **tempo na mesa** de cada card. O app abre uma conexão por conta (`GET /<tópicos>/json`) e, quando ela cai, reconecta pedindo o que perdeu.

**Publicando direto no DeskWeb**, no formato do ntfy, sem servidor ntfy nenhum:
```zsh
curl -s http://127.0.0.1:47823/v1/ntfy/backup \
  -H "Authorization: Bearer $DESKWEB_TOKEN" \
  -H "Title: Backup atrasado" -H "Priority: high" -H "Tags: warning" \
  -d "Último há 3 dias"
```
- `POST` ou `PUT /v1/ntfy/<tópico>`: o corpo é o texto; `Title`/`X-Title`/`t`, `Priority`/`X-Priority`/`p`, `Tags`/`X-Tags`/`ta`, `Click`/`X-Click` e `Message`/`X-Message`/`m` vêm nos cabeçalhos ou na query. `POST /v1/ntfy` aceita o JSON do ntfy (`{"topic", "message", "title", "tags", "priority", "click"}`).
- O token também vale como senha de Basic (`curl -u :$DESKWEB_TOKEN`), para clientes do ntfy que só mandam usuário e senha.
- Extra do DeskWeb: `X-DeskWeb-TTL` ou `?ttl=` em segundos; sem ele, o card fica até ser tirado.

Nos dois casos: o título é o `title` (sem ele, o tópico), o texto é a mensagem, o `click` vira o link do card e a origem é `ntfy · <tópico>`. O nível vem das tags (`white_check_mark`, `tada`, `ok` → ok; `warning`, `exclamation` → alerta; `rotating_light`, `x`, `fire`, `error` → erro) ou, sem elas, da prioridade (5 → erro, 4 → alerta, o resto → info).

### MCP
`POST /mcp` fala MCP (Streamable HTTP, respostas em JSON). No Claude Code:
```zsh
claude mcp add --transport http --scope user deskweb http://127.0.0.1:47823/mcp --header "Authorization: Bearer <token>"
```
(o botão **Copiar comando** dos Ajustes já põe o token). Ferramentas, cada grupo liberado em Ajustes › MCP:
- sempre: `get_desk` (telas, com o nome ou apelido, o perfil que vale em cada uma e o que ela mostra em `shows`: `wallpaper`, `media`, `site` ou `none`; no Mac, `desks` traz as mesas com perfil próprio; perfis, widgets da biblioteca e de cada tela, sessões e cards);
- cards (ligado): `post_card` (com `progress` e `buttons`), `remove_card`, `wait_for_answer` (espera até 50 s pelo clique num botão do card; sem resposta, devolve `answered: false` e pode ser chamada de novo);
- widgets (ligado): `get_widget_guide` (este guia de widgets), `read_widget`, `save_widget` (grava e compila; devolve o erro com a linha), `add_widget_to_screen` (com opções), `remove_widget_from_screen`, `update_widget_on_screen` (opções, posição e tamanho), `delete_widget` (manda o arquivo para o Lixo e tira o widget de todas as telas e perfis) e `take_screenshot` (foto do que o DeskWeb mostra numa tela, ou de um widget; nunca das suas janelas nem de uma tela com URL própria);
- telas (desligado): `set_screen_url`, `activate_profile`;
- sempre: `create_backup` faz um backup agora, sem as contas, na pasta informada em `folder` (só para esse backup) ou, sem ela, na escolhida em Ajustes › Backup › Automático. Sem nenhuma das duas, o erro pede ao agente que pergunte a pasta a você. Esses arquivos (`DeskWeb mcp …`) não entram na quantidade a guardar nem são apagados pelo app.

A tela pode ser dita pelo id, pelo número (1 = principal) ou pelo nome que aparece em `get_desk`. `add_widget_to_screen` devolve `warning` quando o widget não vai aparecer (a tela mostra um site ou nada, ou a mesa à vista tem outro perfil), e `activate_profile`, quando há telas ou mesas com perfil fixo, que não trocam.

Cada mudança feita por um agente gera um card de aviso que dura 10 minutos.

### Para a página
`window.deskweb.agents` e `window.deskweb.inbox`, atualizados no `deskweb:change` (vazios com a conexão desligada). Widgets recebem os mesmos em `props.context`. Na galeria: **Agentes**, **Agentes: resumo**, **Agentes: esperando você**, **Agente em foco**, **Agentes: por projeto** e **Avisos na mesa** (não lê e-mail: mostra os cards).

## Monitoramento do Mac (por grupo)
Grupos ligados/desligados em **Ajustes › Monitoramento** (intervalo de 1 a 30 s): `cpu`, `memory`, `network`, `disk`, `power`, `gpu`, `system`, `activity`, `docker`.
- URL: `deskweb_<grupo>_<campo>` com o valor do carregamento (ex.: `deskweb_cpu_usage`, `deskweb_network_wifi_rssi`); listas viram `a,b,c`, booleanos `1/0`; listas de objetos (volumes) só no JS.
- JS: `window.deskweb.system.<grupo>` e o evento `deskweb:system` a cada intervalo.
- A lista completa de campos está em **Ajustes › Parâmetros**, gerada de `ParamCatalog` (um teste garante que bate com a URL real).
- Só APIs públicas e sem permissões. Ainda não: Bluetooth e nome da rede Wi-Fi (exigem permissão). Agenda e Lembretes ficam à parte, em `calendar` e `reminders` (abaixo).
- `docker`: lido pelo socket da API do Docker Engine (Docker Desktop, OrbStack, Colima, Rancher Desktop, Podman ou `DOCKER_HOST=unix://…`), só leitura e fora da thread principal. Containers e uso a cada 5 s, no mínimo; espaço em disco (`storage`, `volumes`) a cada 5 min. Com o Docker parado vem `available: false` e os números zerados. `cpu` segue o `docker stats` (100 = um núcleo). A lista `containers` só existe no JS.
- `build/DeskWeb.app/Contents/MacOS/DeskWeb --dump-metrics` imprime uma leitura em JSON.

## JavaScript (ao vivo)
```js
window.deskweb
// { version, platform: 'macos' | 'windows', interactive, screen: { id, name, index },
//   space: { index, id, count, fullscreen },
//   settings: { opacity, clock, seconds, date, context },
//   format: { locale, language, hourCycle, temperatureUnit, windUnit, dateStyle, firstWeekday },
//   reducedMotion: false,
//   calm: false,           // em reunião, com o perfil pedindo "Menos movimento"
//   agents: [{ id, source, project, folder, state, detail, since, updated, app, pinned, subagents, tasks: { done, total } }],
//   inbox: [{ id, title, text, level, source, created, updated, expires, progress, buttons, answer }],
//   calendar: { access, events: [{ id, title, start, end, allDay, busy, calendar, color, location }] },
//   reminders: { access, items: [{ id, title, due, dueTime, priority, list, color }] },
//   system: { cpu, memory, network, disk, power, gpu, system, activity, docker } }

addEventListener('deskweb:change', (e) => {
  console.log(e.detail.space.index, e.detail.settings) // troca de mesa, modo interação ou ajuste salvo
})
```
`window.deskweb` existe antes de qualquer script da página.

`window.deskweb.fetch(conta, caminho, init)` (só na página padrão) chama GitHub, GitLab, Kanbanize, openGym ou openNutrition com a chave de uma conta de Ajustes › Contas e devolve um `Response`. A chave nunca chega à página. Detalhes em [WIDGETS.md](WIDGETS.md#contas-deskwebfetch).

`calendar` e `reminders` vêm dos apps Calendário e Lembretes do Mac, só com Ajustes › Monitoramento › Agenda e lembretes ligado (o macOS pede permissão uma vez). No Windows, `calendar` vem dos endereços `.ics` de Monitoramento › Agenda, e `reminders` é sempre `null`. São dados pessoais: só a página padrão, onde ficam os widgets, recebe; páginas por URL recebem `null`. `access` é `off`, `pending`, `denied` ou `granted`; as listas só vêm com `granted`.

O Space vem de `CGSCopyManagedDisplaySpaces` (API privada, a mesma do yabai; o perfil por mesa usa outras dela para prender a janela do DeskWeb a uma mesa). Se uma versão do macOS quebrar essa API, `space` passa a vir vazio e o resto continua funcionando.

## URLs aceitas
`https://site.com`, `site.com` (vira https), `localhost:5173` / IP / `*.local` (vira http), `~/pasta/pagina.html`, `file:///...`. No Windows, também `C:\pasta\pagina.html`.
