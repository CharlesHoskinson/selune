#!/usr/bin/env bash
# Local integration checks. No network, opam switch or installed Jasmin required.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "${scratch:?}"' EXIT
mkdir -p "$scratch/libs" "$scratch/tools" "$scratch/tmp"
export TMPDIR="$scratch/tmp"
cp -a "$repo/libs/crypto_jasmin" "$scratch/libs/"
cp -a "$repo/tools/jasmin" "$scratch/tools/"
cp "$repo/toolchain.lock" "$scratch/"
cd "$scratch/libs/crypto_jasmin"

reject() {
    local pattern=$1
    shift
    if "$@" >"$scratch/log" 2>&1 || ! grep -Fq "$pattern" "$scratch/log"; then
        cat "$scratch/log" >&2
        echo "Expected rejection for $pattern" >&2
        exit 1
    fi
    printf 'Rejected %s\n' "$pattern"
}

make -s inventory >"$scratch/inventory"
jq -e '.artifacts | length == 16' "$scratch/inventory" >/dev/null
find gen -type f -print0 | sort -z | xargs -0 sha256sum >"$scratch/before"
# Simulate a checkout that populated sources after the tracked generated files.
touch jazz/x86_64/*.jazz jazz/aarch64/*.jazz
make -n test JASMINC=must-not-compile >"$scratch/test-plan"
if grep -Eq 'must-not-compile|generate[.]sh' "$scratch/test-plan"; then
    echo "test would regenerate tracked assembly" >&2
    exit 1
fi
mkdir -p rewrite_gate/_build rewrite_gate/.mooncakes
touch rewrite_gate/_build/generated.c rewrite_gate/.mooncakes/fetched.mbt
make -s check-local

# Exercise receipt and staging errors without touching an active compiler job.
printf 'previous result\n' >"$scratch/receipt"
reject 'RECEIPT_EXISTS' make -s repro JASMINC=/bin/false RECEIPT_OUT="$scratch/receipt"
grep -Fxq 'previous result' "$scratch/receipt"
(
    stage=$(mktemp -d /tmp/selune-jasmin-repro-XXXXXXXX)
    trap 'rm -rf "${stage:?}"; rm -f "${stage:?}.lock"' EXIT
    touch "$stage/keep"
    jq --arg dir "$stage/libs/crypto_jasmin" \
        '.repro_closure_v040.canonical_build_env.canonical_build_path = $dir' \
        "$scratch/inventory" >"$scratch/occupied.json"
    reject 'STAGE_OCCUPIED' bash ../../tools/jasmin/verify_raw_repro_v040.sh \
        --root . --manifest "$scratch/occupied.json" --jasminc /bin/false --receipt-out "$scratch/result"
    test -f "$stage/keep"
    jq -e '.verdict=="FAIL" and (.failures|any(startswith("STAGE_OCCUPIED:")))' "$scratch/result" >/dev/null
)
reject 'Compiler mismatch' make -s gen JASMINC=/bin/false
sha256sum --quiet -c "$scratch/before"

# A failed write stays in the private staging directory, even with a compiler
# pinned by this throwaway fixture. Never modify the repository toolchain.
cat >"$scratch/fail-compiler" <<'EOF'
#!/usr/bin/env bash
set -eu
while [[ $# -gt 0 ]]; do
    if [[ $1 == -o ]]; then echo partial >"$2"; echo 'fixture interrupted' >&2; exit 1; fi
    shift
done
exit 2
EOF
chmod +x "$scratch/fail-compiler"
digest=$(sha256sum "$scratch/fail-compiler" | awk '{print $1}')
sed -i "s/^jasminc_binary_sha256_linux_$(uname -m) = .*/jasminc_binary_sha256_linux_$(uname -m) = \"$digest\"/" "$scratch/toolchain.lock"
reject 'fixture interrupted' make -s gen JASMINC="$scratch/fail-compiler"
sha256sum --quiet -c "$scratch/before"
if find "$TMPDIR" -name '.generating.*' -o -name 'generated.*' | grep .; then exit 1; fi

mkdir "$scratch/foreign"
touch "$scratch/foreign/keep"
reject 'unowned directory' make -s clean BUILD_DIR="$scratch/foreign"
test -f "$scratch/foreign/keep"
make -s clean
test -z "$(find "$TMPDIR" -name .selune-jasmin-owner -print -quit)"

mv gen/JASMIN-BUILD.json "$scratch/build"
reject 'JASMIN-BUILD.json' make -s verify-inputs
jq '.artifacts += [.artifacts[0]]' "$scratch/build" >gen/JASMIN-BUILD.json
reject 'duplicate build artifact' make -s verify-inputs
jq '.inputs["csrc/sf_jasmin_abi.h"] = ("0"*64)' "$scratch/build" >gen/JASMIN-BUILD.json
reject 'replacement of a release input' make -s verify-inputs
cp "$scratch/build" gen/JASMIN-BUILD.json
printf '\n' >>gen/JASMIN-MANIFEST.json
reject 'release manifest hash' make -s verify-inputs
echo 'Jasmin build checks passed'
