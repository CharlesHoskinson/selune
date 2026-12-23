#!/usr/bin/env bash
# Offline failure cases. Nothing outside the fixture should be written.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "${tmp:?}"' EXIT
mkdir -p "$tmp/scripts" "$tmp/bin" "$tmp/prefix/moon"
cp toolchain.lock "$tmp/"
cp scripts/install-locked-tools.sh "$tmp/scripts/"
installer="$tmp/scripts/install-locked-tools.sh"
cat >"$tmp/bin/curl" <<'STUB'
#!/usr/bin/env bash
set -eu
while [[ $1 != -o ]]; do shift; done
echo corrupt > "$2"
STUB
chmod +x "$tmp/bin/curl"
export PATH="$tmp/bin:$PATH"
reject() {
  local diagnostic=$1
  shift
  if "$@" >"$tmp/output" 2>&1 || ! grep -Fq "$diagnostic" "$tmp/output"; then
    cat "$tmp/output" >&2
    echo "Expected rejection containing $diagnostic" >&2
    exit 1
  fi
}
echo original >"$tmp/prefix/moon/marker"
reject 'already exists' "$installer" "$tmp/prefix" moonbit
grep -Fxq original "$tmp/prefix/moon/marker"
reject 'unknown tool' "$installer" "$tmp/prefix" unknown
reject 'z3 expected' env Z3_VERSION=0 "$installer" "$tmp/prefix" z3
reject 'archive hash' env CVC5_ARCHIVE_SHA256=invalid "$installer" "$tmp/prefix" cvc5
tools=(moonbit z3 cvc5)
if [[ $(uname -m) == x86_64 ]]; then tools+=(clang); fi
for tool in "${tools[@]}"; do
  reject 'FAILED' "$installer" "$tmp/empty prefix" "$tool"
  test -z "$(ls -A "$tmp/empty prefix")"
done
"$installer" --versions >"$tmp/versions"
grep -Eq '^node=[0-9]+\.[0-9]+\.[0-9]+$' "$tmp/versions"
sed -i '/^node = /d' "$tmp/toolchain.lock"
reject 'missing or ambiguous [platform] node' "$installer" --versions
echo 'Locked installer failure checks passed'
