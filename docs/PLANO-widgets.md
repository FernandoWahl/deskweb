# Plano: camada de widgets na página padrão (próxima versão)

> Ideia registrada em 2026-12-11. **Fase 1 implementada na 0.10.0** (2026-12-11).
>
> Decisões fechadas: quadros quadrados que encaixam na tela (altura dividida pelas linhas, automático ou escolhido; colunas que couberem; sobra vira espaço entre colunas), espaço para os ícones escolhido por tela (colunas × linhas, padrão 1 × 1) e opção de desligar os ícones da mesa (Finder); camada só na página padrão (Céu ao vivo e Painel do Mac; o Relógio clássico, que é HTML embutido, fica sem); isolamento por **Shadow DOM** (não iframe); widgets embutidos Relógio e CPU.

## A ideia

Uma camada por cima da página padrão (Céu ao vivo, Relógio clássico ou Painel do Mac). A tela é dividida em uma grade de quadros. Nela entram widgets feitos em Vue (`.vue`), e cada um ocupa quantos quadros eu escolher. Cada tela tem os seus widgets. Depois de criar um widget, eu o arrasto até o lugar e a posição fica salva. Telas maiores têm mais quadros.

## Como funcionaria

### 1. Grade

- O quadro tem tamanho fixo em pontos (por exemplo 120 pt, ajustável). Colunas = largura útil ÷ quadro; linhas = altura útil ÷ quadro. Assim uma tela maior ganha mais quadros sozinha, sem configurar nada.
- Margem nas bordas e uma área reservada no canto superior direito (ícones da mesa), que nenhum widget ocupa.
- Opção por tela: tamanho do quadro, espaçamento e "mostrar a grade" (só na edição).
- Se a tela mudar de tamanho, o widget que não couber é empurrado para dentro e, se ainda não couber, encolhido até o tamanho mínimo dele.

### 2. O widget

Uma pasta por widget em `~/Library/Application Support/DeskWeb/widgets/<id>/`:

```
relogio-mundial/
  widget.json   ← nome, descrição, tamanhos em quadros, opções, permissões
  Widget.vue    ← o componente
```

`widget.json` (exemplo):

```json
{
  "name": "Relógio mundial",
  "size": { "default": [2, 1], "min": [1, 1], "max": [4, 2] },
  "options": { "cidade": { "type": "string", "default": "Lisboa" } },
  "uses": ["system", "weather"],
  "network": false
}
```

O componente recebe por props:
- `size`: colunas, linhas, largura e altura em px;
- `options`: as opções da instância;
- `system`, `weather` e `screen`: os mesmos dados de `window.deskweb`.

Também pode usar `useDeskweb()`. Só Vue: sem `import` de pacotes npm, pelo menos na primeira versão.

### 3. Como o `.vue` roda

- **Compilar na hora** com `@vue/compiler-sfc`, que vem dentro do app. Não precisa de Node nem de build: salvou o arquivo, recarregou. O resultado fica em cache pelo hash do arquivo.
- **Carregar os arquivos:** a página padrão só tem acesso à pasta do template. Os widgets chegam por um esquema próprio, `deskweb-widget://<id>/…` (`WKURLSchemeHandler`), que só serve a pasta de widgets.
- **Isolamento (recomendado):** cada widget num `iframe` com `sandbox`.
  - Um widget que quebra ou trava não derruba a página nem os outros, e o CSS de um não vaza para o outro.
  - A página passa os dados ao widget por `postMessage`.
  - Custo: mais memória por widget. Alternativa mais leve: Shadow DOM e captura de erro, mas sem isolar travamentos.
- **Rede:** bloqueada por CSP, a menos que o `widget.json` declare `"network": true`. O app mostra isso ao adicionar o widget.

### 4. Arrastar e salvar a posição

- **Novo modo "Editar widgets"** (atalho próprio, e também nos Ajustes). Como no modo interação, a janela sobe acima dos ícones para receber o mouse.
  - A grade aparece.
  - O widget é arrastado com encaixe nos quadros e redimensionado pelo canto, respeitando o mínimo e o máximo.
  - Não pode haver sobreposição: a posição fica vermelha e o widget não é solto ali.
- **Ao soltar,** a página manda a nova disposição para o app. É um canal novo, da página para o app (`WKScriptMessageHandler`, `window.webkit.messageHandlers.deskweb`), pelo qual o app grava a disposição. Hoje a comunicação só vai do app para a página.
- **Para sair,** basta o mesmo atalho ou Esc.

### 5. O que é gravado (por tela, pelo UUID do monitor)

```json
{
  "grid": { "cell": 120, "gap": 12 },
  "widgets": [
    { "instance": "a1", "widget": "relogio-mundial", "x": 0, "y": 0, "w": 2, "h": 1, "options": { "cidade": "Lisboa" } }
  ]
}
```

Fica em `ScreenStore`, ao lado da URL da tela. O mesmo widget pode aparecer em várias telas, ou mais de uma vez na mesma, com opções diferentes.

### 6. Ajustes: novo item no menu "Widgets"

Fica abaixo de Página padrão, porque é uma camada dela.
- **Instalados:** lista dos widgets da pasta, com "Abrir pasta", "Recarregar" e o aviso de erro de compilação, se houver.
- **Por tela:** grade (tamanho do quadro, espaçamento), widgets colocados (opções, remover) e o botão "Editar posições nesta tela".
- **Adicionar a esta tela:** o widget entra na primeira posição livre, no tamanho padrão.
- **Liga e desliga a camada** sem perder a disposição.

## Fases

| Fase | Entrega |
|---|---|
| 1 | Grade e camada sobre a página padrão, com 2 ou 3 widgets embutidos (relógio, CPU, clima). Modo de edição com arrastar e redimensionar, e a disposição gravada por tela. Prova a grade e o canal página → app |
| 2 | Widgets do usuário em `.vue`: pasta, `widget.json`, compilação na página, esquema `deskweb-widget://`, iframe isolado, erros mostrados nos Ajustes |
| 3 | Opções por instância editáveis nos Ajustes, recarga automática ao salvar o arquivo (FSEvents), modelo de widget novo ("Criar widget…"), exportar e importar |

### Fase 2 feita (0.11.0) — como ficou

Desenho na página "Widgets" do canvas. Diferente do plano original:

- **Arquivo único `.widget.vue`** em vez de `.vue` + `widget.json`: a configuração (nome, descrição, ícone SF Symbol, tamanhos `[colunas, linhas]` padrão/mín/máx, `options`, `network`) fica num bloco `<widget>` em JSON dentro do próprio arquivo.
- **Compilação no app**, não na página: `web/src/compiler` (o compilador oficial do Vue) vira `widget-compiler.js`, que o app roda no JavaScriptCore. A página recebe o JS e o CSS prontos em `widgets.definitions` e só avalia (`new Function('Vue', code)`). A página não cresceu e os Ajustes mostram o erro com a linha.
- **Shadow DOM** (decisão da fase 1), sem iframe nem esquema próprio. Só imports de `'vue'`, só JavaScript (TS, `src` e `lang` são recusados).
- Fases 2 e 3 do plano saíram juntas: pasta `~/Library/Application Support/DeskWeb/widgets` vigiada com FSEvents (salvou, atualizou), Novo widget a partir de 4 modelos (Em branco, Contador de dias, Métrica do Mac, Clima), Importar (botão ou arrastar, com prévia e aviso de rede), Exportar, Editar no app padrão, Mostrar no Finder, Apagar (vai para o Lixo e sai das telas, com aviso), exemplo "Contador de dias" com Duplicar, e "Opções…" por instância gerado de `options` (text, number, toggle, choice, date, color).
- Decisões: extensão `.widget.vue`; apagar tira das telas com aviso; `network: true` só gera aviso ao importar (não bloqueia a rede).

## Riscos

- **Desempenho:** muitos iframes e animações no papel de parede consomem CPU e memória. Mitigação: pausar quando a mesa estiver coberta (já está nas pendências), limitar a quantidade e medir.
- **Compilador do Vue dentro do app:** aumenta o tamanho do `index.html` em algumas centenas de KB.
- **TypeScript dentro do `.vue`:** precisa de um passo a mais para remover os tipos (o compilador do Vue não faz isso sozinho). Pode ficar para depois.
- **Segurança:** é código meu rodando dentro do app. O isolamento em iframe e o bloqueio de rede reduzem o estrago de um widget baixado de terceiros.
- **Cliques:** no nível do papel de parede a janela não recebe cliques. Por isso a edição só funciona no modo de edição e, no dia a dia, o widget não é clicável (como hoje).

## Decisões em aberto

1. Grade por tamanho fixo de quadro (recomendado) ou por número de colunas escolhido por tela?
2. A camada vale só para a página padrão (como na ideia) ou também para telas com URL própria?
3. Isolamento por iframe (recomendado) ou Shadow DOM, que é mais leve?
4. `.vue` só com JavaScript na fase 2, e TypeScript depois?
5. Os widgets embutidos da fase 1 viram exemplos editáveis na pasta?
