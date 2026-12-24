#!/usr/bin/env bash
# Confere os arquivos de idioma (locales/<código>.json) contra os textos do código:
#   - app (Swift): o compilador extrai as chaves de String(localized:), Text("...") etc.;
#   - páginas (web/src): as chamadas t('...').
# Para cada idioma lista o que falta, o que sobrou (chave que não aparece mais no código) e as traduções que perderam
# um marcador (%@, %lld, {nome}). Sai com 1 se faltar alguma tradução ou algum marcador.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

swift build --package-path "$ROOT" -Xswiftc -emit-localized-strings -Xswiftc -emit-localized-strings-path -Xswiftc "$OUT" >/dev/null

python3 - "$OUT" "$ROOT" <<'PY'
import glob, json, os, re, sys
out, root = sys.argv[1], sys.argv[2]
keys = set()
for path in glob.glob(f"{out}/*.stringsdata"):
    for items in json.load(open(path)).get("tables", {}).values():
        keys.update(item["key"] for item in items)
# Papéis de parede da galeria usam o mesmo t() (de 'deskweb/format').
page_files = [p for p in glob.glob(f"{root}/web/src/**/*.*", recursive=True) if re.search(r"\.(ts|vue)$", p) and ".test." not in p]
page_files += glob.glob(f"{root}/wallpapers/*.wallpaper.vue")
# Partes do app do Windows com textos próprios; os testes de desktop/src/texts.rs cobram as traduções delas.
windows_files = glob.glob(f"{root}/desktop/src/*.rs") + glob.glob(f"{root}/core/src/*.rs") + [f"{root}/desktop/scripts/prepare-ui.mjs"]
for path in page_files:
    keys.update(m.group(1).replace("\\'", "'") for m in re.finditer(r"\bt\('((?:[^'\\]|\\.)+)'", open(path).read()))
keys.discard("")
# Textos das páginas guardados em variáveis (t(rotulo)): contam como usados se aparecem entre aspas no código web.
web_source = "\n".join(open(p).read() for p in page_files + windows_files)
in_web = lambda key: f"'{key}'" in web_source or f'"{key}"' in web_source
marks = lambda text: sorted(re.findall(r"%(?:\d+\$)?(?:lld|ld|d|@|f|\.\d+f)|\{\w+\}", text))
failed = False
for path in sorted(glob.glob(f"{root}/locales/*.json")):
    language = os.path.basename(path).removesuffix(".json")
    table = json.load(open(path))
    meta = {k for k in table if k.startswith("@")}
    for k in ("@language", "@region"):
        if k not in table: print(f"{language}: falta {k}"); failed = True
    missing = sorted(keys - table.keys())
    stale = sorted(k for k in table.keys() - keys - meta if not in_web(k))
    broken = sorted(k for k in table.keys() - meta if marks(k) != marks(table[k]))
    for key in missing: print(f"{language} falta: {key!r}")
    for key in stale: print(f"{language} sobra: {key!r}")
    for key in broken: print(f"{language} marcador: {key!r} → {table[key]!r}")
    print(f"{language}: {len(keys)} chaves · {len(missing)} faltando · {len(stale)} sobrando · {len(broken)} marcadores errados")
    failed = failed or bool(missing) or bool(broken)
sys.exit(1 if failed else 0)
PY
