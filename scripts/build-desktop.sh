#!/bin/zsh
# Compila o DeskWeb para Windows (x64) aqui no Mac e deixa o instalador e o zip em build/windows.
# Precisa de: brew install rustup mingw-w64 makensis && rustup target add x86_64-pc-windows-gnu
set -euo pipefail
ROOT="${0:A:h:h}"
TARGET=x86_64-pc-windows-gnu
OUT="$ROOT/build/windows/DeskWeb"

if ! command -v cargo >/dev/null && command -v brew >/dev/null; then
  export PATH="$(brew --prefix rustup)/bin:$PATH" # o rustup do Homebrew não entra no PATH sozinho
fi
for tool in npm node cargo x86_64-w64-mingw32-gcc makensis; do
  command -v $tool >/dev/null || { echo "ERRO: $tool não encontrado (veja o início deste script)." >&2; exit 1; }
done

[[ -d "$ROOT/web/node_modules" ]] || npm --prefix "$ROOT/web" ci
npm --prefix "$ROOT/web" run build
npm --prefix "$ROOT/web" run build:settings
node "$ROOT/desktop/scripts/prepare-ui.mjs"
(cd "$ROOT" && cargo test --locked --workspace && cargo build --locked --release --target $TARGET -p deskweb)

RELEASE="${CARGO_TARGET_DIR:-$ROOT/target}/$TARGET/release"
mkdir -p "$OUT"
cp "$RELEASE/deskweb.exe" "$RELEASE/WebView2Loader.dll" "$ROOT/desktop/scripts/medir-cpu.ps1" "$OUT/"
(cd "$OUT:h" && rm -f DeskWeb-windows.zip && zip -qr DeskWeb-windows.zip DeskWeb)

VERSION="$(sed -n 's/^version = "\(.*\)"/\1/p' "$ROOT/desktop/Cargo.toml" | head -1)"
# Lateral da última tela do assistente, 164x314: a lua e as montanhas da prévia. O sips grava o BMP de cima para baixo e
# o NSIS só aceita de baixo para cima: vira a imagem e troca o sinal da altura no cabeçalho.
ART="$OUT:h/instalador.bmp"
sips --cropToHeightWidth 402 210 --cropOffset 118 595 "$ROOT/wallpapers/previews/ceu-montanhas.png" --out "$ART.png" >/dev/null
sips -s format bmp --resampleHeightWidth 314 164 --flip vertical "$ART.png" --out "$ART" >/dev/null
node -e 'const fs = require("fs"), b = fs.readFileSync(process.argv[1]); b.writeInt32LE(Math.abs(b.readInt32LE(22)), 22); fs.writeFileSync(process.argv[1], b)' "$ART"
rm "$ART.png"
SETUP="$OUT:h/DeskWeb-$VERSION-setup.exe"
(cd "$ROOT/desktop" && makensis -V2 -WX -INPUTCHARSET UTF8 "-DVERSION=$VERSION" "-DSOURCE=$OUT" "-DART=$ART" "-DOUTPUT=$SETUP" installer.nsi)
echo "Pronto: $SETUP e $OUT:h/DeskWeb-windows.zip"
