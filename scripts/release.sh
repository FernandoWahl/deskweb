#!/usr/bin/env bash
# Prepara um lançamento, com a mesma versão no Mac e no Windows: testes, traduções, DMG universal e
# instalador do Windows em dist/ (ferramentas do instalador: scripts/build-desktop.sh).
# Com --publish, cria também o release v<versão> no GitHub (gh) com os dois e os checksums anexados;
# o app de quem já tem o DeskWeb passa a avisar da versão nova.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$ROOT/Resources/Info.plist")"
REPO="$(/usr/libexec/PlistBuddy -c "Print :DeskWebRepository" "$ROOT/Resources/Info.plist")"

WINDOWS_VERSION="$(sed -n 's/^version = "\(.*\)"/\1/p' "$ROOT/Cargo.toml" | head -1)"
if [[ "$WINDOWS_VERSION" != "$VERSION" ]]; then
  echo "ERRO: o Mac está na $VERSION (Resources/Info.plist) e o Windows na $WINDOWS_VERSION (Cargo.toml)." >&2
  exit 1
fi

echo "== DeskWeb $VERSION ($REPO)"
swift test --package-path "$ROOT" >/dev/null && echo "testes Swift: ok"
npm --prefix "$ROOT/web" test --silent >/dev/null && echo "testes web: ok"
"$ROOT/scripts/check-strings.sh" | tail -n +1 | grep -E '^[a-zA-Z-]+: '
"$ROOT/scripts/build-app.sh" --universal | tail -1
lipo -archs "$ROOT/build/DeskWeb.app/Contents/MacOS/DeskWeb"
"$ROOT/scripts/make-dmg.sh" | tail -1
SETUP="DeskWeb-$VERSION-setup.exe"
"$ROOT/scripts/build-desktop.sh" | tail -1
cp "$ROOT/build/windows/$SETUP" "$ROOT/dist/$SETUP"
(cd "$ROOT/dist" && shasum -a 256 "$SETUP" >"$SETUP.sha256")

# O app só se atualiza sozinho com o que foi assinado com a chave do Keychain (scripts/sign-update.swift).
"$ROOT/scripts/sign-update.swift" "$ROOT/dist/DeskWeb-$VERSION.dmg" "$ROOT/dist/$SETUP"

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
    "$ROOT/dist/$SETUP" "$ROOT/dist/$SETUP.sha256" \
    "$ROOT/dist/DeskWeb-$VERSION.dmg.sig" "$ROOT/dist/$SETUP.sig" \
    --repo "$REPO" --title "DeskWeb $VERSION" --notes-file "$notes"
  rm -f "$notes"
  update_tap
  # A primeira ficha é enviada à mão (scripts/winget.sh --submit). Falhar aqui não desfaz o release.
  if gh api repos/microsoft/winget-pkgs/contents/manifests/f/FernandoWahl/DeskWeb >/dev/null 2>&1; then
    "$ROOT/scripts/winget.sh" --submit || echo "AVISO: o WinGet não foi atualizado. Tente de novo: ./scripts/winget.sh --submit" >&2
  fi
else
  echo "Pronto. Para publicar: ./scripts/release.sh --publish"
fi
