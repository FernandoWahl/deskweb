#!/usr/bin/env bash
# Gera Resources/AppIcon.icns a partir de um PNG quadrado de 1024×1024 (fundo transparente, grade do macOS:
# o desenho ocupa ~824 px no centro). Uso: ./scripts/make-icon.sh caminho/icone-1024.png
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${1:?Uso: $0 icone-1024.png}"
[[ "$(sips -g pixelWidth "$SRC" | awk '/pixelWidth/{print $2}')" = 1024 ]] || { echo "ERRO: o PNG precisa ter 1024×1024." >&2; exit 1; }
SET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$SET"
for size in 16 32 128 256 512; do
  sips -z $size $size "$SRC" --out "$SET/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) "$SRC" --out "$SET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o "$ROOT/Resources/AppIcon.icns"
rm -rf "$(dirname "$SET")"
echo "OK: $ROOT/Resources/AppIcon.icns"
