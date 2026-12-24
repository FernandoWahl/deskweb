# Como contribuir com o DeskWeb

Obrigado pelo interesse. Antes de abrir um pull request, leia os pontos abaixo.

## Licença e CLA

O DeskWeb é distribuído sob a [PolyForm Noncommercial 1.0.0](LICENSE.md): pode ser
lido, estudado, modificado e usado para fins pessoais e não comerciais. Uso
comercial só com autorização do autor.

**Toda contribuição exige o aceite do [Termo de Licença de Contribuição (CLA)](CLA.md).**
Você continua autor do que enviar, mas concede ao mantenedor uma licença ampla
para usar a contribuição, inclusive comercialmente. No primeiro pull request,
um robô pede que você comente exatamente:

> Li o CLA e concordo com os termos

Sem esse aceite a verificação **CLA** do pull request fica vermelha e ele não
pode ser aceito. O aceite vale para as suas contribuições seguintes.

## Antes de começar

- Para mudanças grandes, abra uma issue antes e combine a ideia.
- Para gerar e testar o app, siga o [docs/DESENVOLVIMENTO.md](docs/DESENVOLVIMENTO.md).
  A API que as páginas recebem está em [docs/API.md](docs/API.md).

## Padrões

- **Commits:** [Conventional Commits](https://www.conventionalcommits.org/pt-br/),
  em português (`feat(widgets): ...`, `fix(ceu): ...`).
- **Testes:** regra de negócio e correção de bug vêm com teste.
  - App do Mac (Swift): `swift test`
  - App do Windows (Rust): `cargo test --workspace` (roda também no Mac)
  - Páginas (Vue): `npm --prefix web test` e `npm --prefix web run typecheck`
- **Textos:** todo texto que aparece na tela passa pela tradução:
  `String(localized: "…", bundle: .ui)` no Swift (o `Text("…")` do SwiftUI já
  passa), `t(&language, "…")` no Rust e `t('…')` nas páginas. Escreva em português e acrescente a tradução em
  cada arquivo de [`locales/`](locales/README.md). `./scripts/check-strings.sh`
  precisa terminar sem nada faltando.
- **Antes do pull request:** `./scripts/build-app.sh` sem erros e, se mexeu no app
  do Windows, `./scripts/build-desktop.sh` também.
- **Segredos:** nunca envie chaves, tokens ou senhas.

## Traduções

Para traduzir o DeskWeb para um idioma novo, ou corrigir uma tradução, veja o
[guia de traduções](locales/README.md). Tradução também é contribuição e também
exige o CLA.

## Segurança

Encontrou uma falha de segurança? Não abra uma issue pública: use
[Security › Report a vulnerability](https://github.com/FernandoWahl/deskweb/security/advisories/new)
no GitHub.
