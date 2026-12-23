#!/usr/bin/env bash
# Probe the selected build only. Never install tools, contact a host or issue a receipt.
set -euo pipefail
cd "$(dirname "$0")/.."
list=SILVERFIRE-DEPENDENCIES.json
command -v jq >/dev/null || { echo 'The dependency checker needs jq.' >&2; exit 2; }
if [[ ${1:-} == --list ]]; then jq -r '.profiles | keys[]' "$list"; exit; fi
if (($# == 0)); then set -- client worker; fi
os=$(uname -s)
arch=$(uname -m)
[[ $arch != arm64 ]] || arch=aarch64
echo "System $os $arch, kernel $(uname -r)"
scratch=$(mktemp -d "${TMPDIR:-/tmp}/silverfire-doctor.XXXXXXXX")
trap 'rm -rf "${scratch:?}"' EXIT
jq -er --args '
  .profiles as $p |
  def expand($seen):
    . as $name |
    if ($p|has($name)|not) then error("unknown profile: "+$name)
    elif ($seen|index($name)) then error("cyclic profile: "+$name)
    else $name, ($p[$name].extends[]? | expand($seen+[$name])) end;
  [$ARGS.positional[] | expand([])] | unique[] as $name |
  "profile \($name)", ($p[$name].commands[] | "command \(.)"),
  ($p[$name].requires[] | "requires \(.)"), ($p[$name].runtime[]? | "runtime \(.)")
' "$@" <"$list" >"$scratch/checks" || exit 2
failed=0
missing() { printf 'MISSING %s\n' "$*" >&2; failed=1; }
declare -A seen=()
while read -r kind item; do
  case "$kind" in
    profile) echo "[$item]" ;;
    command)
      if [[ ${seen[$item]:-} ]]; then continue; fi
      seen[$item]=1
      case "$item" in
        cc) exe=${CC:-cc} ;;
        clang) exe=${CC:-clang} ;;
        c++) exe=${CXX:-c++} ;;
        ar) exe=${AR:-ar} ;;
        nm) exe=${NM:-nm} ;;
        jasminc) exe=${JASMINC:-jasminc} ;;
        jasmin-ct) exe=${JASMIN_CT:-jasmin-ct} ;;
        jasmin-checksafety) exe=${JASMIN_SAFETY:-jasmin-checksafety} ;;
        cbmc) exe=${CBMC:-cbmc} ;;
        bitwuzla) exe=${BITWUZLA_BIN:-${SELUNE_BITWUZLA_BIN:-}} ;;
        *) exe=$item ;;
      esac
      if path=$(type -P -- "$exe") && [[ -f $path && -x $path ]]; then
        printf '  %s = %s\n' "$item" "$path"
      else missing "$item (${exe:-set BITWUZLA_BIN})"; fi ;;
    *) printf '  %s %s\n' "$kind" "$item" ;;
  esac
done <"$scratch/checks"
selected() { grep -Fxq "profile $1" "$scratch/checks"; }
lock() { awk -F'"' -v key="$1" '$1 == key " = " {print $2; exit}' toolchain.lock; }
if selected client || selected worker || selected rust || selected jasmin; then
  [[ $os == Linux ]] || missing "Linux for the selected native build"
fi
if selected client || selected rust; then
  "${CC:-cc}" -std=c11 -pthread -x c - -o "$scratch/client" <<'C' || missing "C11 and POSIX threads"
#include <pthread.h>
int main(void) { return pthread_equal(pthread_self(), pthread_self()) ? 0 : 1; }
C
fi
if selected cpp; then
  printf '#include <span>\n' | "${CXX:-c++}" -std=c++20 -x c++ -fsyntax-only - || missing "C++20"
fi
if selected interop; then
  "${CC:-clang}" -std=c11 -x c - -lcrypto -lgcrypt -lhogweed -lnettle -lgmp -o "$scratch/interop" <<'C' || missing "OpenSSL, libgcrypt, Hogweed, Nettle and GMP"
#include <openssl/evp.h>
#include <gcrypt.h>
#include <nettle/ecdsa.h>
#include <gmp.h>
int main(void) { return 0; }
C
fi
if selected worker; then
  for tool in moon moonc; do
    expected=$(lock "$tool")
    if [[ $tool == moonc ]]; then actual=$(moonc -v 2>/dev/null || true)
    else actual=$(moon version 2>/dev/null || true); fi
    [[ -n $expected && $actual == *"$expected"* ]] || missing "$tool $expected (found $actual)"
  done
  "${CC:-cc}" -std=c11 -fsyntax-only -x c - <<'C' || missing "Linux headers with CLONE_AUTOREAP (worker)"
#include <linux/sched.h>
_Static_assert(CLONE_AUTOREAP == (1ULL << 34), "CLONE_AUTOREAP");
C
fi
if selected web; then
  node -e 'process.exit(Number(process.versions.node.split(".")[0]) >= 22 ? 0 : 1)' || missing "Node.js >=22"
fi
if selected browser; then
  (cd bindings/wasm-signer && node --input-type=module -e '
    import fs from "node:fs";
    if (!fs.statSync(new URL(import.meta.resolve(process.env.PLAYWRIGHT_MODULE || "playwright"))).isFile()) process.exit(1);
  ') ||
    missing "Playwright module"
  expected=$(jq -r '.hostPlatform | "\(.platform)-\(.arch)"' bindings/wasm-signer/chromium-runtime-lock.json)
  echo "  Browser timing lock targets $expected. Run the timing checks separately."
fi
if selected native; then
  [[ $arch == x86_64 || $arch == aarch64 ]] || missing "native Jasmin target for $arch"
  for lib in crypto secp256k1; do
    flags=()
    libs=(-l"$lib")
    if [[ $lib == crypto ]]; then header=openssl/evp.h
    else
      header=secp256k1.h
      read -ra flags <<<"${SECP256K1_CFLAGS-$(${PKG_CONFIG:-pkg-config} --cflags libsecp256k1 2>/dev/null || true)}"
      read -ra libs <<<"${SECP256K1_LIBS-$(${PKG_CONFIG:-pkg-config} --libs libsecp256k1 2>/dev/null || echo -lsecp256k1)}"
    fi
    printf '#include <%s>\nint main(void){return 0;}\n' "$header" >"$scratch/link.c"
    "${CC:-clang}" "${flags[@]}" "$scratch/link.c" "${libs[@]}" -o "$scratch/link" ||
      missing "development headers and library for lib$lib"
  done
fi
if selected generate; then
  pin=$(lock "jasminc_binary_sha256_linux_$arch")
  if exe=$(type -P -- "${JASMINC:-jasminc}") && [[ $pin =~ ^[0-9a-f]{64}$ ]] &&
    [[ $(sha256sum "$exe" | cut -d' ' -f1) == "$pin" ]]; then echo '  compiler digest matches'
  else missing "pinned jasminc for $arch"; fi
fi
echo 'Only command availability and the listed build probes were checked. Run the selected tests before deployment.'
exit "$failed"
