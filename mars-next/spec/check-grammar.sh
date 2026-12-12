#!/usr/bin/env bash
# Parse every tracked ledger with both the published grammar (Lark, Earley)
# and the compiler's own parser, and check the two intended syntax rejects.
# Usage: mars-next/spec/check-grammar.sh [path-to-mars1-binary]
# Requires: python3 with lark importable (set LARK_LIB to a directory that
# contains the lark package when it is not installed system-wide).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GRAMMAR="${REPO_ROOT}/mars-next/spec/GRAMMAR.ebnf"
MARS_BIN="${1:-${REPO_ROOT}/libs/mars/_build/native/release/build/hoskinson/agentic_mars/cmd/cmd.exe}"
FIXTURES="${R3_FIXTURES:-/home/charl/silverfire-kg/reports/W2B-fixtures}"

if [ -n "${LARK_LIB:-}" ]; then
  export PYTHONPATH="${LARK_LIB}${PYTHONPATH:+:${PYTHONPATH}}"
fi
if ! python3 -c 'import lark' 2>/dev/null; then
  echo "NEEDS-RUN: lark is not importable; set LARK_LIB to its package directory" >&2
  exit 3
fi
if [ ! -x "${MARS_BIN}" ]; then
  echo "NEEDS-RUN: mars binary not found at ${MARS_BIN}" >&2
  exit 3
fi

cd "${REPO_ROOT}"
mapfile -t LEDGERS < <(git ls-files '*.mars')
echo "tracked ledgers: ${#LEDGERS[@]}"

python3 - "${GRAMMAR}" "${LEDGERS[@]}" <<'PYEOF'
import pathlib, sys
from lark import Lark
parser = Lark(pathlib.Path(sys.argv[1]).read_text(), parser="earley", start="start")
failed = 0
for name in sys.argv[2:]:
    text = pathlib.Path(name).read_text()
    if not text.endswith("\n"):
        text += "\n"
    try:
        parser.parse(text)
    except Exception as exc:
        failed += 1
        print(f"grammar FAIL {name}: {str(exc).splitlines()[0][:140]}")
print(f"grammar: {len(sys.argv[2:]) - failed}/{len(sys.argv[2:])} tracked ledgers parse")
sys.exit(1 if failed else 0)
PYEOF

for f in "${LEDGERS[@]}"; do
  if ! "${MARS_BIN}" check "${f}" >/dev/null 2>&1; then
    echo "compiler check FAIL ${f}"
    exit 1
  fi
done
echo "compiler: ${#LEDGERS[@]}/${#LEDGERS[@]} tracked ledgers pass mars check"

# The two intended syntax rejects must fail under the grammar.
for f in 02-sanity-reject.mars 05-uses-any-reject.mars; do
  if python3 - "${GRAMMAR}" "${FIXTURES}/${f}" <<'PYEOF'
import pathlib, sys
from lark import Lark
parser = Lark(pathlib.Path(sys.argv[1]).read_text(), parser="earley", start="start")
text = pathlib.Path(sys.argv[2]).read_text()
if not text.endswith("\n"):
    text += "\n"
try:
    parser.parse(text)
except Exception:
    sys.exit(0)
sys.exit(1)
PYEOF
  then
    echo "grammar reject OK ${f}"
  else
    echo "grammar reject MISSING ${f}"
    exit 1
  fi
done
echo "GRAMMAR-TEST: passed"
