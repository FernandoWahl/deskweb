#!/bin/zsh
# Gera os relatórios de cobertura que o SonarQube Cloud lê (ver sonar-project.properties):
#   coverage/swift.xml  cobertura do Swift no formato genérico do Sonar (sonar.coverageReportPaths)
#   coverage/web.info   lcov das páginas, com caminhos a partir da raiz do repositório
# Uso: ./scripts/coverage-sonar.sh   (roda swift test e os testes da web)
set -euo pipefail
ROOT="${0:A:h:h}"
cd "$ROOT"
mkdir -p coverage

swift test --enable-code-coverage
PROFDATA="$(dirname "$(swift test --show-codecov-path)")/default.profdata"
# O nome do pacote de testes muda com a versão do Swift (DeskWebCoreTests ou DeskWebPackageTests).
XCTEST="$(find "$(swift build --show-bin-path)" -maxdepth 1 -name '*.xctest' | head -1)"
[[ -n "$XCTEST" ]] || { echo "ERRO: pacote de testes (.xctest) não encontrado" >&2; exit 1; }
BINARY="$XCTEST/Contents/MacOS/$(basename "$XCTEST" .xctest)"
xcrun llvm-cov export -format=lcov -instr-profile "$PROFDATA" "$BINARY" \
  -ignore-filename-regex='(\.build|Tests)/' > coverage/swift.info

python3 - "$ROOT" coverage/swift.info coverage/swift.xml <<'EOF'
import sys
from xml.sax.saxutils import quoteattr
root, src, dst = sys.argv[1].rstrip('/') + '/', sys.argv[2], sys.argv[3]
files, current = {}, None
for line in open(src):
    line = line.strip()
    if line.startswith('SF:'):
        path = line[3:]
        current = files.setdefault(path[len(root):] if path.startswith(root) else path, {})
    elif line.startswith('DA:') and current is not None:
        number, hits = line[3:].split(',')[:2]
        current[int(number)] = current.get(int(number), 0) + int(hits)
with open(dst, 'w') as out:
    out.write('<coverage version="1">\n')
    for path, lines in sorted(files.items()):
        out.write(f'  <file path={quoteattr(path)}>\n')
        for number, hits in sorted(lines.items()):
            out.write(f'    <lineToCover lineNumber="{number}" covered="{"true" if hits else "false"}"/>\n')
        out.write('  </file>\n')
    out.write('</coverage>\n')
print(f'{dst}: {len(files)} arquivos Swift')
EOF

npm --prefix web run -s coverage
sed 's|^SF:|SF:web/|' web/coverage/lcov.info > coverage/web.info
echo "coverage/web.info: $(grep -c '^SF:' coverage/web.info) arquivos da web"
