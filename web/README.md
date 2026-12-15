# DeskWeb — templates da página padrão

Templates da página padrão do DeskWeb, em Vue 3 + TypeScript. Hoje há um: **Céu ao vivo**. O `../scripts/build-app.sh` roda `npm run build` e coloca o `dist/index.html` dentro do app (`Contents/Resources/templates/sky/index.html`). Os ajustes chegam por `window.deskweb.settings` (cidade, coordenadas, faixa de informações, tela e mesa) e são aplicados ao vivo.

Novo template: crie a pasta em `src/`, acrescente o caso em `PageTemplate` (`Sources/DeskWebCore/PageSettings.swift`) e em `TemplateFiles` (`Sources/DeskWeb/TemplateFiles.swift`), e copie o build no `build-app.sh`.

## A página: céu ao vivo

Paisagem com o céu do momento, feita a partir do design [Paisagem do céu](https://claude.ai/artifact/JHfoj4Cb2cw5ywB23VDb2R):

- **Céu:** o degradê segue a altura real do sol e passa aos poucos por noite, aurora, dia e pôr do sol.
- **Sol e lua:** seguem o caminho real do céu (altura e direção de verdade para o lugar e a data), com o nascente sempre à esquerda. A lua mostra a fase real, com a luz voltada para o sol; de dia aparece pálida quando está acima do horizonte.
- **Hora:** no canto superior esquerdo, com a data e a cidade.
- **Faixa inferior:** nascer e pôr do sol, fase e iluminação da lua e uma nota de contexto (hora dourada, próxima fase da lua etc.).

Os cálculos são locais e não usam rede ([astronomy-engine](https://github.com/cosinekitty/astronomy), MIT). A fonte Inter vai embutida (`@fontsource/inter`, OFL).

Localização pela URL (padrão: São Paulo):

```
web/dist/index.html?lat=-23.55&lon=-46.63&city=São Paulo
```

### Simular data, hora e velocidade

| Parâmetro | Exemplo | Efeito |
|---|---|---|
| `at` | `?at=2026-12-17T20:30` | Céu de uma data e hora (horário local). Sozinho, fica parado |
| `speed` | `?speed=600` | Segundos simulados por segundo real (600 = 1 s vira 10 min). Com `at`, parte dele; sem, parte de agora |

| `meteors` | `?meteors=often` | Estrela cadente, avião, bichos e eventos raros (baleia, caravana, raios...) a cada poucos segundos. Normal: estrela a cada 20–50 s e avião a cada 50–120 s, só com a noite fechada |
| `clock` / `date` / `place` | `?clock=0&place=0` | Esconde (`0`) a hora, a data ou a cidade no alto do Céu |
| `sunpath` | `?sunpath=0` | Esconde (`0`) ou mostra (`1`) o pontilhado do caminho do sol |
| `weather` | `?weather=storm&temp=23` | Força um clima: `clear`, `partly`, `cloudy`, `fog`, `drizzle`, `rain`, `showers`, `storm`, `snow`, `wind`, `heat`, `frost`, `rainbow`. `effects=0` deixa só o item Tempo |
| `season` | `?season=winter` | Força a estação (neve nos picos, folhas no outono, flores e vagalumes) |
| `template` | `?template=panel` | Painel do Mac em vez do Céu. Com `groups=cpu,memory`, `layout=column`, `clock=0`, `charts=0`, `alerts=0` |
| `demo` | `?demo` / `?demo=alert` | Dados de exemplo fora do app (no `npm run dev` já vêm). `alert` simula CPU alta, memória sob pressão e bateria fraca |
| `widgets` | `?widgets=demo&edit` | Camada de widgets de exemplo (Relógio e CPU) fora do app; `edit` já abre em modo de edição |

### Paisagem

`?landscape=` escolhe o rodapé (na URL vence o que está nos Ajustes): `mountains` (padrão), `hills` (colinas), `dunes` (dunas), `sea` (mar com ondas e reflexo do sol e da lua), `city` (janelas acesas à noite e aviões), `forest` (pinheiros), `lake` (montanhas refletidas na água), `field` (colinas com vagalumes à noite). Exemplo: `?landscape=sea&at=2026-12-10T18:40`.

Combinam com `lat`, `lon` e `city`. Em simulação, a linha da cidade mostra "simulação". Use pelo `npm run dev` (http://localhost:5173/?at=...): abrindo o `dist/index.html` direto, o macOS costuma descartar o `?...`.

Com o Modo Pouca Energia ligado (dado vindo do DeskWeb), as estrelas param de cintilar, as ondas, janelas e vagalumes congelam e não passam estrelas cadentes nem aviões. Com "reduzir movimento" no macOS, também.

| Pasta | O quê |
|---|---|
| `src/sky/astro.ts` | Sol e lua: altura, posição no arco, nascer e pôr, fase |
| `src/sky/scene.ts` | Paletas do design e a mistura pela altura do sol |
| `src/sky/geometry.ts` | Arco, sombra da lua, estrelas |
| `src/sky/clock.ts` | Hora real ou simulada (`at`, `speed`) |
| `src/sky/landscapes.ts` | Desenho das paisagens (silhuetas, ondas, cidade, floresta, vagalumes) |
| `src/sky/SkyLandscape.vue` | Paisagem na tela, com reflexo na água, janelas e vagalumes |
| `src/sky/meteors.ts` | Sorteio de estrelas cadentes e aviões |
| `src/sky/weather.ts` | Do tempo (código WMO, vento, temperatura) para o clima da cena |
| `src/sky/SkyWeather.vue` | Nuvens, arco-íris, chuva, neve, neblina, raios, vento, calor e geada |
| `src/sky/life.ts` | Estação, Réveillon, momentos do dia e o chão de cada camada |
| `src/sky/LandLife.vue` | Bichos e objetos na paisagem (cabana, moinho, ovelhas, caravana, farol, barco, baleia, faróis, cervo, coruja, patos, peixe, capim, flores) |
| `src/sky/SkyLife.vue` | No céu: águia, pássaros em V, fogos, borboletas, folhas |
| `src/sky/text.ts` | Rótulo do momento, nota de contexto, localização |
| `src/sky/SkyScene.vue` | A cena |
| `src/panel/panel.ts` | Painel do Mac: opções, histórico do último minuto, alertas |
| `src/panel/PanelScene.vue` / `PanelCard.vue` | O painel e cada cartão |
| `src/widgets/layout.ts` | Grade de widgets: caber, mover e redimensionar em quadros (as mesmas regras de `Widgets.swift`) |
| `src/widgets/WidgetLayer.vue` / `WidgetHost.vue` | A camada (grade e arrastar) e o Shadow DOM de cada widget |
| `src/widgets/registry.ts` + `builtin/` | Widgets que vêm com o app (Relógio, CPU) |

## Comandos

```bash
cd web
npm install
npm run dev      # navegador comum, com dados simulados (src/deskweb/mock.ts)
npm test         # Vitest
npm run build    # gera dist/index.html (um arquivo só)
```

## No DeskWeb

Vem dentro do app como página padrão (Ajustes › Página padrão › Céu ao vivo). Depois de mudar o código, rode `../scripts/build-app.sh` e reabra o app.

Para ver as mudanças no papel de parede enquanto desenvolve, aponte uma tela para `http://localhost:5173` (Ajustes › Telas e URLs) com o `npm run dev` rodando. Lá a ponte real existe, então a simulação de dados não liga.

O build sai num único `index.html`, com JS, CSS e fontes embutidos (`vite-plugin-singlefile`), porque o DeskWeb abre o arquivo por file://.

## Dados do DeskWeb

```ts
import { useDeskweb, formatRate } from './deskweb'

const { context, system, version } = useDeskweb()
// context.value?.screen.name, context.value?.space?.index, context.value?.settings.clock
// system.value.cpu?.usage, formatRate(system.value.network?.download)
```

- `context`, `system` e `version` são reativos e se atualizam com os eventos `deskweb:change` e `deskweb:system`.
- Fora do DeskWeb, `context` e `version` ficam `null` e `system` fica `{}`.
- Grupo de métricas desligado nos Ajustes não vem: sempre use `?.`.
- O único vínculo com o app é esse contrato: `window.deskweb`, os eventos e os parâmetros `deskweb_*`. Os tipos ficam copiados em `src/deskweb/types.ts`. Se o app mudar um campo, atualize aqui.
