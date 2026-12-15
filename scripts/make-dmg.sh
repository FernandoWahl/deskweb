#!/usr/bin/env bash
# Gera dist/DeskWeb-<versão>.dmg a partir de build/DeskWeb.app: janela com o app e um atalho para Aplicativos
# (arrastar para instalar). Rode antes ./scripts/build-app.sh --universal.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/DeskWeb.app"
[[ -d "$APP" ]] || { echo "ERRO: $APP não existe. Rode ./scripts/build-app.sh --universal antes." >&2; exit 1; }
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")"
OUT="$ROOT/dist"
DMG="$OUT/DeskWeb-$VERSION.dmg"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

mkdir -p "$OUT"
cp -R "$APP" "$STAGE/DeskWeb.app"
ln -s /Applications "$STAGE/Applications"
cp "$ROOT/LICENSE.md" "$STAGE/LICENSE.md"
[[ -f "$ROOT/Resources/AppIcon.icns" ]] && cp "$ROOT/Resources/AppIcon.icns" "$STAGE/.VolumeIcon.icns"

# Imagem gravável primeiro, para marcar o volume com o ícone próprio (SetFile); depois comprimida.
RW="$(mktemp -d)/rw.dmg"
MOUNT="$(mktemp -d)"
hdiutil create -volname "DeskWeb $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$RW" >/dev/null
hdiutil attach -nobrowse -noautoopen -mountpoint "$MOUNT" "$RW" >/dev/null
[[ -f "$MOUNT/.VolumeIcon.icns" ]] && SetFile -a C "$MOUNT"
hdiutil detach "$MOUNT" >/dev/null
rm -f "$DMG"
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -o "$DMG" >/dev/null
rm -rf "$(dirname "$RW")" "$MOUNT"
(cd "$OUT" && shasum -a 256 "$(basename "$DMG")" | tee "$(basename "$DMG").sha256") # só o nome: confere com shasum -c
echo "OK: $DMG"
