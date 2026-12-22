#!/usr/bin/env bash
# Silverfire v0.4.0 Strict Jasmin Reproducibility & Build-Input Closure Gate (SFC-012)
#
# Enforces:
#   - Exact OCaml compiler version pin (5.3.0) in both live ELF jasminc binary & opam lock/export
#   - Exact opam switch export / lock digest pin (64-hex SHA-256, fail-closed if missing/null)
#   - Exact jasminc 2026.09.0 ELF binary SHA-256 pin
#   - Identical canonical build path & deterministic environment (LC_ALL=C, LANG=C, TZ=UTC, OCAMLRUNPARAM unset)
#   - Strict N/N (9/9 baseline or (9+K)/(9+K) with ARM64 targets) raw byte identity across:
#       rebuild #1 == rebuild #2 == committed .s == manifest muninn SHA-256 == manifest huginn SHA-256
#   - ZERO host-pinned exceptions and ZERO normalized-diff fallbacks
#
# Zero Python: bash + jq + sha256sum + cmp + strings + flock + od.
set -euo pipefail

usage() {
    cat >&2 <<'EOF'
Usage:
  verify_raw_repro_v040.sh [options]

Options:
  --root <dir>             Path to libs/crypto_jasmin (default: <repo>/libs/crypto_jasmin)
  --manifest <file>        Path to JASMIN-MANIFEST.json (default: <root>/gen/JASMIN-MANIFEST.json)
  --jasminc <path>         Path to jasminc executable (default: command -v jasminc)
  --ocamlc <path>          Optional path to ocamlc executable to cross-check version
  --opam-export <file>     Path to pinned opam switch export or C03 lock file
  --canonical-path <dir>   Expected canonical build path (must match manifest pin)
  --host-key <key>         Manifest host key (muninn_aarch64 | huginn_x86_64; auto-detected)
  --receipt-out <file>     Write structured JSON verification receipt to <file>
  --allow-per-host-only    Report per-host 2-rebuild determinism diagnostics (still exits non-zero
                           if strict SFC-012 gate fails; never admits a failing strict gate)
  --help                   Show this help
EOF
    exit 2
}

require_cmd() {
    command -v "$1" >/dev/null 2>&1 || {
        echo "FAIL [MISSING_TOOL]: required command '$1' not found" >&2
        exit 1
    }
}

is_sha256_hex() {
    [[ "$1" =~ ^[0-9a-f]{64}$ ]]
}

file_sha256() {
    sha256sum "$1" | awk '{print $1}'
}

is_elf_binary() {
    local magic
    magic="$(od -An -tx1 -N4 "$1" 2>/dev/null | tr -d ' \n\r\t')"
    [ "$magic" = "7f454c46" ]
}

extract_embedded_ocaml_version() {
    local bin="$1"
    # OCaml Stdlib__Sys embeds Sys.ocaml_version immediately between
    # "Stdlib.at_exit" and "Stdlib.Sys.Break" in native binaries.
    local ver
    ver="$(strings "$bin" 2>/dev/null | awk '
        prev2 == "Stdlib.at_exit" && $0 == "Stdlib.Sys.Break" && prev1 ~ /^[0-9]+\.[0-9]+\.[0-9]+/ {
            print prev1; found=1; exit
        }
        { prev2 = prev1; prev1 = $0 }
        END { if (!found) exit 1 }
    ' || true)"
    if [ -n "$ver" ]; then
        printf '%s\n' "$ver"
        return 0
    fi
    # Fallback: opam switch build path embedded in debug/compiler strings
    ver="$(strings "$bin" 2>/dev/null | grep -oE 'ocaml-base-compiler\.[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 | sed 's/^ocaml-base-compiler\.//' || true)"
    printf '%s\n' "$ver"
}

parse_opam_lock_versions() {
    local lock_file="$1"
    local host_key="$2"
    local ocaml_ver=""
    local jasmin_ver=""

    if jq empty "$lock_file" >/dev/null 2>&1; then
        local short_hk="${host_key%%_*}"
        ocaml_ver="$(jq -r --arg hk "$host_key" --arg shk "$short_hk" '
            .hosts[$hk].ocaml_compiler_version
            // .hosts[$hk].ocaml_version
            // .hosts[$shk].active_jasmin_install.detected_ocaml_runtime_version
            // .hosts[$shk].ocaml_version
            // .target_closure.ocaml_version
            // .ocaml_compiler_version
            // .ocaml_version
            // empty
        ' "$lock_file")"
        jasmin_ver="$(jq -r --arg hk "$host_key" --arg shk "$short_hk" '
            .hosts[$hk].jasmin_version
            // .hosts[$shk].active_jasmin_install.jasmin_version
            // .target_closure.jasmin_version
            // .jasmin_version
            // empty
        ' "$lock_file")"
    else
        # Standard `opam switch export` syntax:
        #   "ocaml-base-compiler.5.3.0"  OR  "ocaml-base-compiler" {== "5.3.0"}
        ocaml_ver="$(grep -oE '"ocaml-base-compiler(\.[0-9]+\.[0-9]+\.[0-9]+|" *\{== *"[0-9]+\.[0-9]+\.[0-9]+")' "$lock_file" | head -n 1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)"
        jasmin_ver="$(grep -oE '"jasmin(\.[0-9]+\.[0-9]+\.[0-9]+|" *\{== *"[0-9]+\.[0-9]+\.[0-9]+")' "$lock_file" | head -n 1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)"
    fi
    printf '%s\t%s\n' "${ocaml_ver:-__EMPTY__}" "${jasmin_ver:-__EMPTY__}"
}

require_cmd jq
require_cmd sha256sum
require_cmd awk
require_cmd cmp
require_cmd strings
require_cmd od
require_cmd flock
require_cmd readlink

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

ROOT_DIR="${REPO_ROOT}/libs/crypto_jasmin"
MANIFEST_PATH=""
JASMINC_BIN="${JASMINC:-}"
OCAMLC_BIN=""
OPAM_EXPORT_PATH="${JASMIN_OPAM_EXPORT:-}"
CANONICAL_PATH_OVERRIDE=""
HOST_KEY=""
RECEIPT_OUT=""
DIAG_PER_HOST=0

while [ $# -gt 0 ]; do
    case "$1" in
        --root)
            [ $# -ge 2 ] || usage
            ROOT_DIR="$2"
            shift 2
            ;;
        --manifest)
            [ $# -ge 2 ] || usage
            MANIFEST_PATH="$2"
            shift 2
            ;;
        --jasminc)
            [ $# -ge 2 ] || usage
            JASMINC_BIN="$2"
            shift 2
            ;;
        --ocamlc)
            [ $# -ge 2 ] || usage
            OCAMLC_BIN="$2"
            shift 2
            ;;
        --opam-export)
            [ $# -ge 2 ] || usage
            OPAM_EXPORT_PATH="$2"
            shift 2
            ;;
        --canonical-path)
            [ $# -ge 2 ] || usage
            CANONICAL_PATH_OVERRIDE="$2"
            shift 2
            ;;
        --host-key)
            [ $# -ge 2 ] || usage
            HOST_KEY="$2"
            shift 2
            ;;
        --receipt-out)
            [ $# -ge 2 ] || usage
            RECEIPT_OUT="$2"
            shift 2
            ;;
        --allow-per-host-only)
            DIAG_PER_HOST=1
            shift
            ;;
        --help|-h)
            usage
            ;;
        *)
            echo "FAIL: unknown argument '$1'" >&2
            usage
            ;;
    esac
done

if [[ -n "$RECEIPT_OUT" && ( -e "$RECEIPT_OUT" || -L "$RECEIPT_OUT" ) ]]; then
    echo "FAIL [RECEIPT_EXISTS]: choose a fresh path, preserving $RECEIPT_OUT" >&2
    exit 1
fi
ROOT_DIR="$(cd "$ROOT_DIR" && pwd)"
if [ -z "$MANIFEST_PATH" ]; then
    MANIFEST_PATH="${ROOT_DIR}/gen/JASMIN-MANIFEST.json"
fi

if [ -z "$JASMINC_BIN" ]; then
    JASMINC_BIN="$(PATH="$HOME/.local/bin:$HOME/.local/opt/jasmin-2026.09.0/bin:$PATH" command -v jasminc || true)"
fi

HOST_ARCH="$(uname -m)"
OBSERVED_HOST="$(uname -n)"
if [ -z "$HOST_KEY" ]; then
    case "$HOST_ARCH" in
        aarch64) HOST_KEY="muninn_aarch64" ;;
        x86_64)  HOST_KEY="huginn_x86_64" ;;
        *)
            echo "FAIL [UNSUPPORTED_HOST_ARCH]: unmapped host arch '${HOST_ARCH}'; pass --host-key explicitly" >&2
            exit 1
            ;;
    esac
fi

FAILURES=()
add_failure() {
    local code="$1"
    local msg="$2"
    FAILURES+=("${code}: ${msg}")
    echo "FAIL [${code}]: ${msg}" >&2
}

# Compose the current build only for the repository manifest. Standalone
# manifests (including test fixtures) still undergo the complete strict checks.
BUILD_MANIFEST=""
if [[ -e "$ROOT_DIR/gen/JASMIN-BUILD.json" && "$MANIFEST_PATH" -ef "$ROOT_DIR/gen/JASMIN-MANIFEST.json" ]]; then
    BUILD_MANIFEST=$(mktemp)
    trap 'rm -f "${BUILD_MANIFEST:?}"' EXIT
    bash "$SCRIPT_DIR/build_manifest.sh" "$ROOT_DIR" > "$BUILD_MANIFEST"
    MANIFEST_PATH="$BUILD_MANIFEST"
fi
# 1. Manifest presence and strict v0.4.0 policy validation
if [ ! -s "$MANIFEST_PATH" ]; then
    echo "FAIL [MANIFEST_MISSING]: missing manifest ${MANIFEST_PATH}" >&2
    exit 1
fi
if ! jq empty "$MANIFEST_PATH" >/dev/null 2>&1; then
    echo "FAIL [MANIFEST_INVALID_JSON]: invalid JSON in ${MANIFEST_PATH}" >&2
    exit 1
fi

if ! jq -e '
    (.repro_closure_v040 | type == "object") and
    (.repro_closure_v040.strict_raw_byte_parity_required == true) and
    (.repro_closure_v040.allow_host_pinned_exceptions == false) and
    (.repro_closure_v040.allow_normalized_diff_fallback == false) and
    ((.repro_closure_v040.required_rebuilds_per_host // 0) >= 2) and
    (.repro_closure_v040.required_toolchain.ocaml_compiler_version == "5.3.0") and
    (.repro_closure_v040.required_toolchain.jasmin_version == "2026.09.0") and
    (.repro_closure_v040.canonical_build_env.lc_all == "C") and
    (.repro_closure_v040.canonical_build_env.lang == "C") and
    (.repro_closure_v040.canonical_build_env.tz == "UTC") and
    (.repro_closure_v040.canonical_build_env.ocamlrunparam == "") and
    ((.artifacts | length) >= 9)
' "$MANIFEST_PATH" >/dev/null; then
    add_failure "MANIFEST_POLICY_INVALID" "repro_closure_v040 must enforce strict_raw_byte_parity_required=true, allow_host_pinned_exceptions=false, allow_normalized_diff_fallback=false, OCaml 5.3.0, jasminc 2026.09.0, deterministic C/UTC env (OCAMLRUNPARAM empty), and >=9 artifacts"
fi

REQ_OCAML_VER="$(jq -r '.repro_closure_v040.required_toolchain.ocaml_compiler_version // ""' "$MANIFEST_PATH")"
REQ_JASMIN_VER="$(jq -r '.repro_closure_v040.required_toolchain.jasmin_version // ""' "$MANIFEST_PATH")"
REQ_REBUILDS="$(jq -r '.repro_closure_v040.required_rebuilds_per_host // 2' "$MANIFEST_PATH")"
MANIFEST_CANONICAL_PATH="$(jq -r '.repro_closure_v040.canonical_build_env.canonical_build_path // ""' "$MANIFEST_PATH")"
SOURCE_DATE_EPOCH_VAL="$(jq -r '.repro_closure_v040.canonical_build_env.source_date_epoch // 1764720000' "$MANIFEST_PATH")"
PINNED_JASMINC_SHA="$(jq -r --arg hk "$HOST_KEY" '.repro_closure_v040.required_toolchain.hosts[$hk].pinned_ocaml530_jasminc_sha256 // ""' "$MANIFEST_PATH")"
PINNED_OPAM_SHA="$(jq -r --arg hk "$HOST_KEY" '.repro_closure_v040.required_toolchain.hosts[$hk].pinned_opam_switch_export_sha256 // ""' "$MANIFEST_PATH")"
HOST_REQ_OCAML="$(jq -r --arg hk "$HOST_KEY" '.repro_closure_v040.required_toolchain.hosts[$hk].required_ocaml_version // ""' "$MANIFEST_PATH")"
MANIFEST_OPAM_LOCK_REL="$(jq -r '.repro_closure_v040.required_toolchain.opam_lock_manifest // ""' "$MANIFEST_PATH")"

if [ "$HOST_REQ_OCAML" != "$REQ_OCAML_VER" ] || [ "$HOST_REQ_OCAML" != "5.3.0" ]; then
    add_failure "OCAML_VERSION_MISMATCH" "host '${HOST_KEY}' required_ocaml_version='${HOST_REQ_OCAML}' does not match pinned '${REQ_OCAML_VER}' (expected 5.3.0)"
fi

# 2. Canonical build path check
CANONICAL_BUILD_PATH="$MANIFEST_CANONICAL_PATH"
if [ -n "$CANONICAL_PATH_OVERRIDE" ]; then
    if [ "$CANONICAL_PATH_OVERRIDE" != "$MANIFEST_CANONICAL_PATH" ]; then
        add_failure "CANONICAL_PATH_MISMATCH" "canonical path override '${CANONICAL_PATH_OVERRIDE}' differs from manifest pin '${MANIFEST_CANONICAL_PATH}'"
    fi
    CANONICAL_BUILD_PATH="$CANONICAL_PATH_OVERRIDE"
fi

case "$CANONICAL_BUILD_PATH" in
    /tmp/*|/mnt/ai-scratch/*)
        case "$CANONICAL_BUILD_PATH" in
            *..*)
                add_failure "CANONICAL_PATH_MISMATCH" "canonical_build_path must not contain '..': '${CANONICAL_BUILD_PATH}'"
                ;;
        esac
        ;;
    *)
        add_failure "CANONICAL_PATH_MISMATCH" "canonical_build_path must be an absolute path under /tmp/ or /mnt/ai-scratch/: '${CANONICAL_BUILD_PATH}'"
        ;;
esac

# 3. Live jasminc binary check (ELF + version + SHA-256 + embedded OCaml version)
JASMINC_REAL=""
JASMINC_SHA_ACTUAL=""
JASMINC_VER_ACTUAL=""
OBSERVED_OCAML_VER=""

if [ -z "$JASMINC_BIN" ] || [ ! -x "$JASMINC_BIN" ]; then
    add_failure "JASMINC_MISSING" "jasminc binary not found or not executable: '${JASMINC_BIN}'"
else
    JASMINC_REAL="$(readlink -f "$JASMINC_BIN")"
    if ! is_elf_binary "$JASMINC_REAL"; then
        add_failure "JASMINC_NOT_ELF" "jasminc '${JASMINC_REAL}' is not a genuine ELF executable"
    fi
    JASMINC_SHA_ACTUAL="$(file_sha256 "$JASMINC_REAL")"
    if ! is_sha256_hex "$PINNED_JASMINC_SHA"; then
        add_failure "JASMINC_SHA256_MISMATCH" "manifest pinned_ocaml530_jasminc_sha256 for '${HOST_KEY}' is unpinned/invalid ('${PINNED_JASMINC_SHA}')"
    elif [ "$JASMINC_SHA_ACTUAL" != "$PINNED_JASMINC_SHA" ]; then
        add_failure "JASMINC_SHA256_MISMATCH" "jasminc SHA-256 mismatch on '${HOST_KEY}' (got=${JASMINC_SHA_ACTUAL} want=${PINNED_JASMINC_SHA})"
    fi

    JASMINC_VER_ACTUAL="$("$JASMINC_REAL" -version 2>&1 | head -n 1 || true)"
    if [[ "$JASMINC_VER_ACTUAL" != *"Jasmin Compiler ${REQ_JASMIN_VER}"* ]]; then
        add_failure "JASMINC_VERSION_MISMATCH" "jasminc -version returned '${JASMINC_VER_ACTUAL}', expected 'Jasmin Compiler ${REQ_JASMIN_VER}'"
    fi

    OBSERVED_OCAML_VER="$(extract_embedded_ocaml_version "$JASMINC_REAL")"
    if [ -z "$OBSERVED_OCAML_VER" ]; then
        add_failure "OCAML_VERSION_MISMATCH" "unable to extract embedded OCaml Sys.ocaml_version from '${JASMINC_REAL}'"
    elif [ "$OBSERVED_OCAML_VER" != "$REQ_OCAML_VER" ]; then
        add_failure "OCAML_VERSION_MISMATCH" "jasminc binary on '${HOST_KEY}' was built with OCaml '${OBSERVED_OCAML_VER}', expected '${REQ_OCAML_VER}'"
    fi
fi

# Cross-check ocamlc if explicitly supplied or installed on PATH
if [ -n "$OCAMLC_BIN" ]; then
    if [ ! -x "$OCAMLC_BIN" ]; then
        add_failure "OCAML_VERSION_MISMATCH" "specified ocamlc is not executable: '${OCAMLC_BIN}'"
    else
        ocamlc_ver="$("$OCAMLC_BIN" -version 2>&1 | head -n 1 | tr -d '[:space:]' || true)"
        if [ "$ocamlc_ver" != "$REQ_OCAML_VER" ]; then
            add_failure "OCAML_VERSION_MISMATCH" "ocamlc -version returned '${ocamlc_ver}', expected '${REQ_OCAML_VER}'"
        fi
    fi
fi

# 4. Opam switch export / lock digest check
RESOLVED_OPAM_LOCK=""
OPAM_LOCK_SHA_ACTUAL=""
OPAM_LOCK_OCAML_VER=""
OPAM_LOCK_JASMIN_VER=""

if [ -n "$OPAM_EXPORT_PATH" ]; then
    RESOLVED_OPAM_LOCK="$OPAM_EXPORT_PATH"
elif [ -n "$MANIFEST_OPAM_LOCK_REL" ]; then
    if [[ "$MANIFEST_OPAM_LOCK_REL" = /* ]]; then
        RESOLVED_OPAM_LOCK="$MANIFEST_OPAM_LOCK_REL"
    else
        RESOLVED_OPAM_LOCK="${REPO_ROOT}/${MANIFEST_OPAM_LOCK_REL}"
    fi
fi

if ! is_sha256_hex "$PINNED_OPAM_SHA"; then
    add_failure "OPAM_LOCK_MISMATCH" "manifest pinned_opam_switch_export_sha256 for '${HOST_KEY}' is unpinned/invalid ('${PINNED_OPAM_SHA}')"
elif [ -z "$RESOLVED_OPAM_LOCK" ] || [ ! -s "$RESOLVED_OPAM_LOCK" ]; then
    add_failure "OPAM_LOCK_MISSING" "pinned opam switch export/lock file missing or empty: '${RESOLVED_OPAM_LOCK}'"
else
    OPAM_LOCK_SHA_ACTUAL="$(file_sha256 "$RESOLVED_OPAM_LOCK")"
    if [ "$OPAM_LOCK_SHA_ACTUAL" != "$PINNED_OPAM_SHA" ]; then
        add_failure "OPAM_LOCK_MISMATCH" "opam switch export/lock SHA-256 mismatch (got=${OPAM_LOCK_SHA_ACTUAL} want=${PINNED_OPAM_SHA})"
    else
        IFS=$'\t' read -r OPAM_LOCK_OCAML_VER OPAM_LOCK_JASMIN_VER < <(parse_opam_lock_versions "$RESOLVED_OPAM_LOCK" "$HOST_KEY")
        [ "$OPAM_LOCK_OCAML_VER" = "__EMPTY__" ] && OPAM_LOCK_OCAML_VER=""
        [ "$OPAM_LOCK_JASMIN_VER" = "__EMPTY__" ] && OPAM_LOCK_JASMIN_VER=""
        if [ "$OPAM_LOCK_OCAML_VER" != "$REQ_OCAML_VER" ]; then
            add_failure "OCAML_VERSION_MISMATCH" "opam lock '${RESOLVED_OPAM_LOCK}' pins OCaml '${OPAM_LOCK_OCAML_VER}', expected '${REQ_OCAML_VER}'"
        fi
        if [ "$OPAM_LOCK_JASMIN_VER" != "$REQ_JASMIN_VER" ]; then
            add_failure "JASMINC_VERSION_MISMATCH" "opam lock '${RESOLVED_OPAM_LOCK}' pins jasmin '${OPAM_LOCK_JASMIN_VER}', expected '${REQ_JASMIN_VER}'"
        fi
        if jq empty "$RESOLVED_OPAM_LOCK" >/dev/null 2>&1; then
            if jq -e 'has("dual_host_ocaml530_jasmin_aligned") and (.dual_host_ocaml530_jasmin_aligned != true)' "$RESOLVED_OPAM_LOCK" >/dev/null 2>&1; then
                add_failure "OCAML_VERSION_MISMATCH" "C03 JSON lock '${RESOLVED_OPAM_LOCK}' reports dual_host_ocaml530_jasmin_aligned=false"
            fi
        fi
    fi
fi

# 5. Exact unique target inventory check (R1-#12 / SFC-012) BEFORE comparing bytes:
#    Require exact unique set equality against the pinned baseline 9 target IDs PLUS
#    all registered ARMv8-A .jazz source targets under ${ROOT_DIR}/jazz/aarch64/
#    (plus any committed gen/aarch64/*.s or jazz/x86_64/*.jazz sources so dropping
#    any target from JASMIN-MANIFEST.json ALWAYS fails closed).
BASELINE_9_IDS_JSON='[
  "secp256k1_fp_x86_64",
  "secp256k1_fn_x86_64",
  "sfj_arm_leaves_armv8a",
  "p256_fp_mont_x86_64",
  "p256_fn_mont_x86_64",
  "secp256k1_point_pub_x86_64",
  "secp256k1_point_ct_x86_64",
  "p256_point_pub_x86_64",
  "p256_point_ct_x86_64"
]'

DISCOVERED_EXTRA_IDS_JSON="$(
    shopt -s nullglob
    {
        for f in "${ROOT_DIR}/jazz/aarch64/"*.jazz; do
            printf '%s_armv8a\n' "$(basename "$f" .jazz)"
        done
        for f in "${ROOT_DIR}/gen/aarch64/"*.s; do
            printf '%s_armv8a\n' "$(basename "$f" .s)"
        done
        for f in "$ROOT_DIR/gen/x86_64/"*.s; do
            printf '%s_x86_64\n' "$(basename "$f" .s)"
        done
        for f in "$ROOT_DIR/jazz/x86_64/"*.jazz; do
            printf '%s_x86_64\n' "$(basename "$f" .jazz)"
        done
    } | jq -R -s 'split("\n") | map(select(length > 0)) | sort | unique'
)"

EXPECTED_TARGET_IDS_JSON="$(jq -n \
    --argjson base "$BASELINE_9_IDS_JSON" \
    --argjson disc "$DISCOVERED_EXTRA_IDS_JSON" \
    '($base + $disc) | sort | unique')"
EXPECTED_TOTAL_TARGETS="$(printf '%s' "$EXPECTED_TARGET_IDS_JSON" | jq 'length')"

INVENTORY_EXACT_MATCH=true
DUP_IDS="$(jq -r '
    [ .artifacts[].id ] | group_by(.) | map(select(length > 1) | .[0]) | join(",")
' "$MANIFEST_PATH")"
if [ -n "$DUP_IDS" ]; then
    add_failure "TARGET_INVENTORY_MISMATCH" "manifest contains duplicate artifact ID(s): ${DUP_IDS}"
    INVENTORY_EXACT_MATCH=false
fi

DUP_SRCS="$(jq -r '
    [ .artifacts[].source ] | group_by(.) | map(select(length > 1) | .[0]) | join(",")
' "$MANIFEST_PATH")"
if [ -n "$DUP_SRCS" ]; then
    add_failure "TARGET_INVENTORY_MISMATCH" "manifest contains duplicate source path(s): ${DUP_SRCS}"
    INVENTORY_EXACT_MATCH=false
fi

DUP_ASMS="$(jq -r '
    [ .artifacts[].generated_asm ] | group_by(.) | map(select(length > 1) | .[0]) | join(",")
' "$MANIFEST_PATH")"
if [ -n "$DUP_ASMS" ]; then
    add_failure "TARGET_INVENTORY_MISMATCH" "manifest contains duplicate generated_asm path(s): ${DUP_ASMS}"
    INVENTORY_EXACT_MATCH=false
fi

MISSING_TARGET_IDS="$(jq -r --argjson want "$EXPECTED_TARGET_IDS_JSON" '
    ([ .artifacts[].id ] | unique) as $got |
    ($want - $got) | join(",")
' "$MANIFEST_PATH")"
if [ -n "$MISSING_TARGET_IDS" ]; then
    add_failure "TARGET_INVENTORY_MISMATCH" "manifest missing required target ID(s): ${MISSING_TARGET_IDS} (expected exact unique set of ${EXPECTED_TOTAL_TARGETS} targets = pinned 9 baseline + registered ARMv8-A targets)"
    INVENTORY_EXACT_MATCH=false
fi

EXTRA_TARGET_IDS="$(jq -r --argjson want "$EXPECTED_TARGET_IDS_JSON" '
    ([ .artifacts[].id ] | unique) as $got |
    ($got - $want) | join(",")
' "$MANIFEST_PATH")"
if [ -n "$EXTRA_TARGET_IDS" ]; then
    add_failure "TARGET_INVENTORY_MISMATCH" "manifest contains unregistered extra target ID(s): ${EXTRA_TARGET_IDS}"
    INVENTORY_EXACT_MATCH=false
fi

# Bind the path, architecture and exact compiler options on both backends.
if ! jq -e -f "$SCRIPT_DIR/validate_targets.jq" "$MANIFEST_PATH" >/dev/null; then
    add_failure "TARGET_INVENTORY_MISMATCH" "invalid artifact path, architecture or compiler flags"
    INVENTORY_EXACT_MATCH=false
fi

# 6. Stage canonical build path & run strict N/N dual-rebuild raw byte parity check
TOTAL_TARGETS="$(jq -r '.artifacts | length' "$MANIFEST_PATH")"
STRICT_MATCHED=0
PER_HOST_DET_MATCHED=0
RESULTS_TMP="$(mktemp)"

STAGE_ROOT=""
LOCK_FD_OPEN=0
cleanup() {
    if [ -n "$STAGE_ROOT" ]; then
        case "$STAGE_ROOT" in
            /tmp/selune-jasmin-repro-*|/mnt/ai-scratch/selune-jasmin-repro-*)
                rm -rf "${STAGE_ROOT:?}"
                ;;
        esac
    fi
    rm -f "${RESULTS_TMP:?}"
    if [[ -n "$BUILD_MANIFEST" ]]; then rm -f "${BUILD_MANIFEST:?}"; fi
    if [ "$LOCK_FD_OPEN" -eq 1 ]; then
        exec 9>&- || true
    fi
}
trap cleanup EXIT

CANONICAL_READY=0
if [[ "$CANONICAL_BUILD_PATH" != "$MANIFEST_CANONICAL_PATH" ||
      ! "$CANONICAL_BUILD_PATH" =~ ^(/tmp|/mnt/ai-scratch)/selune-jasmin-repro-[A-Za-z0-9_-]+/libs/crypto_jasmin$ ]]; then
    add_failure "CANONICAL_PATH_MISMATCH" "refusing to stage outside the exact canonical directory"
elif [ "$INVENTORY_EXACT_MATCH" = "true" ] && [ -n "$JASMINC_REAL" ] && [ -x "$JASMINC_REAL" ]; then
    stage=${CANONICAL_BUILD_PATH%/libs/crypto_jasmin}
    exec 9>>"$stage.lock"
    LOCK_FD_OPEN=1
    flock -x 9
    # Never delete another run’s directory, even after an interrupted build.
    if mkdir -m 700 "$stage"; then
        STAGE_ROOT=$stage
        mkdir -p "$CANONICAL_BUILD_PATH" "$stage/home" "$stage/out1" "$stage/out2"
        cp -a "$ROOT_DIR/jazz" "$CANONICAL_BUILD_PATH/jazz"
        CANONICAL_READY=1
    else
        add_failure "STAGE_OCCUPIED" "staging directory unavailable or occupied: $stage"
    fi
fi

SAFE_PATH="/usr/bin:/bin"
if [ -n "$JASMINC_REAL" ]; then
    SAFE_PATH="$(dirname "$JASMINC_REAL"):${SAFE_PATH}"
fi

unmask_empty() {
    if [ "$1" = "__EMPTY__" ]; then
        printf ''
    else
        printf '%s' "$1"
    fi
}

if [ "$INVENTORY_EXACT_MATCH" = "true" ]; then
while IFS=$'\t' read -r art_id target_arch src src_sha asm muninn_sha huginn_sha dual_ident flags compile_cmd; do
    muninn_sha="$(unmask_empty "$muninn_sha")"
    huginn_sha="$(unmask_empty "$huginn_sha")"
    flags="$(unmask_empty "$flags")"
    compile_cmd="$(unmask_empty "$compile_cmd")"
    if [ -z "$flags" ]; then
        # Extract flags cleanly from compile_cmd ("jasminc <flags> -o <dst> <src>")
        flags="$(printf '%s' "$compile_cmd" | sed -E 's/^jasminc[[:space:]]+//; s/[[:space:]]+-o[[:space:]].*$//')"
    fi

    art_ok=1
    per_host_ok=1
    live_src_sha=""
    live_asm_sha=""
    rebuild1_sha=""
    rebuild2_sha=""
    art_err=""

    # Enforce ZERO host-pinned exceptions in manifest
    if [ "$dual_ident" != "true" ] || ! is_sha256_hex "$muninn_sha" || ! is_sha256_hex "$huginn_sha" || [ "$muninn_sha" != "$huginn_sha" ]; then
        add_failure "HOST_EXCEPTION_FORBIDDEN" "artifact '${art_id}' (${asm}) has dual_host_bit_identical=${dual_ident}, muninn=${muninn_sha}, huginn=${huginn_sha}; v0.4.0 forbids host-pinned exceptions"
        art_ok=0
        art_err="HOST_EXCEPTION_FORBIDDEN"
    fi

    # ARMv8-A flag policy check (SFC-001 / SFC-012)
    if [ "$target_arch" = "armv8a" ]; then
        if [[ "$flags" != *"-arch armv8a"* ]] || [[ "$flags" != *"-stack-zero loop"* ]] || [[ "$flags" != *"-wall"* ]]; then
            add_failure "ARM64_FLAGS_INVALID" "ARMv8-A artifact '${art_id}' must use '-arch armv8a -stack-zero loop -wall' (got '${flags}')"
            art_ok=0
            art_err="ARM64_FLAGS_INVALID"
        fi
    fi

    if [ ! -s "${ROOT_DIR}/${src}" ]; then
        add_failure "SOURCE_MISSING" "missing Jasmin source '${src}' for '${art_id}'"
        art_ok=0
        per_host_ok=0
        art_err="SOURCE_MISSING"
    else
        live_src_sha="$(file_sha256 "${ROOT_DIR}/${src}")"
        if [ "$live_src_sha" != "$src_sha" ]; then
            add_failure "SOURCE_SHA256_MISMATCH" "source '${src}' SHA-256 mismatch (got=${live_src_sha} want=${src_sha})"
            art_ok=0
            art_err="SOURCE_SHA256_MISMATCH"
        fi
    fi

    if [ ! -s "${ROOT_DIR}/${asm}" ]; then
        add_failure "ASM_MISSING" "missing committed assembly '${asm}' for '${art_id}'"
        art_ok=0
        per_host_ok=0
        art_err="ASM_MISSING"
    else
        live_asm_sha="$(file_sha256 "${ROOT_DIR}/${asm}")"
        if [ "$live_asm_sha" != "$muninn_sha" ]; then
            add_failure "RAW_BYTE_MISMATCH" "committed '${asm}' SHA-256 mismatch vs manifest muninn pin (got=${live_asm_sha} want=${muninn_sha})"
            art_ok=0
            art_err="RAW_BYTE_MISMATCH"
        fi
        if is_sha256_hex "$huginn_sha" && [ "$live_asm_sha" != "$huginn_sha" ]; then
            add_failure "RAW_BYTE_MISMATCH" "committed '${asm}' SHA-256 mismatch vs manifest huginn pin (got=${live_asm_sha} want=${huginn_sha})"
            art_ok=0
            art_err="RAW_BYTE_MISMATCH"
        fi
    fi

    if [ "$CANONICAL_READY" -eq 1 ] && [ -s "${CANONICAL_BUILD_PATH}/${src}" ]; then
        out1="${STAGE_ROOT}/out1/${art_id}.s"
        out2="${STAGE_ROOT}/out2/${art_id}.s"
        rm -f "${out1:?}" "${out2:?}"
        # shellcheck disable=SC2086
        if ! (cd "$CANONICAL_BUILD_PATH" && env -i \
            PATH="$SAFE_PATH" \
            HOME="${STAGE_ROOT}/home" \
            LC_ALL=C \
            LANG=C \
            TZ=UTC \
            SOURCE_DATE_EPOCH="$SOURCE_DATE_EPOCH_VAL" \
            "$JASMINC_REAL" $flags -o "$out1" "$src" >/dev/null 2>&1); then
            add_failure "JASMINC_COMPILE_FAILED" "rebuild #1 failed for '${art_id}' (${src})"
            art_ok=0
            per_host_ok=0
            art_err="JASMINC_COMPILE_FAILED"
        fi
        # shellcheck disable=SC2086
        if ! (cd "$CANONICAL_BUILD_PATH" && env -i \
            PATH="$SAFE_PATH" \
            HOME="${STAGE_ROOT}/home" \
            LC_ALL=C \
            LANG=C \
            TZ=UTC \
            SOURCE_DATE_EPOCH="$SOURCE_DATE_EPOCH_VAL" \
            "$JASMINC_REAL" $flags -o "$out2" "$src" >/dev/null 2>&1); then
            add_failure "JASMINC_COMPILE_FAILED" "rebuild #2 failed for '${art_id}' (${src})"
            art_ok=0
            per_host_ok=0
            art_err="JASMINC_COMPILE_FAILED"
        fi

        if [ -s "$out1" ] && [ -s "$out2" ]; then
            rebuild1_sha="$(file_sha256 "$out1")"
            rebuild2_sha="$(file_sha256 "$out2")"
            if ! cmp -s "$out1" "$out2"; then
                add_failure "REBUILD_NONDETERMINISTIC" "artifact '${art_id}' rebuild #1 (${rebuild1_sha}) != rebuild #2 (${rebuild2_sha}) on '${HOST_KEY}'"
                art_ok=0
                per_host_ok=0
                art_err="REBUILD_NONDETERMINISTIC"
            fi
            if [ -s "${ROOT_DIR}/${asm}" ]; then
                if ! cmp -s "${ROOT_DIR}/${asm}" "$out1"; then
                    add_failure "RAW_BYTE_MISMATCH" "strict raw byte mismatch for '${art_id}' (${asm}): committed=${live_asm_sha} rebuilt=${rebuild1_sha} (zero normalized-diff exceptions allowed)"
                    art_ok=0
                    art_err="RAW_BYTE_MISMATCH"
                fi
            fi
            if [ "$rebuild1_sha" != "$muninn_sha" ] || [ "$rebuild1_sha" != "$huginn_sha" ]; then
                add_failure "RAW_BYTE_MISMATCH" "rebuilt '${art_id}' (${rebuild1_sha}) does not match dual-host manifest pins (muninn=${muninn_sha} huginn=${huginn_sha})"
                art_ok=0
                art_err="RAW_BYTE_MISMATCH"
            fi
        else
            add_failure "JASMINC_EMPTY_OUTPUT" "empty rebuild output for '${art_id}'"
            art_ok=0
            per_host_ok=0
            art_err="JASMINC_EMPTY_OUTPUT"
        fi
    else
        art_ok=0
        per_host_ok=0
    fi

    if [ "$per_host_ok" -eq 1 ]; then
        PER_HOST_DET_MATCHED=$((PER_HOST_DET_MATCHED + 1))
    fi
    if [ "$art_ok" -eq 1 ]; then
        STRICT_MATCHED=$((STRICT_MATCHED + 1))
        echo "PASS [SFC-012 strict raw parity] ${art_id} (${asm}, sha256=${rebuild1_sha})"
    fi

    jq -n \
        --arg id "$art_id" \
        --arg target_arch "$target_arch" \
        --arg source "$src" \
        --arg asm "$asm" \
        --arg committed_sha256 "$live_asm_sha" \
        --arg rebuild1_sha256 "$rebuild1_sha" \
        --arg rebuild2_sha256 "$rebuild2_sha" \
        --arg manifest_muninn_sha256 "$muninn_sha" \
        --arg manifest_huginn_sha256 "$huginn_sha" \
        --argjson per_host_deterministic "$([ "$per_host_ok" -eq 1 ] && echo true || echo false)" \
        --argjson strict_raw_parity_pass "$([ "$art_ok" -eq 1 ] && echo true || echo false)" \
        --arg error_code "$art_err" \
        '{
            id: $id,
            target_arch: $target_arch,
            source: $source,
            generated_asm: $asm,
            committed_sha256: $committed_sha256,
            rebuild1_sha256: $rebuild1_sha256,
            rebuild2_sha256: $rebuild2_sha256,
            manifest_muninn_sha256: $manifest_muninn_sha256,
            manifest_huginn_sha256: $manifest_huginn_sha256,
            per_host_deterministic: $per_host_deterministic,
            strict_raw_parity_pass: $strict_raw_parity_pass,
            error_code: (if $error_code == "" then null else $error_code end)
        }' >> "$RESULTS_TMP"
done < <(jq -r '.artifacts[] | [
    (.id // "__EMPTY__"),
    (.target_arch // "__EMPTY__"),
    (.source // "__EMPTY__"),
    (.source_sha256 // "__EMPTY__"),
    (.generated_asm // "__EMPTY__"),
    (if (.generated_sha256_muninn // "") == "" then "__EMPTY__" else .generated_sha256_muninn end),
    (if (.generated_sha256_huginn // "") == "" then "__EMPTY__" else .generated_sha256_huginn end),
    (.dual_host_bit_identical | tostring),
    (if (.flags // "") == "" then "__EMPTY__" else .flags end),
    (if (.compile_cmd // "") == "" then "__EMPTY__" else .compile_cmd end)
] | @tsv' "$MANIFEST_PATH")
fi

VERDICT="FAIL"
if [ "${#FAILURES[@]}" -eq 0 ] \
    && [ "$INVENTORY_EXACT_MATCH" = "true" ] \
    && [ "$TOTAL_TARGETS" -eq "$EXPECTED_TOTAL_TARGETS" ] \
    && [ "$STRICT_MATCHED" -eq "$EXPECTED_TOTAL_TARGETS" ] \
    && [ "$EXPECTED_TOTAL_TARGETS" -ge 9 ]; then
    VERDICT="PASS"
fi

if [ -n "$RECEIPT_OUT" ]; then
    mkdir -p "$(dirname "$RECEIPT_OUT")"
    FAILURES_JSON="$(printf '%s\n' "${FAILURES[@]:-}" | jq -R -s 'split("\n") | map(select(length > 0))')"
    set -o noclobber
    ARTIFACTS_JSON="$(jq -s '.' "$RESULTS_TMP")"
    jq -n \
        --arg schema "silverfire.jasmin.sfc012.repro.receipt.v040" \
        --arg requirement "SFC-012" \
        --arg verdict "$VERDICT" \
        --arg host_key "$HOST_KEY" \
        --arg host_arch "$HOST_ARCH" \
        --arg observed_host "$OBSERVED_HOST" \
        --arg inventory_sha256 "$(file_sha256 "$MANIFEST_PATH")" \
        --arg measured_at_utc "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
        --arg canonical_build_path "$CANONICAL_BUILD_PATH" \
        --arg required_ocaml_version "$REQ_OCAML_VER" \
        --arg observed_ocaml_version "$OBSERVED_OCAML_VER" \
        --arg required_jasmin_version "$REQ_JASMIN_VER" \
        --arg observed_jasmin_version "$JASMINC_VER_ACTUAL" \
        --arg pinned_jasminc_sha256 "$PINNED_JASMINC_SHA" \
        --arg observed_jasminc_sha256 "$JASMINC_SHA_ACTUAL" \
        --arg pinned_opam_lock_sha256 "$PINNED_OPAM_SHA" \
        --arg observed_opam_lock_sha256 "$OPAM_LOCK_SHA_ACTUAL" \
        --arg opam_lock_ocaml_version "$OPAM_LOCK_OCAML_VER" \
        --argjson expected_targets "$EXPECTED_TOTAL_TARGETS" \
        --argjson expected_target_ids "$EXPECTED_TARGET_IDS_JSON" \
        --argjson inventory_exact_match "$INVENTORY_EXACT_MATCH" \
        --argjson total_targets "$TOTAL_TARGETS" \
        --argjson strict_raw_matched "$STRICT_MATCHED" \
        --argjson per_host_deterministic_count "$PER_HOST_DET_MATCHED" \
        --argjson required_rebuilds "$REQ_REBUILDS" \
        --argjson failures "$FAILURES_JSON" \
        --argjson artifacts "$ARTIFACTS_JSON" \
        '{
            schema: $schema,
            requirement: $requirement,
            evidence_ceiling: "L0",
            promotes_to_ct: false,
            verdict: $verdict,
            strict_raw_byte_parity_required: true,
            allow_host_pinned_exceptions: false,
            allow_normalized_diff_fallback: false,
            host_key: $host_key,
            host_arch: $host_arch,
            observed_host: $observed_host,
            inventory_sha256: $inventory_sha256,
            host_key_role: "compiler_profile",
            measured_at_utc: $measured_at_utc,
            canonical_build_path: $canonical_build_path,
            toolchain: {
                required_ocaml_version: $required_ocaml_version,
                observed_ocaml_version: $observed_ocaml_version,
                required_jasmin_version: $required_jasmin_version,
                observed_jasmin_version: $observed_jasmin_version,
                pinned_jasminc_sha256: $pinned_jasminc_sha256,
                observed_jasminc_sha256: $observed_jasminc_sha256,
                pinned_opam_lock_sha256: $pinned_opam_lock_sha256,
                observed_opam_lock_sha256: $observed_opam_lock_sha256,
                opam_lock_ocaml_version: $opam_lock_ocaml_version
            },
            summary: {
                expected_targets: $expected_targets,
                expected_target_ids: $expected_target_ids,
                inventory_exact_match: $inventory_exact_match,
                total_targets: $total_targets,
                strict_raw_matched: $strict_raw_matched,
                per_host_deterministic_count: $per_host_deterministic_count,
                required_rebuilds_per_host: $required_rebuilds,
                failure_count: ($failures | length)
            },
            failures: $failures,
            artifacts: $artifacts
        }' > "$RECEIPT_OUT"
fi

if [ "$VERDICT" = "PASS" ]; then
    echo "PASS [SFC-012 strict repro gate] ${STRICT_MATCHED}/${EXPECTED_TOTAL_TARGETS} targets byte-identical (OCaml ${OBSERVED_OCAML_VER}, jasminc ${REQ_JASMIN_VER}, canonical path ${CANONICAL_BUILD_PATH}, 0 host exceptions, 0 normalized-diff fallbacks)"
    exit 0
fi

if [ "$DIAG_PER_HOST" -eq 1 ]; then
    echo "DIAG [SFC-012 per-host determinism] ${PER_HOST_DET_MATCHED}/${EXPECTED_TOTAL_TARGETS} deterministic across 2 rebuilds on $OBSERVED_HOST (profile $HOST_KEY); strict parity=${STRICT_MATCHED}/${EXPECTED_TOTAL_TARGETS}" >&2
fi
echo "FAIL [SFC-012 strict repro gate] ${STRICT_MATCHED}/${EXPECTED_TOTAL_TARGETS} strict raw matches, ${#FAILURES[@]} gate failure(s) on $OBSERVED_HOST (profile $HOST_KEY)" >&2
exit 1
