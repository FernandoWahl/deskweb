# Contrato entre o app e as páginas

O que o app manda para a página em `window.deskweb`. Os exemplos desta pasta são a referência: cada lado testa contra os mesmos arquivos, e mudar um sem o outro quebra um teste.

| Exemplo | O que é |
|---|---|
| `context-full.json` | Contexto do Mac com todos os campos preenchidos |
| `context-minimal.json` | Contexto do Mac só com o que sempre vem |
| `context-windows.json` | Contexto da primeira versão no Windows |
| `url-windows.json` | Parâmetros `deskweb_*` no endereço, a partir de `context-windows.json` e `system-windows.json` |
| `system-full.json` | Métricas do Mac, todas |
| `system-windows.json` | Métricas básicas do Windows |

| Lado | Tipos | Teste |
|---|---|---|
| App do Mac | `DeskContext.swift`, `SystemMetrics.swift` | `Tests/DeskWebCoreTests/ContractTests.swift` |
| Páginas | `web/src/deskweb/types.ts` | `web/src/deskweb/contract.test.ts` |
| App do Windows | `core/` (`cargo test`) | os exemplos `*-windows.json` e os casos de `cases/` |

## Regras

- **Campo novo:** entra nos dois lados e no exemplo completo. Os testes cobram os três.
- **`platform`:** `macos` ou `windows`. Versões antigas do app não mandam; nesse caso, é Mac.
- **O que o sistema não tem não vem.** A página esconde o que falta, em vez de mostrar zero ou travessão. No Windows, por exemplo, não há carga média, estado térmico nem pressão de memória.
- **Só do app do Mac:** `settings.energy`, `settings.formats` e `settings.lockScreen` vão junto no JSON, mas nenhuma página usa. Não fazem parte do contrato, e o Windows não manda.
- **`cases/`:** entradas e saídas esperadas das regras escritas em Swift e em Rust (tempo e formatos). `expected: null` quer dizer que a entrada tem de ser recusada. Mudou a regra, muda o caso, e os dois lados cobram.
- Os dados são fictícios. Nunca use contas, caminhos ou nomes reais aqui.
