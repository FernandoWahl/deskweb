## O que muda

<!-- Descreva a mudança e o motivo. Se fechar uma issue: "Fecha #123". -->

## Como testei

<!-- Comandos rodados e o que você conferiu no app. -->

## Checklist

- [ ] Li o [CLA](https://github.com/FernandoWahl/deskweb/blob/main/CLA.md) e vou comentar "Li o CLA e concordo com os termos" quando o robô pedir (só no primeiro pull request)
- [ ] `swift test`, `cargo test --workspace` e `npm --prefix web test` passam
- [ ] Textos novos traduzidos em `locales/` (`./scripts/check-strings.sh` sem nada faltando)
- [ ] `./scripts/build-app.sh` gera o app sem erros e, se mexeu no app do Windows, `./scripts/build-desktop.sh` também
