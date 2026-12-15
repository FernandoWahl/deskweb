#!/usr/bin/env bash
# Notas de um release a partir dos commits (Conventional Commits) desde a tag anterior:
# feat → Novidades, fix → Correções; chore, docs, test e afins ficam de fora.
# Uso: ./scripts/release-notes.sh v0.23.0   (sem argumento: a versão do Info.plist)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TAG="${1:-v$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$ROOT/Resources/Info.plist")}"
# A tag pode ainda não existir (notas antes de criar o release): aí vale o HEAD.
END="$TAG"
git -C "$ROOT" rev-parse -q --verify "refs/tags/$TAG" >/dev/null || END="HEAD"
PREV="$(git -C "$ROOT" describe --tags --abbrev=0 "$END^" 2>/dev/null || true)"
RANGE="${PREV:+$PREV..}$END"

# "feat(sky): texto" → "texto" (com a primeira letra maiúscula).
section() {
  local type="$1"
  git -C "$ROOT" log --no-merges --reverse --format='%s' "$RANGE" |
    sed -nE "s/^${type}(\([^)]*\))?!?: (.*)$/\2/p" |
    awk '{ print "- " toupper(substr($0, 1, 1)) substr($0, 2) }'
}

feats="$(section feat)"
fixes="$(section fix)"

if [[ -n "$feats" ]]; then printf '## Novidades\n\n%s\n\n' "$feats"; fi
if [[ -n "$fixes" ]]; then printf '## Correções\n\n%s\n\n' "$fixes"; fi
if [[ -z "$feats$fixes" ]]; then printf 'Ajustes internos.\n\n'; fi
if [[ -n "$PREV" ]]; then
  REPO="$(/usr/libexec/PlistBuddy -c "Print :DeskWebRepository" "$ROOT/Resources/Info.plist")"
  printf '**Todas as mudanças**: https://github.com/%s/compare/%s...%s\n' "$REPO" "$PREV" "$TAG"
fi
