# Plano de melhorias

> Só o que falta fazer, para o Mac e o Windows. Atualizado em 27/12/2026, com o DeskWeb na 0.35.0 (ainda não publicada). O que ficou pronto sai daqui: veja o [README](../README.md) e as notas de cada versão. Os tamanhos são estimativas, e a ordem pode mudar.

Tudo aqui vale para os dois sistemas, menos onde o item diz outra coisa. As decisões do app do Windows estão em [MULTIPLATAFORMA.md](MULTIPLATAFORMA.md).

## Antes de publicar a 0.35.0

- [ ] Completar o [MCP com telas e mesas](#mcp-com-telas-e-mesas).
- [ ] Testar no Mac: Identificar, perfil fixo por tela, "Nada", troca de mesa com widgets de verdade, os widgets de perfil ("Esta mesa" e as regras ao vivo), Mission Control e a régua da previsão.
- [ ] Testar num PC real com Windows 11: dois monitores, perfil e conteúdo por tela, widgets de perfil, Identificar, suspender e voltar, bateria, tela bloqueada, uso de CPU e uma versão anterior à 24H2.

## Ordem sugerida

| Ordem | Item | Tamanho | Por quê |
|---|---|---|---|
| 1 | [MCP com telas e mesas](#mcp-com-telas-e-mesas) | Pequeno | Sem ele, o agente pode pôr um widget que não aparece |
| 2 | [Miniatura da mesa em cada perfil](#telas-e-perfis) | Médio | Reconhecer o perfil pela imagem |
| 3 | [Trocar ao conectar um monitor](#regras-de-troca-de-perfil) | Médio | O monitor do escritório ativa o Trabalho |
| 4 | [Atalho de teclado para perfis](#telas-e-perfis) | Pequeno | Trocar sem abrir menu |
| 5 | [Copiar uma tela para outra](#telas-e-perfis) | Pequeno | Não remontar os widgets |
| 6 | [Exportar e importar um perfil](#telas-e-perfis) | Médio | Levar para outro computador |
| 7 | [Trocar por app aberto](#regras-de-troca-de-perfil) | Médio | Por último: pode trocar demais |

Os outros itens ainda não têm ordem.

## Agentes de IA

### MCP com telas e mesas

O MCP continua funcionando, mas não conhece o que a 0.35.0 trouxe para as telas.

- [ ] `get_desk` diz o que cada tela mostra: papel de parede, fotos e vídeos, site ou nada.
- [ ] `get_desk` lista as mesas com perfil próprio (só no Mac).
- [ ] `add_widget_to_screen` avisa quando o widget não vai aparecer: a tela mostra "Nada" ou a mesa à vista tem outro perfil.
- [ ] `activate_profile` avisa quais telas e mesas não trocam, por terem perfil fixo.
- [ ] Escolher a tela também pelo apelido, além do número e do id.

**Decidido:** sem ferramenta nova e sem quebrar quem já usa. **Para depois, se alguém pedir:** pôr um widget direto numa mesa e mudar pelo agente o perfil fixo, o apelido ou o que a tela mostra.

### Gasto dos agentes de IA

- [ ] Tokens e custo por dia, ao lado dos cards atuais.

**A conferir:** quais agentes informam o uso. Onde não houver dado, mostrar só o que é medido, sem estimar custo.

## Uso no dia a dia

### Telas e perfis

- [ ] Miniatura da mesa em cada perfil.
- [ ] Atalho de teclado para o próximo perfil ou um específico.
- [ ] Copiar uma tela para outra, com os widgets e as opções.
- [ ] Exportar e importar um perfil, com o "Compartilhar minha mesa" que saiu do menu junto com os [temas](#temas).
- [ ] Perfil por mesa no Windows. A janela atrás dos ícones aparece em todas as áreas de trabalho: testar mostrar e esconder janelas já carregadas quando a área muda.

### Regras de troca de perfil

- [ ] Por monitor conectado (ex.: o do escritório ativa o Trabalho).
- [ ] Por app aberto.
- [ ] Definir qual regra vence. Hoje o Wi-Fi vale acima do horário.

**Decidido:** as regras mudam só o perfil ativo. Telas e mesas com perfil fixo não trocam junto.

### Modo foco

- [ ] Um pomodoro que troca o perfil ou esconde widgets escolhidos e devolve tudo no fim, também se o app fechar no meio.

### Acertos pequenos

- [ ] Com a previsão de 7 dias aberta, o botão direito no lugar de um widget escondido ainda abre o menu dele.
- [ ] No Windows, a tela Parâmetros ainda diz "Painel do Mac".

## Para atrair mais gente

### Temas

- [ ] Refazer a tela e os temas. Enquanto isso, eles ficam fora do menu dos Ajustes e da apresentação, junto com Compartilhar minha mesa; o código continua. Para voltar: `hidden` em `SettingsView.swift`, `HIDDEN` em `panes.ts` e os trechos comentados nas duas apresentações.

### Vídeo curto da mesa

- [ ] Gravar 10 segundos pelo menu da mesa e salvar o arquivo.

**Ponto de partida:** o Lab já grava cenas (`web/src/lab/LabApp.vue`). Falta conferir como fazer o mesmo na janela do app em cada sistema.

### WinGet (só Windows)

- [ ] Esperar a aprovação do [primeiro envio](https://github.com/microsoft/winget-pkgs/pull/518312). Depois, pôr o comando de instalação nos READMEs.

## Papéis de parede

### Espaço

- [ ] A Terra com dia e noite reais, nuvens opcionais e a posição da ISS.

**Ponto de partida:** a órbita da ISS já é calculada (`web/src/sky/iss.ts`).

### Cidade brasileira ou litoral tropical

- [ ] Uma paisagem nova do Céu, com hora, tempo, estação e lua como as outras dez.

### Abstrato calmo

- [ ] Gradientes que seguem a hora do dia, com consumo mais baixo que o do Céu. Medir antes e depois.

## Widgets

### Registros no backup

- [ ] Incluir no backup o que Água, Café, Contador, Pausas, Remédios e Hábitos guardam. Hoje fica só no armazenamento da página (`localStorage`).

### Notícias por RSS

- [ ] Um ou mais endereços RSS ou Atom, com título, fonte e hora. Um clique abre no navegador.
- [ ] Tratar o conteúdo do feed como texto, nunca como HTML.

### Tarefas

- [ ] Começar por um arquivo Markdown local e depois avaliar Todoist e Microsoft To Do.

Cobre a falta do widget de lembretes no Windows. **A decidir:** só ler ou também marcar como feito.

### Home Assistant

- [ ] Uma conta com endereço e token, e widgets de luz, temperatura e câmera.
- [ ] Começar só com leitura. Ligar e desligar vem depois, só no modo interação.

**Ponto de partida:** Ajustes › Contas, em que o app faz a chamada e o widget nunca vê a chave.

## Pronto quando

Vale para cada item:

- funciona no Mac e no Windows, ou diz no manifesto e no README em qual funciona;
- tem teste para a regra nova;
- tem os textos em português, inglês e espanhol;
- respeita as pausas e o movimento reduzido de Ajustes › Energia;
- não manda dado da pessoa para fora sem ela ligar o recurso.
