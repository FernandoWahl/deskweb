#!/usr/bin/env bash
# Prepara um lançamento: testes, traduções, build universal e DMG em dist/.
# Com --publish, cria também o release v<versão> no GitHub (gh) com o DMG e o checksum anexados;
# o app de quem já tem o DeskWeb passa a avisar da versão nova.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$ROOT/Resources/Info.plist")"
REPO="$(/usr/libexec/PlistBuddy -c "Print :DeskWebRepository" "$ROOT/Resources/Info.plist")"

echo "== DeskWeb $VERSION ($REPO)"
swift test --package-path "$ROOT" >/dev/null && echo "testes Swift: ok"
npm --prefix "$ROOT/web" test --silent >/dev/null && echo "testes web: ok"
"$ROOT/scripts/check-strings.sh" | tail -n +1 | grep -E '^[a-zA-Z-]+: '
"$ROOT/scripts/build-app.sh" --universal | tail -1
lipo -archs "$ROOT/build/DeskWeb.app/Contents/MacOS/DeskWeb"
"$ROOT/scripts/make-dmg.sh" | tail -1

if [ "${1:-}" = "--publish" ]; then
  command -v gh >/dev/null || { echo "ERRO: instale o GitHub CLI (gh)." >&2; exit 1; }
  gh release create "v$VERSION" "$ROOT/dist/DeskWeb-$VERSION.dmg" "$ROOT/dist/DeskWeb-$VERSION.dmg.sha256" \
    --repo "$REPO" --title "DeskWeb $VERSION" --generate-notes
else
  echo "Pronto. Para publicar: ./scripts/release.sh --publish"
fi
