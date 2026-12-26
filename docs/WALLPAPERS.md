# Guia de papéis de parede animados (`.wallpaper.vue`)

Um papel de parede do DeskWeb é um **componente Vue 3 em arquivo único** com extensão `.wallpaper.vue`. Ele reúne:

1. Um bloco `<wallpaper>` em JSON (metadados, capacidades e opções exibidas nos Ajustes);
2. Um bloco `<script setup>` em JavaScript;
3. Um bloco `<template>` em HTML/SVG;
4. Um bloco `<style scoped>` opcional em CSS.

Os papéis de parede instalados ficam em:

```
~/Library/Application Support/DeskWeb/wallpapers/       (Mac)
%APPDATA%\app.deskweb.desktop\papeis-de-parede\         (Windows)
```

O formato do arquivo é o mesmo nos dois sistemas.

Sempre que você cria ou edita um `.wallpaper.vue` nessa pasta, o DeskWeb recompila automaticamente e atualiza a tela ao vivo (sem precisar reiniciar o app).

> Veja também os modelos prontos em [`web/wallpaper-templates/`](../web/wallpaper-templates/) e os 13 papéis de parede oficiais em [`wallpapers/`](../wallpapers/).

---

## Estrutura do arquivo

```vue
<wallpaper>
{
  "name": "Meu papel de parede",
  "description": "Descrição curta exibida na Galeria.",
  "category": "ambient",
  "version": "1.0",
  "icon": "sparkles",
  "capabilities": ["system"],
  "interactive": false,
  "options": {
    "titulo": {
      "type": "text",
      "label": "Título",
      "default": "DeskWeb",
      "group": "Texto"
    }
  }
}
</wallpaper>

<script setup>
import { computed } from 'vue'
import { fmt } from 'deskweb/format'

const props = defineProps({
  options: { type: Object, default: () => ({}) },
  system: { type: Object, default: () => ({}) },
  format: { type: Object, default: null },
})

const cpu = computed(() => Math.round(props.system?.cpu?.usage ?? 0))
</script>

<template>
  <main class="stage">
    <h1>{{ options.titulo }}</h1>
    <p>CPU: {{ cpu }}%</p>
  </main>
</template>

<style scoped>
.stage {
  width: 100%;
  height: 100%;
  display: grid;
  place-items: center;
  background: #0b0d12;
  color: #f4f4f5;
  font-family: -apple-system, BlinkMacSystemFont, Inter, sans-serif;
}
</style>
```

---

## Bloco `<wallpaper>`

| Campo | Obrigatório | Tipo | Descrição |
| --- | :---: | --- | --- |
| `name` | Sim | `string` | Nome exibido na Galeria e nos Ajustes (até 40 caracteres). |
| `description` | Não | `string` | Resumo curto de uma linha. |
| `category` | Sim | `string` | `sky` (Céu ao vivo), `clock` (Relógios), `system` (Painéis) ou `ambient` (Ambiente). |
| `version` | Sim | `string` | Versão simples (`"1.0"`, `"1.1"`, ...), usada para detectar atualizações na Galeria. |
| `icon` | Não | `string` | Nome de um SF Symbol (ex.: `"sun.horizon"`, `"tram.fill"`). Padrão: `"photo"`. |
| `capabilities` | Não | `string[]` | Recursos utilizados: `"location"`, `"weather"`, `"system"`, `"agents"`, `"network"`, `"media"`. O app usa isso para ligar monitores apenas quando necessário (ex.: Open-Meteo só busca clima quando `"weather"` está em `capabilities` e ligado nas opções). |
| `interactive` | Não | `boolean` | `true` se o papel de parede responde a cliques no modo interação. Padrão: `false`. |
| `network` | Não | `boolean` | `true` se o papel de parede faz requisições de rede próprias. Padrão: `false`. |
| `author` | Não | `string` | Nome do autor. |
| `github` | Não | `string` | Usuário do GitHub (ex.: `"FernandoWahl"`), exibido como link na Galeria. |
| `options` | Não | `Record<string, Option>` | Esquema declarativo que gera automaticamente os controles nos Ajustes. |
| `lockScreen` | Não | `{ "options": {...} }` ou `true` | Serve para a tela de bloqueio (veja abaixo). Sem o campo, não serve. |

### Tela de bloqueio (`lockScreen`)

Com **Ajustes › Tela de bloqueio** ligado, o app abre o papel de parede numa janela escondida, tira uma foto
parada e a põe como papel de parede do macOS ou, no Windows, como imagem da tela de bloqueio (no Mac, é o que a tela de bloqueio e a de login mostram). Só papéis de
parede com `lockScreen` entram; numa foto que fica minutos parada, relógio, segundos, CPU ou contagens erram,
por isso relógios e painéis não declaram o campo.

```json
"lockScreen": { "options": { "clock": false, "date": false, "place": false, "context": false, "info": false } }
```

- `options` troca opções só na foto (as chaves precisam existir em `options`; valores: texto, número ou booleano).
  `"lockScreen": true` serve sem trocar nada.
- Na foto não há widgets nem agenda, e o movimento é reduzido (sem bichos e eventos raros no meio da cena).
- Para ver como a foto sai: Lab (`web/lab.html`) › **Tela de bloqueio (como a foto sai)**.
- Na Galeria, marque `"lockScreen": true` na entrada do `index.json` (os testes conferem com o manifesto).

---

## Opções (`options`)

Cada chave em `options` vira um controle nativo em **Ajustes › Papéis de parede** (no detalhe do papel de parede em uso). O valor escolhido chega reativamente em `props.options.<chave>`.

### Tipos suportados

| Tipo | Campos extras | Valor entregue em `props.options` |
| --- | --- | --- |
| `toggle` | `default` (`boolean`) | `true` ou `false` |
| `text` | `default`, `placeholder` | `string` |
| `number` | `default`, `min`, `max`, `step`, `unit` | `number` |
| `range` | `default`, `min`, `max`, `step`, `unit` | `number` (renderizado como slider) |
| `select` | `default`, `choices: [{ value, label }]` | `string` |
| `multiselect` | `default` (`string[]`), `choices: [{ value, label }]` | `string[]` |
| `media` | `default: []` | `string[]`: fotos, vídeos e pastas escolhidos pela pessoa. Exige `"capabilities": ["media"]`. A página recebe a lista já aberta, com um endereço por arquivo, e nunca o caminho no disco |
| `city` | `default: { city, lat, lon }` | `{ city: string, lat: number, lon: number }` |
| `color` | `default` (`"#rrggbb"`) | `string` (`"#rrggbb"`) |

### Metadados opcionais em qualquer opção

- **`group`**: agrupa visualmente várias opções sob o mesmo subtítulo nos Ajustes (ex.: `"Exibição"`, `"Clima"`).
- **`help`**: legenda explicativa exibida logo abaixo do controle.
- **`when`**: objeto `{ "outraOpcao": valor }` que mostra a opção apenas quando a condição for satisfeita (ex.: `"when": { "weather": true }`).

---

## Props recebidas pelo componente

Declare as props que precisar com `defineProps`:

| Prop | Conteúdo |
| --- | --- |
| `options` | Opções resolvidas (valores escolhidos pelo usuário + padrões do manifesto). |
| `system` | Métricas do Mac ao vivo (`cpu`, `memory`, `network`, `disk`, `power`, `gpu`, `system`, `activity`, `updatedAt`). Veja [`docs/API.md`](API.md). |
| `context` | Contexto da janela (`screen`, `space`, `interactive`, `settings`, `weather`, `agents`, `inbox`, `format`, `reducedMotion`, `calm`). |
| `weather` | Última leitura do clima (`WeatherSnapshot`) ou `null`. |
| `location` | `{ lat, lon, city }` já resolvido a partir da opção `city` ou do padrão do app. |
| `format` | Formatador localizado (`time`, `timeParts`, `date`, `number`, `temperature`, `wind`). |
| `reducedMotion` | `boolean` indicando se **Movimento reduzido** está ativo. |
| `screen` | `{ width, height }` em pixels CSS da tela atual. |

---

## Módulos permitidos (`import`)

Por segurança e leveza, o compilador aceita apenas os seguintes imports:

### 1. `'vue'`
Runtime completo do Vue 3 (`ref`, `computed`, `watch`, `onMounted`, `onBeforeUnmount`, etc.).

### 2. `'deskweb/sky'`
Motor de céu ao vivo e utilitários de cena:
- `<SkyBackdrop>`: renderiza céu, sol e lua no caminho real (`sky/skypath.ts`), `MoonDisc` astronômico, estrelas, meteoros, OVNI, clima (`SkyWeather`), relógio/data/faixa inferior e expõe os slots `#back`, `#mid`, `#front` (dentro do SVG `1440×340`) e `#air` (acima do SVG) com `{ colors, night, moments, season, wind, snowy, fog, storm, cloudCover, puddles, sunX, width, height, paused, cpu, traffic, agentState, hour, rareEvent }`.
- `<SkyScene>` e `<MoonDisc>`.
- Utilitários geométricos e de animação: `BOX`, `mixHex`, `blendFor`, `resolveColors`, `smoothLine`, `waveBand`, `mountainShadePath`, `walkFrames`, `litByCpu`, `networkTrafficLevel`, `agentActivity`, `momentsFor`, `seasonFor`, `useRecurring`, `useSmoothAnimation`, `reduceMotion`, `REDUCE_MOTION_CLASS`.

### 3. `'deskweb/astro'`
- `computeSky(date, location)`, `phaseName(angle)`, `MoonPhase`.

### 4. `'deskweb/format'`
- `fmt()`, `t(key, params?)`, `formatBytes(bytes, decimals?)`, `formatDuration(seconds)`, `formatPercent(n)`, `formatRate(bytesPerSec)`.

---

## Regras e boas práticas

- **Sem TypeScript ou pré-processadores**: use JavaScript puro em `<script setup>` e CSS padrão em `<style scoped>`.
- **Sem `<script src>` ou imports externos**: o papel de parede deve ser autocontido num único arquivo `.wallpaper.vue`.
- **Respeite `reducedMotion`**: quando `reducedMotion` for `true`, reduza ou pause animações contínuas.
- **`context.calm`**: `true` durante uma reunião, quando o perfil pede "Menos movimento". Tire o que chama a atenção (clarões, eventos raros) e deixe o resto calmo.
- **Animação e CPU**: prefira `transform` e `opacity` em elementos HTML. Dentro de um `<svg>`, cada animação redesenha tudo a cada quadro (as cenas de céu andam a 12 quadros por segundo por isso, em `web/src/sky/pace.ts`). Não ouça `animationstart`, `animationend` nem `animationiteration`, que encarecem a página inteira: use `el.getAnimations()[0].onfinish`.
- **Limpe timers**: sempre limpe `setInterval` / `requestAnimationFrame` em `onBeforeUnmount`.
- **Teste antes de publicar**: valide com `npm --prefix web test` (veja [`wallpapers/README.md`](../wallpapers/README.md)).
