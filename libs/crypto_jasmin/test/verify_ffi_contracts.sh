#!/usr/bin/env bash
# Silverfire T10 Q12-01..Q12-03 FFI Foreign-Contract Manifest Verifier
# Zero Python: pure bash + jq + sha256sum + grep.
# Verifies every declared boundary in libs/crypto_jasmin/ffi_contracts.json
# against the real x86-64 Jasmin export symbols in libs/crypto_jasmin/jazz/x86_64/*.jazz,
# canonical contract_digest parity, provisional initial status, and optional mars1 CLI.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CJ_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
REPO_ROOT="$(cd "${CJ_ROOT}/../.." && pwd)"
MANIFEST="${CJ_ROOT}/ffi_contracts.json"
MARS1_BIN=""

while [ $# -gt 0 ]; do
    case "$1" in
        --manifest)
            MANIFEST="$2"
            shift 2
            ;;
        --mars1)
            MARS1_BIN="$2"
            shift 2
            ;;
        -h|--help)
            echo "Usage: verify_ffi_contracts.sh [--manifest <path>] [--mars1 <mars1-bin>]" >&2
            exit 0
            ;;
        *)
            echo "FAIL: unknown argument '$1'" >&2
            exit 2
            ;;
    esac
done

for cmd in jq sha256sum grep awk; do
    command -v "$cmd" >/dev/null 2>&1 || {
        echo "FAIL: required command '$cmd' not found" >&2
        exit 1
    }
done

test -s "$MANIFEST" || {
    echo "FAIL: missing FFI contracts manifest: $MANIFEST" >&2
    exit 1
}
jq empty "$MANIFEST" >/dev/null 2>&1 || {
    echo "FAIL: invalid JSON in $MANIFEST" >&2
    exit 1
}

schema="$(jq -r '.schema' "$MANIFEST")"
target_arch="$(jq -r '.target_arch' "$MANIFEST")"
jasminc_ver="$(jq -r '.required_jasminc_version' "$MANIFEST")"
count="$(jq -r '.boundaries | length' "$MANIFEST")"

test "$schema" = "silverfire-ffi-contracts/1" || {
    echo "FAIL: expected schema silverfire-ffi-contracts/1, got $schema" >&2
    exit 1
}
test "$target_arch" = "x86-64" || {
    echo "FAIL: expected target_arch x86-64, got $target_arch" >&2
    exit 1
}
test "$jasminc_ver" = "2026.09.1" || {
    echo "FAIL: expected required_jasminc_version 2026.09.1, got $jasminc_ver" >&2
    exit 1
}
test "$count" -ge 1 || {
    echo "FAIL: manifest has zero FFI boundaries" >&2
    exit 1
}

len_pref() {
    local s="$1"
    local n
    n="$(printf '%s' "$s" | wc -c | tr -d ' ')"
    printf '%s:%s\n' "$n" "$s"
}

checked=0
while IFS=$'\t' read -r cname sym jsrc barch abi rep alias_d mem res cdig status is_rel; do
    test -n "$cname" && test -n "$sym" && test -n "$jsrc" || {
        echo "FAIL: empty contract metadata entry" >&2
        exit 1
    }
    test "$barch" = "x86-64" || {
        echo "FAIL: boundary $cname target_arch must be x86-64 (got $barch)" >&2
        exit 1
    }
    test "$status" = "provisional-given" || {
        echo "FAIL: static boundary $cname must start provisional-given (got $status)" >&2
        exit 1
    }
    test "$is_rel" = "false" || {
        echo "FAIL: static boundary $cname must have is_release_obligation=false before EasyCrypt discharge" >&2
        exit 1
    }
    test -n "$abi" && test -n "$rep" && test -n "$alias_d" && test -n "$mem" && test -n "$res" || {
        echo "FAIL: boundary $cname has empty contract field(s)" >&2
        exit 1
    }
    full_jsrc="${REPO_ROOT}/${jsrc}"
    test -s "$full_jsrc" || {
        echo "FAIL: boundary $cname references missing Jasmin source $jsrc" >&2
        exit 1
    }
    grep -Eq "^export fn ${sym}\(" "$full_jsrc" || {
        echo "FAIL: boundary $cname symbol '${sym}' not exported in $jsrc" >&2
        exit 1
    }
    computed_dig="$({
        len_pref "silverfire-foreign-contract-v1"
        len_pref "$cname"
        len_pref "$sym"
        len_pref "$barch"
        len_pref "$abi"
        len_pref "$rep"
        len_pref "$alias_d"
        len_pref "$mem"
        len_pref "$res"
    } | sha256sum | awk '{print $1}')"
    if [ "$computed_dig" != "$cdig" ]; then
        echo "FAIL: boundary $cname contract_digest mismatch (got=${cdig} want=${computed_dig})" >&2
        exit 1
    fi
    checked=$((checked + 1))
done < <(jq -r '.boundaries[] | [
    .contract_name,
    .symbol_name,
    .jasmin_source,
    .target_arch,
    .contract.abi_calling_convention,
    .contract.representation_layout,
    .contract.alias_discipline,
    .contract.memory_footprint,
    .contract.result_contract,
    .contract_digest,
    .status,
    (.is_release_obligation | tostring)
] | @tsv' "$MANIFEST")

if [ -n "$MARS1_BIN" ]; then
    "$MARS1_BIN" check-ffi-contracts --manifest "$MANIFEST" --format json >/dev/null
fi

echo "PASS [crypto_jasmin Q12 FFI contracts] ${checked}/${count} real x86-64 Jasmin export boundaries verified (provisional-given, digests & .jazz symbols match)"
