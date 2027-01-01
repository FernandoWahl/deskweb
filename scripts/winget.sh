#!/usr/bin/env bash
# Ficha do DeskWeb no WinGet, o instalador de programas da Microsoft: `winget install FernandoWahl.DeskWeb`.
# Uso: scripts/winget.sh            grava a ficha da versão atual em dist/winget (precisa do release publicado)
#      scripts/winget.sh --submit   também abre o pull request em microsoft/winget-pkgs, pela sua conta (gh)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(sed -n 's/^version = "\(.*\)"/\1/p' "$ROOT/Cargo.toml" | head -1)"
REPO="FernandoWahl/deskweb"
ID="FernandoWahl.DeskWeb"
SCHEMA="1.28.0"
UPSTREAM="microsoft/winget-pkgs"
FOLDER="manifests/f/FernandoWahl/DeskWeb"
SETUP="DeskWeb-$VERSION-setup.exe"
URL="https://github.com/$REPO/releases/download/v$VERSION/$SETUP"
OUT="$ROOT/dist/winget"

# Do arquivo publicado, não do que está em dist/: é ele que a Microsoft baixa e confere.
setup="$(mktemp)"
trap 'rm -f "$setup"' EXIT
curl --proto '=https' -fsSL "$URL" -o "$setup"
SHA="$(shasum -a 256 "$setup" | cut -d' ' -f1 | tr '[:lower:]' '[:upper:]')"
DATE="$(gh release view "v$VERSION" --repo "$REPO" --json publishedAt --jq '.publishedAt[:10]')"

rm -rf "$OUT"
mkdir -p "$OUT"

header() { # tipo da ficha
  echo "# yaml-language-server: \$schema=https://aka.ms/winget-manifest.$1.$SCHEMA.schema.json"
  echo
  echo "PackageIdentifier: $ID"
  echo "PackageVersion: $VERSION"
}
footer() {
  echo "ManifestType: $1"
  echo "ManifestVersion: $SCHEMA"
}

{
  header version
  echo "DefaultLocale: en-US"
  footer version
} >"$OUT/$ID.yaml"

{
  header installer
  cat <<YAML
Platform:
- Windows.Desktop
MinimumOSVersion: 10.0.22000.0
InstallerType: nullsoft
Scope: user
InstallModes:
- interactive
- silent
UpgradeBehavior: install
ProductCode: DeskWeb
ReleaseDate: $DATE
Dependencies:
  PackageDependencies:
  - PackageIdentifier: Microsoft.EdgeWebView2Runtime
Installers:
- Architecture: x64
  InstallerUrl: $URL
  InstallerSha256: $SHA
YAML
  footer installer
} >"$OUT/$ID.installer.yaml"

{
  header defaultLocale
  cat <<YAML
PackageLocale: en-US
Publisher: Fernando Wahl
PublisherUrl: https://github.com/FernandoWahl
PublisherSupportUrl: https://github.com/$REPO/issues
PrivacyUrl: https://github.com/$REPO/blob/main/PRIVACY.md
PackageName: DeskWeb
PackageUrl: https://github.com/$REPO
License: PolyForm Noncommercial 1.0.0
LicenseUrl: https://github.com/$REPO/blob/main/LICENSE.md
Copyright: Copyright (c) 2026 Fernando Wahl
ShortDescription: Live wallpapers and widgets on your desktop, or any web page as the background, one per monitor.
Moniker: deskweb
Tags:
- customization
- desktop
- wallpaper
- widgets
ReleaseNotesUrl: https://github.com/$REPO/releases/tag/v$VERSION
YAML
  footer defaultLocale
} >"$OUT/$ID.locale.en-US.yaml"

locale() { # idioma, descrição
  {
    header locale
    echo "PackageLocale: $1"
    echo "ShortDescription: $2"
    footer locale
  } >"$OUT/$ID.locale.$1.yaml"
}
locale pt-BR "Papéis de parede vivos e widgets na sua mesa, ou qualquer página web de fundo, uma por monitor."
locale es-ES "Fondos de pantalla vivos y widgets en tu escritorio, o cualquier página web de fondo, una por monitor."
echo "ficha: $OUT"

[[ "${1:-}" = "--submit" ]] || exit 0

if gh api "repos/$UPSTREAM/contents/$FOLDER/$VERSION" >/dev/null 2>&1; then
  echo "O WinGet já tem a $VERSION."
  exit 0
fi
title="New package: $ID version $VERSION"
gh api "repos/$UPSTREAM/contents/$FOLDER" >/dev/null 2>&1 && title="Update: $ID to $VERSION"
if [[ "$(gh pr list --repo "$UPSTREAM" --state open --search "$ID $VERSION in:title" --json number --jq length)" != 0 ]]; then
  echo "Já há um pull request aberto para a $VERSION."
  exit 0
fi

# Pela API: clonar o winget-pkgs são gigabytes.
me="$(gh api user --jq .login)"
fork="$me/winget-pkgs"
if ! gh api "repos/$fork" >/dev/null 2>&1; then
  gh repo fork "$UPSTREAM" --clone=false >/dev/null
  until gh api "repos/$fork/git/ref/heads/master" >/dev/null 2>&1; do sleep 3; done
fi
gh repo sync "$fork" --branch master >/dev/null
branch="deskweb-$VERSION"
base="$(gh api "repos/$fork/git/ref/heads/master" --jq .object.sha)"
tree="$(for file in "$OUT"/*.yaml; do
  jq -n --arg path "$FOLDER/$VERSION/$(basename "$file")" --rawfile content "$file" \
    '{path: $path, mode: "100644", type: "blob", content: $content}'
done | jq -s --arg base "$base" '{base_tree: $base, tree: .}' | gh api "repos/$fork/git/trees" --input - --jq .sha)"
commit="$(jq -n --arg message "$title" --arg tree "$tree" --arg parent "$base" '{message: $message, tree: $tree, parents: [$parent]}' |
  gh api "repos/$fork/git/commits" --input - --jq .sha)"
gh api "repos/$fork/git/refs" -f ref="refs/heads/$branch" -f sha="$commit" >/dev/null
gh pr create --repo "$UPSTREAM" --head "$me:$branch" --base master --title "$title" \
  --body "$ID $VERSION. Per-user NSIS installer, silent with \`/S\`. Release: https://github.com/$REPO/releases/tag/v$VERSION

The manifest was generated on macOS and checked against the $SCHEMA JSON schemas; it was not tested with \`winget install\`."
