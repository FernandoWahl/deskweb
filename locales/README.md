# Traduções do DeskWeb

Cada idioma é **um arquivo** aqui: `<código>.json`. O mesmo arquivo traduz os apps do Mac e do Windows (Ajustes, menu
do ícone, mensagens) e as páginas padrão (Céu ao vivo, Painel do Mac, Relógio clássico, widgets embutidos).

O português do Brasil é o idioma do código: não tem arquivo, a chave já é o texto.

## Formato

```json
{
  "@language": "Español",
  "@region": "ES",
  "Salvar": "Guardar",
  "Mesa %lld de %lld": "Escritorio %lld de %lld",
  "{name} em {days} dias": "{name} en {days} días"
}
```

- `@language`: nome do idioma nele mesmo; aparece em Ajustes › Idioma e formatos.
- `@region`: região padrão (ISO, 2 letras) quando o usuário não escolhe uma.
- As outras chaves são o texto em português, exatamente como no código. O valor é a tradução.
- Mantenha os marcadores: `%@` (texto), `%lld`/`%d` (número), `{nome}` (páginas). A ordem pode mudar, a
  quantidade não.
- Chave sem tradução aparece em português; não quebra nada.

## Criar um idioma

1. Copie `en.json` para `<código>.json` (ex.: `fr.json`, `pt-PT.json`, `de.json`).
2. Troque `@language` e `@region` e traduza os valores (não mexa nas chaves).
3. Confira: `./scripts/check-strings.sh` lista o que falta, o que sobrou e marcadores trocados.
4. Gere o app: `./scripts/build-app.sh`. No Mac, o idioma aparece sozinho no seletor; não precisa mexer em código.
5. No Windows, a lista é fixa: acrescente o idioma em `core/src/format.rs` (`LANGUAGES`), em `desktop/src/texts.rs` e, para o
   instalador, em `desktop/installer.nsi` (`MUI_LANGUAGE` e a macro `TEXT`).

## Quando o código muda

Texto novo no app ou nas páginas vira chave nova. Rode `./scripts/check-strings.sh`: ele aponta, em cada
idioma, as chaves que faltam (texto novo) e as que sobraram (texto que saiu do código; pode apagar).
