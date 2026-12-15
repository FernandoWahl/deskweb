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

# Cask do Homebrew (FernandoWahl/homebrew-tap): versão e sha256 do DMG novo, commit e push.
# Clone do tap em DESKWEB_TAP ou, por padrão, ao lado deste repositório.
update_tap() {
  local tap="${DESKWEB_TAP:-$ROOT/../homebrew-tap}" cask sha
  cask="$tap/Casks/deskweb.rb"
  if [[ ! -f "$cask" ]]; then
    echo "AVISO: tap não encontrado em $tap; atualize o cask à mão." >&2
    return 0
  fi
  sha="$(cut -d' ' -f1 "$ROOT/dist/DeskWeb-$VERSION.dmg.sha256")"
  git -C "$tap" pull -q --ff-only
  sed -i '' -e "s/^  version \".*\"/  version \"$VERSION\"/" -e "s/^  sha256 \".*\"/  sha256 \"$sha\"/" "$cask"
  git -C "$tap" commit -qm "chore: DeskWeb $VERSION" -- Casks/deskweb.rb
  git -C "$tap" push -q
  echo "tap: deskweb $VERSION"
}

if [[ "${1:-}" = "--publish" ]]; then
  command -v gh >/dev/null || { echo "ERRO: instale o GitHub CLI (gh)." >&2; exit 1; }
  # Notas a partir dos commits feat/fix desde a tag anterior: tudo vai direto na main, sem pull requests,
  # e o --generate-notes do GitHub sairia quase vazio.
  notes="$(mktemp)"
  "$ROOT/scripts/release-notes.sh" "v$VERSION" >"$notes"
  gh release create "v$VERSION" "$ROOT/dist/DeskWeb-$VERSION.dmg" "$ROOT/dist/DeskWeb-$VERSION.dmg.sha256" \
    --repo "$REPO" --title "DeskWeb $VERSION" --notes-file "$notes"
  rm -f "$notes"
  update_tap
else
  echo "Pronto. Para publicar: ./scripts/release.sh --publish"
fi
