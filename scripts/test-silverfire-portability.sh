#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch=$(mktemp -d)
trap 'rm -rf "${scratch:?}"' EXIT
mkdir -p "$scratch/home" "$scratch/tmp"
export HOME="$scratch/home" TMPDIR="$scratch/tmp"
unset SELUNE_MCW_BIN SF_VECTORS_JSON P256_SSH_HOST
fail_with() {
  local message=$1
  shift
  if "$@" >"$scratch/error" 2>&1 || ! grep -Fq "$message" "$scratch/error"; then
    cat "$scratch/error" >&2
    echo "Expected failure containing $message" >&2
    exit 1
  fi
}

scripts/silverfire-doctor.sh client cpp jasmin >"$scratch/probe"
grep -Fxq '[client]' "$scratch/probe"
grep -Fxq '[jasmin]' "$scratch/probe"
fail_with 'unknown profile' scripts/silverfire-doctor.sh bogus
fail_with 'MISSING cc' env CC="$scratch/missing" scripts/silverfire-doctor.sh client
fail_with 'MISSING pinned jasminc' env JASMINC=/bin/false scripts/silverfire-doctor.sh generate
fail_with 'SSH_HOST_REQUIRED' bash tools/jasmin/run_huginn_full_wire_p256.sh --mode smoke
fail_with 'SSH_HOST_REQUIRED' bash tools/jasmin/run_huginn_full_wire_p256.sh --mode ssh
fail_with 'SSH_HOST_REQUIRED' bash tools/jasmin/run_huginn_full_wire_p256.sh --mode ssh --host -x
make -s -C libs/crypto_jasmin -n check-p256-full-wire >"$scratch/plan"
grep -Fq -- '--mode "local"' "$scratch/plan"

make -s -C ffi/c BUILD_DIR="$scratch/lib" static
test ! -e "$scratch/lib/libsilverfire.so"
fail_with 'SELUNE_MCW_BIN' make -s -C ffi/c check-worker SELUNE_MCW_BIN=relative
make -s -C ffi/c BUILD_DIR="$scratch/lib" install PREFIX=/opt/pkg DESTDIR="$scratch/stage"
test -L "$scratch/stage/opt/pkg/lib/libsilverfire.so"
export PKG_CONFIG_PATH="$scratch/stage/opt/pkg/lib/pkgconfig" PKG_CONFIG_SYSROOT_DIR="$scratch/stage"
read -ra flags <<<"$(pkg-config --cflags --libs silverfire)"
printf '#include <silverfire.h>\nint main(void) { return sf_abi_version() != SF_ABI_VERSION; }\n' |
  "${CC:-cc}" -x c - -x none "${flags[@]}" -o "$scratch/client"
LD_LIBRARY_PATH="$scratch/stage/opt/pkg/lib" "$scratch/client"

touch "$scratch/lib/other"
make -s -C ffi/c BUILD_DIR="$scratch/lib" clean
test -f "$scratch/lib/other"
test ! -e "$scratch/lib/libsilverfire.a"
# Probe headers separately. A missing feature is unsupported, a failed scan is an error.
if printf '#include <linux/sched.h>\n#ifndef CLONE_AUTOREAP\n#error unsupported\n#endif\n' |
    "${CC:-gcc}" -x c -fsyntax-only - 2>/dev/null; then
  bash libs/silverfire_mt/test/check_sfmt_symbols.sh --neg-control
else
  echo 'UNSUPPORTED worker symbol scan: install Linux headers with CLONE_AUTOREAP' >&2
fi
node --test bindings/wasm-signer/test/browser_image_test.mjs
echo "Silverfire portability checks passed"
