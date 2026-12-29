#!/usr/bin/env bash
# Gera build/DeskWeb.app (release, assinatura ad-hoc).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/DeskWeb.app"

# --universal: Apple Silicon e Intel no mesmo binário (o que vai para o release).
ARCHS=()
[[ "${1:-}" = "--universal" ]] && ARCHS=(--arch arm64 --arch x86_64)
swift build -c release --package-path "$ROOT" ${ARCHS[@]+"${ARCHS[@]}"}
BIN_DIR="$(swift build -c release --package-path "$ROOT" ${ARCHS[@]+"${ARCHS[@]}"} --show-bin-path)"

# Templates da página padrão (web/, Vue): cada um vira um único index.html.
command -v npm >/dev/null || { echo "ERRO: npm não encontrado (precisa do Node para gerar os templates)." >&2; exit 1; }
[[ -d "$ROOT/web/node_modules" ]] || npm --prefix "$ROOT/web" ci
npm --prefix "$ROOT/web" run build

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/templates/sky"
cp "$BIN_DIR/DeskWeb" "$APP/Contents/MacOS/DeskWeb"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
# A licença (PolyForm Noncommercial) acompanha toda cópia distribuída.
cp "$ROOT/LICENSE.md" "$APP/Contents/Resources/LICENSE.md"
# Número do build: data e hora (sempre crescente).
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $(date +%Y%m%d.%H%M)" "$APP/Contents/Info.plist"
# Pasta do projeto, para o Lab da seção Desenvolvedor (Ajustes › Geral e Sobre). Fica fora do release (--universal):
# lá o caminho seria o da máquina de quem gerou.
[[ "${1:-}" = "--universal" ]] || /usr/libexec/PlistBuddy -c "Add :DeskWebSourceRoot string $ROOT" "$APP/Contents/Info.plist"
# Ícone do app (Resources/AppIcon.icns, gerado por scripts/make-icon.sh).
if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
  cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist"
fi
cp "$ROOT/web/dist/index.html" "$APP/Contents/Resources/templates/sky/index.html"
# Widgets de arquivo (.widget.vue): o compilador (Vue no JavaScriptCore) e os modelos de "Novo widget".
cp "$ROOT/web/dist-compiler/widget-compiler.js" "$APP/Contents/Resources/widget-compiler.js"
# Ajudante do "Tocando agora": biblioteca que o /usr/bin/perl do sistema carrega (arm64e porque o perl é arm64e).
# Assinada à parte: o --deep do fim não entra em Resources.
NOW_PLAYING_ARCHS=(-arch arm64 -arch arm64e)
[[ "${1:-}" = "--universal" ]] && NOW_PLAYING_ARCHS+=(-arch x86_64)
xcrun clang -fobjc-arc -dynamiclib -O2 -mmacosx-version-min=13.0 "${NOW_PLAYING_ARCHS[@]}" \
  -framework Foundation -framework AppKit -framework ImageIO \
  "$ROOT/Helpers/NowPlaying/NowPlayingBridge.m" -o "$APP/Contents/Resources/NowPlayingBridge.dylib"
mkdir -p "$APP/Contents/Resources/widget-templates"
cp "$ROOT"/web/widget-templates/*.widget.vue "$APP/Contents/Resources/widget-templates/"
# Relógio e CPU deixaram de ser embutidos (0.16): o app leva os arquivos da galeria para quem já usava.
mkdir -p "$APP/Contents/Resources/themes"
cp "$ROOT"/themes/*.deskwebtheme "$APP/Contents/Resources/themes/"
mkdir -p "$APP/Contents/Resources/retired-widgets"
cp "$ROOT"/gallery/relogio.widget.vue "$ROOT"/gallery/cpu.widget.vue "$APP/Contents/Resources/retired-widgets/"
# Guia de widgets, entregue aos agentes de IA pelo MCP (get_widget_guide).
cp "$ROOT/docs/WIDGETS.md" "$APP/Contents/Resources/WIDGETS.md"
cp "$ROOT/core/src/opencode-plugin.js" "$APP/Contents/Resources/opencode-plugin.js"
# Idiomas: cada locales/<código>.json vira <código>.lproj/Localizable.strings (as chaves são os textos em
# português). O português é o próprio código: pt-BR.lproj vazio, só para o macOS saber que o app o tem.
mkdir -p "$APP/Contents/Resources/pt-BR.lproj"
echo '{}' | plutil -convert binary1 -o "$APP/Contents/Resources/pt-BR.lproj/Localizable.strings" -
/usr/libexec/PlistBuddy -c "Delete :CFBundleLocalizations" -c "Add :CFBundleLocalizations array" \
  -c "Add :CFBundleLocalizations: string pt-BR" "$APP/Contents/Info.plist" >/dev/null
for file in "$ROOT"/locales/*.json; do
  code="$(basename "$file" .json)"
  mkdir -p "$APP/Contents/Resources/$code.lproj"
  plutil -convert binary1 -o "$APP/Contents/Resources/$code.lproj/Localizable.strings" "$file" \
    || { echo "ERRO: $file não é um JSON de textos válido." >&2; exit 1; }
  /usr/libexec/PlistBuddy -c "Add :CFBundleLocalizations: string $code" "$APP/Contents/Info.plist"
  # Frases do pedido de permissão (Calendários, Lembretes), traduzidas; o português fica no Info.plist.
  if [[ -f "$ROOT/Resources/InfoPlist/$code.strings" ]]; then
    plutil -convert binary1 -o "$APP/Contents/Resources/$code.lproj/InfoPlist.strings" "$ROOT/Resources/InfoPlist/$code.strings"
  fi
done
# Assinatura com certificado fixo (DESKWEB_SIGN_IDENTITY, padrão "DeskWeb Self-Signed", autoassinado no Keychain):
# o macOS reconhece o app pelo bundle id + certificado e as permissões (Localização, Calendários...) continuam
# valendo de uma versão para a outra. Sem o certificado, cai na ad-hoc, em que cada build é um "app novo".
# Quem baixar ainda libera o app uma vez em Privacidade e Segurança (não há notarização).
IDENTITY="${DESKWEB_SIGN_IDENTITY:-DeskWeb Self-Signed}"
if [[ "$IDENTITY" != "-" ]] && security find-certificate -c "$IDENTITY" >/dev/null 2>&1; then
  codesign --force --sign "$IDENTITY" "$APP/Contents/Resources/NowPlayingBridge.dylib"
  codesign --force --deep --sign "$IDENTITY" "$APP"
else
  [[ "$IDENTITY" == "-" ]] || echo "AVISO: certificado \"$IDENTITY\" não está no Keychain; assinatura ad-hoc (o macOS vai pedir as permissões de novo)." >&2
  codesign --force --sign - "$APP/Contents/Resources/NowPlayingBridge.dylib"
  codesign --force --deep --sign - "$APP"
fi

echo "OK: $APP"
