#!/bin/zsh
# Compila o DeskWeb para Windows (x64) no Mac ou no Linux e deixa o instalador e o zip em build/windows.
# Precisa de: brew install rustup mingw-w64 makensis && rustup target add x86_64-pc-windows-gnu
# Com SKIP_TESTS=1 não roda os testes do Rust (na CI eles rodam no próprio Windows).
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
[[ -n "${SKIP_TESTS:-}" ]] || (cd "$ROOT" && cargo test --locked --workspace)
(cd "$ROOT" && cargo build --locked --release --target $TARGET -p deskweb)

RELEASE="${CARGO_TARGET_DIR:-$ROOT/target}/$TARGET/release"
mkdir -p "$OUT"
cp "$RELEASE/deskweb.exe" "$RELEASE/deskweb-hook.exe" "$RELEASE/WebView2Loader.dll" "$ROOT/desktop/scripts/medir-cpu.ps1" "$OUT/"
(cd "$OUT:h" && rm -f DeskWeb-windows.zip && zip -qr DeskWeb-windows.zip DeskWeb)

VERSION="$(sed -n 's/^version = "\(.*\)"/\1/p' "$ROOT/desktop/Cargo.toml" | head -1)"
SETUP="$OUT:h/DeskWeb-$VERSION-setup.exe"
(cd "$ROOT/desktop" && makensis -V2 -WX -INPUTCHARSET UTF8 "-DVERSION=$VERSION" "-DSOURCE=$OUT" "-DOUTPUT=$SETUP" installer.nsi)
echo "Pronto: $SETUP e $OUT:h/DeskWeb-windows.zip"
