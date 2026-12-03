#!/usr/bin/env bash
# ==============================================================================
# Selune v0.4.0 Dual-Host Authenticated Linked-ELF Bundle Verifier
# Requirements: SFC-002, SFC-003, SFC-004, SFC-005, SFC-021, SFC-024, SFC-025,
#               SFC-033, SFC-034, SFC-035
# Closure Target: JasminSf018 / R1-23 (Conjunctive aarch64 + x86_64, L2 Ceiling)
#
# Pure bash + jq + awk + sha256sum + readelf + llvm-objdump/objdump + openssl.
# Zero Python dependencies. Strictly fail-closed.
#
# Usage:
#   verify_rel_bundle.sh \
#     --aarch64-bundle <json> --aarch64-elf <elf> --aarch64-log-dir <dir> \
#     --x86-64-bundle  <json> --x86-64-elf  <elf> --x86-64-log-dir  <dir> \
#     --trust-registry <registry.json> \
#     [--permanent-manifest <permanent-boundaries-v032.json>] \
#     [--out-conjunctive <verdict.json>]
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
SPECS_DIR="${SCRIPT_DIR}/specs"
REGISTER_JSON="${SPECS_DIR}/declassification_register.json"
DEFAULT_PERM_MANIFEST="${REPO_ROOT}/docs/crypto-assurance/primitive-manifests/permanent-boundaries-v032.json"

fail() {
    echo "FAIL [verify-rel-bundle]: $*" >&2
    exit 1
}

require_tool() {
    command -v "$1" >/dev/null 2>&1 || fail "required host tool missing: $1"
}

require_tool jq
require_tool awk
require_tool sha256sum
require_tool readelf
require_tool openssl

test -s "$REGISTER_JSON" || fail "missing declassification register: $REGISTER_JSON"

AARCH64_BUNDLE=""
AARCH64_ELF=""
AARCH64_LOG_DIR=""
X86_BUNDLE=""
X86_ELF=""
X86_LOG_DIR=""
TRUST_REGISTRY=""
PERM_MANIFEST="$DEFAULT_PERM_MANIFEST"
OUT_CONJUNCTIVE=""
REQUIRE_ALL_SUBJECTS=1

usage() {
    sed -n '1,22p' "$0" >&2
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --aarch64-bundle) AARCH64_BUNDLE="$2"; shift 2 ;;
        --aarch64-elf) AARCH64_ELF="$2"; shift 2 ;;
        --aarch64-log-dir) AARCH64_LOG_DIR="$2"; shift 2 ;;
        --x86-64-bundle) X86_BUNDLE="$2"; shift 2 ;;
        --x86-64-elf) X86_ELF="$2"; shift 2 ;;
        --x86-64-log-dir) X86_LOG_DIR="$2"; shift 2 ;;
        --trust-registry) TRUST_REGISTRY="$2"; shift 2 ;;
        --permanent-manifest) PERM_MANIFEST="$2"; shift 2 ;;
        --out-conjunctive) OUT_CONJUNCTIVE="$2"; shift 2 ;;
        --allow-subset-symbols) REQUIRE_ALL_SUBJECTS=0; shift ;;
        -h|--help) usage; exit 0 ;;
        *) fail "unknown argument: $1" ;;
    esac
done

# ------------------------------------------------------------------------------
# 1. SFC-033: Conjunctive dual-host presence check (BOTH aarch64 AND x86_64!)
# ------------------------------------------------------------------------------
test -n "$AARCH64_BUNDLE" && test -s "$AARCH64_BUNDLE" || fail "SFC-033: missing or empty --aarch64-bundle (conjunctive dual-host closure requires both aarch64 and x86_64)"
test -n "$AARCH64_ELF"    && test -s "$AARCH64_ELF"    || fail "SFC-033: missing or empty --aarch64-elf"
test -n "$AARCH64_LOG_DIR" && test -d "$AARCH64_LOG_DIR" || fail "SFC-033: missing or invalid --aarch64-log-dir"

test -n "$X86_BUNDLE"     && test -s "$X86_BUNDLE"     || fail "SFC-033: missing or empty --x86-64-bundle (missing peer architecture blocks JasminSf018 closure)"
test -n "$X86_ELF"        && test -s "$X86_ELF"        || fail "SFC-033: missing or empty --x86-64-elf (missing peer architecture ELF blocks closure)"
test -n "$X86_LOG_DIR"    && test -d "$X86_LOG_DIR"    || fail "SFC-033: missing or invalid --x86-64-log-dir"

test -n "$TRUST_REGISTRY" && test -s "$TRUST_REGISTRY" || fail "SFC-005: missing or empty --trust-registry"
test -s "$PERM_MANIFEST" || fail "SFC-021: missing permanent boundary manifest: $PERM_MANIFEST"

jq empty "$AARCH64_BUNDLE" 2>/dev/null || fail "invalid JSON in --aarch64-bundle"
jq empty "$X86_BUNDLE"     2>/dev/null || fail "invalid JSON in --x86-64-bundle"
jq empty "$TRUST_REGISTRY" 2>/dev/null || fail "invalid JSON in --trust-registry"
jq empty "$PERM_MANIFEST"  2>/dev/null || fail "invalid JSON in --permanent-manifest"

TMP_WORK="$(mktemp -d "${TMPDIR:-/tmp}/c04-verify-bundle.XXXXXX")"
cleanup() {
    rm -rf "${TMP_WORK:?}"
}
trap cleanup EXIT

# Build unified SFC-021 forbidden permanent-row list from BOTH frozen manifest & register
PERM_IDS_JSON="$(jq -n \
    --slurpfile m "$PERM_MANIFEST" \
    --slurpfile r "$REGISTER_JSON" \
    '
    (
      ($m[0].pinned_boundaries // [] | map(.row_id)) +
      ($r[0].permanent_non_upgradable_rows_sfc021.exact_ids // []) +
      ($r[0].permanent_non_upgradable_rows_sfc021.short_aliases_also_blocked // [])
    ) | unique
    ')"

# ------------------------------------------------------------------------------
# Helper: SFC-021 Permanent Boundary Preservation Check on any bundle JSON
# ------------------------------------------------------------------------------
check_sfc021_permanent_boundaries() {
    local bundle="$1"
    local label="$2"

    # Reject any upgradable == true, any evidence_ceiling != L2, or promotes_to_ct == true on L0
    jq -e '
        (.evidence_ceiling == "L2") and
        ((.upgradable // false) != true) and
        ((.promotes_to_ct // false) != true) and
        ((.promotesToConstantTimeProof // false) != true) and
        (
            [.. | objects | select((.upgradable? == true) or (.upgradable? == "true"))] | length == 0
        )
    ' "$bundle" >/dev/null || fail "SFC-021 [${label}]: violates L2 native ceiling or sets upgradable/promotes_to_ct illegally"

    # Scan closes[], upgrades[], obligation, closure_target, requirements[], and nested closes/upgrades
    local hit
    hit="$(jq -r --argjson forbidden "$PERM_IDS_JSON" '
        def collect_targets:
            ((.closes // []) + (.upgrades // []) +
             (if (.obligation | type) == "string" then [.obligation] else [] end) +
             (if (.closure_target | type) == "string" then [.closure_target] else [] end) +
             (.requirements // [])) +
            [.. | objects | ((.closes? // []) + (.upgrades? // []))[]?];
        [collect_targets[] | select(type == "string")] as $claimed |
        [
            $claimed[] as $c |
            $forbidden[] as $f |
            select(
                ($c == $f) or
                ($c | test("(^|[^A-Za-z0-9_])" + ($f | gsub("([.^$*+?()\\[\\]{}|\\\\])"; "\\\\\\1")) + "([^A-Za-z0-9_]|$)"))
            ) | "\($c) (matches permanent boundary \($f))"
        ] | unique | .[0] // ""
    ' "$bundle")"

    if [ -n "$hit" ]; then
        fail "SFC-021 [${label}]: bundle attempts to close or upgrade permanent NonUpgradableEvidence boundary: ${hit}"
    fi
}

# ------------------------------------------------------------------------------
# Helper: SFC-005 Cryptographic Ed25519 Signature & Trust Registry Verification
# ------------------------------------------------------------------------------
verify_bundle_signature() {
    local bundle="$1"
    local expected_arch="$2"
    local label="$3"

    jq -e '
        (.signature | type == "object") and
        (.signature.algorithm == "ed25519") and
        (.signature.role == "SilverfireReleaseEvidence") and
        (.runner.role == "SilverfireReleaseEvidence") and
        (.signature.key_id | type == "string" and length > 0 and . != "unsigned") and
        (.signature.key_id == .runner.key_id) and
        (.signature.key_fingerprint_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        (.signature.key_fingerprint_sha256 == .runner.key_fingerprint_sha256) and
        (.signature.canonical_payload_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        (.signature.ed25519_b64 | type == "string" and length > 0)
    ' "$bundle" >/dev/null || fail "SFC-005 [${label}]: missing or malformed Ed25519 signature metadata"

    local key_id key_fpr runner_host runner_epoch canon_sha sig_b64
    key_id="$(jq -r '.signature.key_id' "$bundle")"
    key_fpr="$(jq -r '.signature.key_fingerprint_sha256' "$bundle")"
    runner_host="$(jq -r '.runner.host' "$bundle")"
    runner_epoch="$(jq -r '.runner.rotation_epoch' "$bundle")"
    canon_sha="$(jq -r '.signature.canonical_payload_sha256' "$bundle")"
    sig_b64="$(jq -r '.signature.ed25519_b64' "$bundle")"

    # Look up key in external trust registry
    local key_entry
    key_entry="$(jq -c --arg kid "$key_id" '
        (.keys // []) | map(select(.key_id == $kid)) | .[0] // empty
    ' "$TRUST_REGISTRY")"
    test -n "$key_entry" || fail "SFC-005 [${label}]: untrusted signing key_id '${key_id}' not in SilverfireReleaseEvidence trust registry"

    printf '%s' "$key_entry" | jq -e \
        --arg arch "$expected_arch" \
        --arg host "$runner_host" \
        --arg epoch "$runner_epoch" \
        --arg fpr "$key_fpr" \
        '
        (.role == "SilverfireReleaseEvidence") and
        (.algorithm == "ed25519") and
        ((.revoked // false) == false) and
        (.key_fingerprint_sha256 == $fpr) and
        (.rotation_epoch == $epoch) and
        ((.allowed_arches | type == "array") and (.allowed_arches | index($arch) != null)) and
        ((.allowed_hosts | type == "array") and (.allowed_hosts | index($host) != null)) and
        (.public_key_pem | type == "string" and contains("BEGIN PUBLIC KEY"))
        ' >/dev/null || fail "SFC-005 [${label}]: signing key '${key_id}' failed trust registry role/revocation/epoch/host/arch/fingerprint check"

    # Extract public key PEM, recompute live SPKI DER SHA-256 fingerprint, and verify signature
    local pub_pem="${TMP_WORK}/${label}_pub.pem"
    local pub_der="${TMP_WORK}/${label}_pub.der"
    local payload_file="${TMP_WORK}/${label}_payload.json"
    local sig_bin="${TMP_WORK}/${label}_sig.bin"

    printf '%s' "$key_entry" | jq -r '.public_key_pem' > "$pub_pem"
    openssl pkey -pubin -in "$pub_pem" -outform DER -out "$pub_der" 2>/dev/null \
        || fail "SFC-005 [${label}]: invalid Ed25519 public key PEM in trust registry for '${key_id}'"

    local live_fpr
    live_fpr="$(sha256sum "$pub_der" | awk '{print $1}')"
    [ "$live_fpr" = "$key_fpr" ] || fail "SFC-005 [${label}]: trust registry key fingerprint mismatch (live=${live_fpr} declared=${key_fpr})"

    jq -S -c 'del(.signature)' "$bundle" > "$payload_file"
    local live_payload_sha
    live_payload_sha="$(sha256sum "$payload_file" | awk '{print $1}')"
    [ "$live_payload_sha" = "$canon_sha" ] || fail "SFC-005 [${label}]: canonical payload SHA-256 mismatch (tampered bundle!)"

    printf '%s' "$sig_b64" | openssl base64 -d -A -out "$sig_bin" 2>/dev/null \
        || fail "SFC-005 [${label}]: malformed base64 signature"

    openssl pkeyutl -verify -pubin -inkey "$pub_pem" -rawin -in "$payload_file" -sigfile "$sig_bin" >/dev/null 2>&1 \
        || fail "SFC-005 [${label}]: Ed25519 cryptographic signature verification FAILED (tampered or forged bundle)"
}

# ------------------------------------------------------------------------------
# Helper: Disassemble ELF and re-verify live ELF metadata, divs, & PC-bound DIT stubs
# ------------------------------------------------------------------------------
verify_live_elf_and_disasm() {
    local bundle="$1"
    local live_elf="$2"
    local expected_arch="$3"
    local label="$4"

    local live_sha elf_machine gnu_stack live_arch
    live_sha="$(sha256sum "$live_elf" | awk '{print $1}')"
    elf_machine="$(readelf -h "$live_elf" | awk -F: '/Machine:/ {gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit}')"
    if readelf -W -l "$live_elf" | grep -q 'GNU_STACK.*RW '; then
        gnu_stack="RW_noexec"
    else
        gnu_stack="non_compliant_or_exec"
    fi
    case "$elf_machine" in
        *AArch64*) live_arch="aarch64" ;;
        *X86-64*|*x86-64*) live_arch="x86_64" ;;
        *) fail "SFC-005 [${label}]: unsupported ELF machine '${elf_machine}'" ;;
    esac

    [ "$live_arch" = "$expected_arch" ] || fail "SFC-033 [${label}]: live ELF arch (${live_arch}) != expected (${expected_arch})"
    [ "$gnu_stack" = "RW_noexec" ] || fail "SFC-003 [${label}]: live ELF lacks non-executable GNU_STACK (got=${gnu_stack})"

    jq -e \
        --arg live_sha "$live_sha" \
        --arg live_arch "$live_arch" \
        --arg live_base "$(basename "$live_elf")" \
        '
        (.elf.sha256 == $live_sha) and
        (.elf.arch == $live_arch) and
        (.runner.arch == $live_arch) and
        (.elf.gnu_stack == "RW_noexec") and
        (.disassembly_audit.variable_latency_div_total == 0) and
        (.disassembly_audit.unresolved_calls_total == 0)
        ' "$bundle" >/dev/null || fail "SFC-005 [${label}]: live ELF SHA-256/arch/GNU_STACK mismatch or nonzero div/unresolved call count (live_sha=${live_sha})"

    # Live disassembly cross-check
    local disasm="${TMP_WORK}/${label}_live.disasm"
    local host_arch
    host_arch="$(uname -m)"
    if command -v llvm-objdump >/dev/null 2>&1; then
        llvm-objdump -d "$live_elf" > "$disasm"
    elif [ "$live_arch" = "$host_arch" ] && command -v objdump >/dev/null 2>&1; then
        objdump -d "$live_elf" > "$disasm"
    else
        fail "llvm-objdump required to disassemble cross-arch ELF (${live_arch} on ${host_arch})"
    fi

    # Check live variable-latency division instructions across every claimed subject symbol
    local sym_list
    sym_list="$(jq -r '.disassembly_audit.subject_symbols[].symbol' "$bundle")"
    test -n "$sym_list" || fail "SFC-002 [${label}]: empty subject_symbols list"

    if [ "$REQUIRE_ALL_SUBJECTS" -eq 1 ]; then
        local expected_syms
        expected_syms="$(jq -c --arg a "$expected_arch" '.subject_symbols[$a].signing_core | sort' "$REGISTER_JSON")"
        jq -e --argjson want "$expected_syms" '
            ([.disassembly_audit.subject_symbols[] | select(.present == true) | .symbol] | sort) == $want
        ' "$bundle" >/dev/null || fail "SFC-033 [${label}]: subject symbol coverage incomplete vs declassification_register.json"
    fi

    # Verify every declared subject symbol exists in live ELF with 0 variable-latency divs
    local live_check_err
    live_check_err="$(awk -v arch="$expected_arch" -v syms_nl="$sym_list" '
    function base_fn(s, prev) {
        do {
            prev = s
            sub(/\.(part|cold|isra|constprop|lto_priv|llvm)\..*$/, "", s)
            sub(/\.(cold)$/, "", s)
        } while (s != prev)
        return s
    }
    BEGIN {
        n = split(syms_nl, arr, "\n")
        for (i = 1; i <= n; i++) if (arr[i] != "") want[arr[i]] = 1
    }
    /^[0-9a-fA-F]+[[:space:]]+<[^>]+>:[[:space:]]*$/ {
        fn = $2; sub(/^</, "", fn); sub(/>:$/, "", fn)
        cur = base_fn(fn)
        in_w = (cur in want)
        if (in_w) seen[cur] = 1
        next
    }
    in_w && /^[[:space:]]*[0-9a-fA-F]+:[[:space:]]+/ {
        if (index($0, "\t") == 0) next
        line = $0; sub(/^[^\t]+\t/, "", line)
        split(line, tok, /[[:space:]]+/)
        op = tolower(tok[1])
        if (arch == "aarch64" && (op == "udiv" || op == "sdiv")) {
            printf("variable-latency %s in %s\n", op, cur)
            exit 0
        }
        if (arch == "x86_64" && (op ~ /^i?div[bwlq]?$/)) {
            printf("variable-latency %s in %s\n", op, cur)
            exit 0
        }
        if (op == "ret" || op == "retq" || op == "retaa" || op == "retab" || op == "b" || op == "jmp" || op == "jmpq") {
            exits[cur]++
        }
    }
    END {
        for (s in want) {
            if (!(s in seen)) { printf("missing subject symbol %s in live ELF\n", s); exit 0 }
            if (exits[s] + 0 < 1) { printf("subject symbol %s has zero returning/tail exits in live ELF\n", s); exit 0 }
        }
    }' "$disasm")"
    if [ -n "$live_check_err" ]; then
        fail "SFC-002 [${label}]: live ELF disassembly check failed: ${live_check_err}"
    fi

    # On aarch64: re-verify EVERY declared PC-bound DIT stub matches live ELF machine word & owner symbol
    if [ "$expected_arch" = "aarch64" ]; then
        jq -e '
            (.disassembly_audit.dit_audit.unapproved_dit_or_sysreg_count == 0) and
            (.disassembly_audit.dit_audit.pc_bound_stubs | type == "array")
        ' "$bundle" >/dev/null || fail "SFC-004 [${label}]: unapproved ARM64 DIT/sysreg instructions present or malformed dit_audit"

        local stub_row
        while IFS='|' read -r spc ssym sword skind; do
            [ -n "$spc" ] || continue
            # Allowed owners strictly sfj_arm_dit_{enter,is_active,leave}
            case "$ssym" in
                sfj_arm_dit_enter|sfj_arm_dit_is_active|sfj_arm_dit_leave) ;;
                *) fail "SFC-004 [${label}]: PC-bound DIT stub at ${spc} belongs to forbidden symbol '${ssym}'" ;;
            esac
            # Check exact PC and exact 32-bit hex word in live ELF disassembly
            local pc_no0x word_no0x
            pc_no0x="$(printf '%x' "$((spc))")"
            word_no0x="$(printf '%08x' "$((sword))")"
            if ! grep -iEq "^[[:space:]]*0*${pc_no0x}:[[:space:]]+${word_no0x}[[:space:]]+" "$disasm"; then
                fail "SFC-004 [${label}]: PC-bound DIT stub mismatch against live ELF at pc=${spc} word=${sword} (${ssym})"
            fi
        done < <(jq -r '.disassembly_audit.dit_audit.pc_bound_stubs[] | "\(.pc)|\(.symbol)|\(.word)|\(.kind)"' "$bundle")
    fi
}

# ------------------------------------------------------------------------------
# Helper: SFC-024 Strict Raw Analyzer Log Verification
# ------------------------------------------------------------------------------
verify_raw_log() {
    local log_path="$1"
    local want_sha="$2"
    local want_bytes="$3"
    local want_elf_sha="$4"
    local require_erasure="$5"
    local stubs_json="$6"
    local label="$7"

    test -s "$log_path" || fail "SFC-005 [${label}]: missing or empty raw analyzer log: ${log_path}"

    local live_sha live_bytes
    live_sha="$(sha256sum "$log_path" | awk '{print $1}')"
    live_bytes="$(wc -c < "$log_path" | tr -d '[:space:]')"
    [ "$live_sha" = "$want_sha" ] || fail "SFC-005 [${label}]: raw log SHA-256 mismatch (live=${live_sha} declared=${want_sha})"
    [ "$live_bytes" = "$want_bytes" ] || fail "SFC-005 [${label}]: raw log byte length mismatch (live=${live_bytes} declared=${want_bytes})"

    # Raw log MUST bind exact live ELF SHA-256
    grep -Fq "$want_elf_sha" "$log_path" || fail "SFC-005 [${label}]: raw log does not bind live ELF SHA-256 (${want_elf_sha})"

    # SFC-024 hard bans: NEVER admit fatal/parse errors, leaks, failed assertions, timeouts, unknowns, incompletes, or unmodeled instructions
    if grep -iEq '\[sse:fatal\]|Fatal error:|Parse error' "$log_path"; then
        fail "SFC-024 [${label}]: raw log contains BINSEC fatal/parse error"
    fi
    if grep -iEq 'Program status is[[:space:]]*:[[:space:]]*insecure|\b(ct_violation|insecure|leaked|dead_store_eliminated|counterexample|disproved)\b' "$log_path"; then
        fail "SFC-024 [${label}]: raw log reports security leak/refutation"
    fi
    if grep -iEq 'Assertion failed|failed assertions[[:space:]]+[1-9][0-9]*' "$log_path"; then
        fail "SFC-024 [${label}]: raw log reports failed postcondition assertion"
    fi
    if grep -iEq '\[sse:error\]|Cut path [0-9]|uninterpreted|cannot decode|decoding error|undecoded|unknown instruction|unhandled instruction|unmodeled|unsupported|havoc|skipped instruction' "$log_path"; then
        fail "SFC-024 [${label}]: raw log reports unmodeled, uninterpreted, or unsupported instruction"
    fi
    if grep -v '^command:' "$log_path" | grep -iEq 'Program status is[[:space:]]*:[[:space:]]*unknown|Exploration is incomplete|pending paths[[:space:]]+[1-9][0-9]*|discontinued paths[[:space:]]+[1-9][0-9]*|unknown[[:space:]]+[1-9][0-9]*|\b(timeout|timed out|max depth|cut by depth|incomplete|cancelled|missing_tool|tool-error)\b'; then
        fail "SFC-024 [${label}]: raw log reports timeout, unknown, incomplete, pending, or discontinued exploration"
    fi
    if grep -iEq 'verdict:[[:space:]]*(unknown|timeout|incomplete|unsupported|failed|passed|disproved|missing_tool|cancelled|tool-error)' "$log_path"; then
        fail "SFC-024 [${label}]: raw log verdict is non-admissible"
    fi

    # Verify any stubbed PCs mentioned in the raw log belong strictly to the live-verified PC-bound DIT stub table
    local stub_pc
    while IFS= read -r stub_pc; do
        [ -n "$stub_pc" ] || continue
        local norm_pc
        norm_pc="$(printf '0x%x' "$((stub_pc))")"
        if ! printf '%s' "$stubs_json" | jq -e --arg pc "$norm_pc" 'any(.[]; .pc == $pc and .approved_owner == true)' >/dev/null 2>&1; then
            fail "SFC-024 [${label}]: raw log references unapproved stubbed PC ${norm_pc} not in verified PC-bound DIT stub table"
        fi
    done < <(grep -iEo 'stubbed[[:space:]]+pc[[:space:]]+0x[0-9a-fA-F]+' "$log_path" | awk '{print $NF}' || true)

    # Require non-vacuous execution (>= 1 visited path covering >= 1 instruction) AND explicit secure/proved marker
    grep -iEq '\[checkct:info\][[:space:]]+[1-9][0-9]*[[:space:]]+visited path(s)? covering [1-9][0-9]* instruction' "$log_path" \
        || fail "SFC-024 [${label}]: raw log lacks non-vacuous visited paths/instructions count"
    grep -iEq 'Program status is[[:space:]]*:[[:space:]]*secure' "$log_path" \
        || fail "SFC-024 [${label}]: raw log missing 'Program status is : secure'"
    grep -iEq 'verdict:[[:space:]]*proved' "$log_path" \
        || fail "SFC-024 [${label}]: raw log missing explicit 'verdict: proved'"

    if [ "$require_erasure" -eq 1 ]; then
        local er_line er_pass er_tot
        er_line="$(grep -iE '\[checkct:info\][[:space:]]+[0-9]+[[:space:]]*/[[:space:]]*[0-9]+[[:space:]]+secret erasure checks pass' "$log_path" | tail -n 1 || true)"
        test -n "$er_line" || fail "SFC-003/034/035 [${label}]: erasure log missing secret erasure check count"
        er_pass="$(printf '%s' "$er_line" | awk '{print $2}')"
        er_tot="$(printf '%s' "$er_line" | awk '{print $4}')"
        if [ "${er_tot:-0}" -lt 1 ] || [ "${er_pass:-0}" -ne "${er_tot:-0}" ]; then
            fail "SFC-003/034/035 [${label}]: secret erasure checks incomplete/failed (${er_pass:-0}/${er_tot:-0})"
        fi
    fi
}

# ------------------------------------------------------------------------------
# Helper: Full Single-Host Bundle Verification
# ------------------------------------------------------------------------------
verify_single_host_bundle() {
    local bundle="$1"
    local live_elf="$2"
    local log_dir="$3"
    local expected_arch="$4"
    local label="$5"

    # 1. SFC-021 permanent boundary guard FIRST
    check_sfc021_permanent_boundaries "$bundle" "$label"

    # 2. Schema, strict status == "proved", admitted == true, analyzer pins, stage0 qualification, controls
    jq -e --arg arch "$expected_arch" '
        (.schema == "selune.sfc.rel-bundle.v1") and
        (.evidence_ceiling == "L2") and
        (.admitted == true) and
        (.status == "proved") and
        (.runner.arch == $arch) and
        (.runner.host | type == "string" and length > 0) and
        (.runner.replay_id | type == "string" and length > 0) and
        (.git.tree_sha | type == "string" and test("^[0-9a-f]{40}$")) and
        (.analyzer.tool == "BINSEC/Rel") and
        (.analyzer.pinned_version_prefix == "0.11") and
        (.analyzer.observed_version | type == "string" and contains("0.11")) and
        (.analyzer.binary_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        ((.analyzer.required_flags | sort) == ["-checkct", "-sse"]) and
        (.analyzer.stage0_qualified == true) and
        (.analyzer.stage0_receipt_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        (.checks.sfc002_trace_equiv.status == "proved") and
        ((.checks.sfc002_trace_equiv.declassifications_used | sort) == ["low_s_normalization", "rfc6979_retry", "s_zero_check"]) and
        (.checks.sfc003_stack_erasure.status == "proved") and
        (.checks.sfc034_register_erasure.status == "proved") and
        (.checks.sfc035_workspace_erasure.status == "proved") and
        (.checks.controls.leaky_branch_control_rejected == true) and
        (.checks.controls.leaky_branch_log_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        (.checks.controls.dead_store_control_rejected == true) and
        (.checks.controls.dead_store_log_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        (.checks.controls.unmodeled_sysreg_rejected == true) and
        (.checks.controls.unmodeled_sysreg_log_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        (
            ($arch != "aarch64") or (
                (.checks.sfc004_dit_restoration.status == "proved") and
                (.checks.sfc004_dit_restoration.dit_entry_0_status == "proved") and
                (.checks.sfc004_dit_restoration.dit_entry_1_status == "proved") and
                (.checks.sfc004_dit_restoration.hwcap_absent_status == "proved")
            )
        ) and
        (
            (.checks.sfc002_trace_equiv.unmodeled_instructions | length == 0) and
            (.checks.sfc003_stack_erasure.unmodeled_instructions | length == 0) and
            (.checks.sfc034_register_erasure.unmodeled_instructions | length == 0) and
            (.checks.sfc035_workspace_erasure.unmodeled_instructions | length == 0) and
            (($arch != "aarch64") or (.checks.sfc004_dit_restoration.unmodeled_instructions | length == 0))
        )
    ' "$bundle" >/dev/null || fail "SFC-005/024 [${label}]: bundle status, analyzer pin, stage-0 qualification, declassifications, controls, or check verdicts invalid/incomplete"

    # 3. Cryptographic Ed25519 signature verification (SFC-005)
    verify_bundle_signature "$bundle" "$expected_arch" "$label"

    # 4. Live ELF digest, GNU_STACK, disassembly divs/exits, and PC-bound DIT stub verification
    verify_live_elf_and_disasm "$bundle" "$live_elf" "$expected_arch" "$label"

    # 5. Separate, non-aliased raw log verification for every distinct check
    local live_elf_sha stubs_json
    live_elf_sha="$(sha256sum "$live_elf" | awk '{print $1}')"
    stubs_json="$(jq -c '.disassembly_audit.dit_audit.pc_bound_stubs // []' "$bundle")"

    local check_keys=("sfc002_trace_equiv" "sfc003_stack_erasure" "sfc034_register_erasure" "sfc035_workspace_erasure")
    if [ "$expected_arch" = "aarch64" ]; then
        check_keys+=("sfc004_dit_restoration")
    fi

    local seen_shas_file="${TMP_WORK}/${label}_seen_shas.txt"
    : > "$seen_shas_file"

    local ck
    for ck in "${check_keys[@]}"; do
        local rpath rsha rbytes cmdline req_er
        rpath="$(jq -r --arg k "$ck" '.checks[$k].raw_log_path // ""' "$bundle")"
        rsha="$(jq -r --arg k "$ck" '.checks[$k].raw_log_sha256 // ""' "$bundle")"
        rbytes="$(jq -r --arg k "$ck" '.checks[$k].raw_log_bytes // 0' "$bundle")"
        cmdline="$(jq -r --arg k "$ck" '.checks[$k].command_line // ""' "$bundle")"

        printf '%s' "$cmdline" | grep -Fq -- '-sse' || fail "SFC-005 [${label}:${ck}]: command_line missing -sse"
        printf '%s' "$cmdline" | grep -Fq -- '-checkct' || fail "SFC-005 [${label}:${ck}]: command_line missing -checkct"
        printf '%s' "$cmdline" | grep -Fq -- 'bitwuzla' || fail "SFC-005 [${label}:${ck}]: command_line missing pinned bitwuzla solver"
        test -n "$rpath" && [ "$rpath" != "unavailable" ] || fail "SFC-005 [${label}:${ck}]: missing raw_log_path"

        # Prevent path traversal in raw_log_path
        case "$rpath" in
            */*|*..*) fail "SFC-005 [${label}:${ck}]: raw_log_path must be a safe basename (got '${rpath}')" ;;
        esac

        if grep -Fxq "$rsha" "$seen_shas_file"; then
            fail "SFC-003/034/035 [${label}:${ck}]: aliased raw log SHA-256 (${rsha}); each property requires an independent run log"
        fi
        echo "$rsha" >> "$seen_shas_file"

        req_er=0
        case "$ck" in
            sfc003_stack_erasure|sfc034_register_erasure|sfc035_workspace_erasure) req_er=1 ;;
        esac

        verify_raw_log "${log_dir}/${rpath}" "$rsha" "$rbytes" "$live_elf_sha" "$req_er" "$stubs_json" "${label}:${ck}"
    done

    # Also ensure control log digests do not alias any primary check log digest
    local ctrl_sha
    for ctrl_sha in \
        "$(jq -r '.checks.controls.leaky_branch_log_sha256' "$bundle")" \
        "$(jq -r '.checks.controls.dead_store_log_sha256' "$bundle")" \
        "$(jq -r '.checks.controls.unmodeled_sysreg_log_sha256' "$bundle")"; do
        if grep -Fxq "$ctrl_sha" "$seen_shas_file"; then
            fail "SFC-024 [${label}]: control log SHA-256 (${ctrl_sha}) aliases a primary check log"
        fi
        echo "$ctrl_sha" >> "$seen_shas_file"
    done
}

# ------------------------------------------------------------------------------
# Execute Full Single-Host Verification on BOTH Architectures
# ------------------------------------------------------------------------------
verify_single_host_bundle "$AARCH64_BUNDLE" "$AARCH64_ELF" "$AARCH64_LOG_DIR" "aarch64" "aarch64"
verify_single_host_bundle "$X86_BUNDLE"     "$X86_ELF"     "$X86_LOG_DIR"     "x86_64"  "x86_64"

# ------------------------------------------------------------------------------
# 6. SFC-033 Cross-Host Conjunctive Non-Aliasing & Frozen-Tree Binding Checks
# ------------------------------------------------------------------------------
ARM_HOST="$(jq -r '.runner.host' "$AARCH64_BUNDLE")"
X86_HOST="$(jq -r '.runner.host' "$X86_BUNDLE")"
ARM_REPLAY="$(jq -r '.runner.replay_id' "$AARCH64_BUNDLE")"
X86_REPLAY="$(jq -r '.runner.replay_id' "$X86_BUNDLE")"
ARM_TREE="$(jq -r '.git.tree_sha' "$AARCH64_BUNDLE")"
X86_TREE="$(jq -r '.git.tree_sha' "$X86_BUNDLE")"
ARM_ELF_SHA="$(sha256sum "$AARCH64_ELF" | awk '{print $1}')"
X86_ELF_SHA="$(sha256sum "$X86_ELF" | awk '{print $1}')"

[ "$ARM_HOST" != "$X86_HOST" ] || fail "SFC-033: aarch64 and x86_64 bundles claim the same host (${ARM_HOST}); independent peer hosts required"
[ "$ARM_REPLAY" != "$X86_REPLAY" ] || fail "SFC-033: aarch64 and x86_64 bundles share replay_id (${ARM_REPLAY})"
[ "$ARM_ELF_SHA" != "$X86_ELF_SHA" ] || fail "SFC-033: aarch64 and x86_64 ELFs have identical SHA-256 (${ARM_ELF_SHA})"
[ "$ARM_TREE" = "$X86_TREE" ] || fail "SFC-033: frozen git tree SHA mismatch between aarch64 (${ARM_TREE}) and x86_64 (${X86_TREE})"

# Ensure ZERO overlapping raw log SHA-256 digests between aarch64 and x86_64
if comm -12 <(sort -u "${TMP_WORK}/aarch64_seen_shas.txt") <(sort -u "${TMP_WORK}/x86_64_seen_shas.txt") | grep -q .; then
    fail "SFC-033: raw log SHA-256 overlap detected between aarch64 and x86_64 bundles (peer log reuse rejected)"
fi

# Emit conjunctive closure verdict if requested
if [ -n "$OUT_CONJUNCTIVE" ]; then
    mkdir -p "$(dirname "$OUT_CONJUNCTIVE")"
    jq -n \
        --arg schema "selune.sfc.dual-host-closure.v1" \
        --arg verified_at_utc "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
        --arg tree_sha "$ARM_TREE" \
        --arg arm_host "$ARM_HOST" \
        --arg arm_elf_sha "$ARM_ELF_SHA" \
        --arg arm_bundle_sha "$(sha256sum "$AARCH64_BUNDLE" | awk '{print $1}')" \
        --arg x86_host "$X86_HOST" \
        --arg x86_elf_sha "$X86_ELF_SHA" \
        --arg x86_bundle_sha "$(sha256sum "$X86_BUNDLE" | awk '{print $1}')" \
        --arg reg_sha "$(sha256sum "$TRUST_REGISTRY" | awk '{print $1}')" \
        --arg perm_sha "$(sha256sum "$PERM_MANIFEST" | awk '{print $1}')" \
        '{
            schema: $schema,
            evidence_ceiling: "L2",
            admitted: true,
            status: "proved",
            closes: ["JasminSf018", "R1-23", "R1-19"],
            upgrades: [],
            permanent_boundaries_preserved_sfc021: true,
            permanent_manifest_sha256: $perm_sha,
            trust_registry_sha256: $reg_sha,
            frozen_git_tree_sha: $tree_sha,
            verified_at_utc: $verified_at_utc,
            conjunctive_hosts: {
                aarch64: {
                    host: $arm_host,
                    elf_sha256: $arm_elf_sha,
                    bundle_sha256: $arm_bundle_sha,
                    status: "proved"
                },
                x86_64: {
                    host: $x86_host,
                    elf_sha256: $x86_elf_sha,
                    bundle_sha256: $x86_bundle_sha,
                    status: "proved"
                }
            }
        }' > "$OUT_CONJUNCTIVE"
fi

echo "PASS [verify-rel-bundle]: dual-host conjunctive closure VERIFIED (aarch64=${ARM_HOST}:${ARM_ELF_SHA:0:12} + x86_64=${X86_HOST}:${X86_ELF_SHA:0:12}, tree=${ARM_TREE:0:12}, SFC-002..005/021/024/033..035 OK)"
