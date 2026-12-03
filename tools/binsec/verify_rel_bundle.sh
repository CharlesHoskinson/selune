#!/usr/bin/env bash
# ==============================================================================
# Selune v0.4.0 Dual-Host Authenticated Linked-ELF Bundle Verifier
# Requirements: SFC-002, SFC-003, SFC-004, SFC-005, SFC-021, SFC-023, SFC-024,
#               SFC-025, SFC-033, SFC-034, SFC-035
# Closure Target: JasminSf018 / R1-23 (Conjunctive aarch64 + x86_64, L2 Ceiling)
#
# Enforces:
#   - Frozen full per-arch, dual-curve (curve_id=1 secp256k1 AND curve_id=2 P-256),
#     entry-symbol (including SFC-023 portable helpers mbcrypto_ct_mont_mul_mod_u256_ws
#     and mbcrypto_sha256_compress_sw_ws), profile, and property matrix for closure.
#   - Live ELF linked-graph reachability, frame-bound coverage, and exact analyzed
#     exit-PC + curve-callee probe verification in every raw BINSEC/Rel log.
#   - Any diagnostic/partial/subset run (mode != "closure") is strictly rejected.
#   - External BINSEC tool-lock (binsec, bitwuzla, unisim_archisec, opam export)
#     AND independent Stage-0 receipt schema + complete 4-cell fixture matrix
#     validation (zero generic admitted/proved shortcuts).
#   - Independent on-disk validation of all raw negative-control logs.
#   - Local SFC-021 permanent-boundary validation explicitly scoped as
#     `receipt_claim_validation` (source-policy immutability is enforced externally
#     by Warden WD-BOUNDARY-001 or pinned source-file hashes).
#
# Pure bash + jq + awk + sha256sum + readelf + llvm-objdump/objdump + openssl.
# Zero Python dependencies. Strictly fail-closed.
#
# Usage:
#   verify_rel_bundle.sh \
#     --aarch64-bundle <json> --aarch64-elf <elf> --aarch64-log-dir <dir> \
#     [--aarch64-helper-elf <elf>] \
#     --x86-64-bundle  <json> --x86-64-elf  <elf> --x86-64-log-dir  <dir> \
#     [--x86-64-helper-elf <elf>] \
#     --trust-registry <registry.json> \
#     [--tool-lock <tools/toolchain-locks/binsec-tool-lock.json>] \
#     [--stage0-receipt <receipts/sfc024-stage0-tool-qual-v040.json>] \
#     [--permanent-manifest <permanent-boundaries-v032.json>] \
#     [--out-conjunctive <verdict.json>]
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
SPECS_DIR="${SCRIPT_DIR}/specs"
REGISTER_JSON="${SPECS_DIR}/declassification_register.json"
DEFAULT_TOOL_LOCK="${REPO_ROOT}/tools/toolchain-locks/binsec-tool-lock.json"
DEFAULT_STAGE0_RECEIPT="${REPO_ROOT}/receipts/sfc024-stage0-tool-qual-v040.json"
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
AARCH64_HELPER_ELF=""
AARCH64_LOG_DIR=""
X86_BUNDLE=""
X86_ELF=""
X86_HELPER_ELF=""
X86_LOG_DIR=""
TRUST_REGISTRY=""
TOOL_LOCK="$DEFAULT_TOOL_LOCK"
STAGE0_RECEIPT="$DEFAULT_STAGE0_RECEIPT"
PERM_MANIFEST="$DEFAULT_PERM_MANIFEST"
OUT_CONJUNCTIVE=""

usage() {
    sed -n '1,38p' "$0" >&2
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --aarch64-bundle) AARCH64_BUNDLE="$2"; shift 2 ;;
        --aarch64-elf) AARCH64_ELF="$2"; shift 2 ;;
        --aarch64-helper-elf) AARCH64_HELPER_ELF="$2"; shift 2 ;;
        --aarch64-log-dir) AARCH64_LOG_DIR="$2"; shift 2 ;;
        --x86-64-bundle) X86_BUNDLE="$2"; shift 2 ;;
        --x86-64-elf) X86_ELF="$2"; shift 2 ;;
        --x86-64-helper-elf) X86_HELPER_ELF="$2"; shift 2 ;;
        --x86-64-log-dir) X86_LOG_DIR="$2"; shift 2 ;;
        --trust-registry) TRUST_REGISTRY="$2"; shift 2 ;;
        --tool-lock) TOOL_LOCK="$2"; shift 2 ;;
        --stage0-receipt) STAGE0_RECEIPT="$2"; shift 2 ;;
        --permanent-manifest) PERM_MANIFEST="$2"; shift 2 ;;
        --out-conjunctive) OUT_CONJUNCTIVE="$2"; shift 2 ;;
        --allow-subset-symbols) fail "SFC-002/033: --allow-subset-symbols is forbidden for closure verification (subsets are diagnostic-only)" ;;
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

if [ -n "$AARCH64_HELPER_ELF" ]; then
    test -s "$AARCH64_HELPER_ELF" || fail "SFC-023: missing or empty --aarch64-helper-elf"
fi
if [ -n "$X86_HELPER_ELF" ]; then
    test -s "$X86_HELPER_ELF" || fail "SFC-023: missing or empty --x86-64-helper-elf"
fi

test -n "$TRUST_REGISTRY" && test -s "$TRUST_REGISTRY" || fail "SFC-005: missing or empty --trust-registry"
test -s "$TOOL_LOCK"      || fail "SFC-024: missing external BINSEC tool lock: $TOOL_LOCK"
test -s "$STAGE0_RECEIPT" || fail "SFC-024: missing Stage-0 qualification receipt: $STAGE0_RECEIPT"
test -s "$PERM_MANIFEST"  || fail "SFC-021: missing permanent boundary manifest: $PERM_MANIFEST"

jq empty "$AARCH64_BUNDLE" 2>/dev/null || fail "invalid JSON in --aarch64-bundle"
jq empty "$X86_BUNDLE"     2>/dev/null || fail "invalid JSON in --x86-64-bundle"
jq empty "$TRUST_REGISTRY" 2>/dev/null || fail "invalid JSON in --trust-registry"
jq empty "$TOOL_LOCK"      2>/dev/null || fail "invalid JSON in --tool-lock"
jq empty "$STAGE0_RECEIPT" 2>/dev/null || fail "invalid JSON in --stage0-receipt"
jq empty "$PERM_MANIFEST"  2>/dev/null || fail "invalid JSON in --permanent-manifest"

TMP_WORK="$(mktemp -d "${TMPDIR:-/tmp}/c04-verify-bundle.XXXXXX")"
cleanup() {
    rm -rf "${TMP_WORK:?}"
}
trap cleanup EXIT

# ------------------------------------------------------------------------------
# 2. SFC-024: Independent External Tool-Lock & Stage-0 Qualification Validation
# ------------------------------------------------------------------------------
TOOL_LOCK_SHA="$(sha256sum "$TOOL_LOCK" | awk '{print $1}')"
STAGE0_RECEIPT_SHA="$(sha256sum "$STAGE0_RECEIPT" | awk '{print $1}')"

OPAM_EXPORT_REL="$(jq -r '.opam_switch.export_file // ""' "$TOOL_LOCK")"
OPAM_EXPORT_FILE="${REPO_ROOT}/${OPAM_EXPORT_REL}"
test -n "$OPAM_EXPORT_REL" && test -s "$OPAM_EXPORT_FILE" \
    || fail "SFC-024: missing opam switch export referenced by tool lock: ${OPAM_EXPORT_REL}"
OPAM_EXPORT_SHA="$(sha256sum "$OPAM_EXPORT_FILE" | awk '{print $1}')"

grep -Fq '"binsec.0.11.3"' "$OPAM_EXPORT_FILE" \
    && grep -Fq '"unisim_archisec.0.0.14"' "$OPAM_EXPORT_FILE" \
    || fail "SFC-024: opam switch export does not pin binsec.0.11.3 and unisim_archisec.0.0.14"

jq -e --arg osha "$OPAM_EXPORT_SHA" '
    (.schema == "silverfire.toolchain.binsec-lock.v1") and
    (.requirement == "SFC-024") and
    (.evidence_ceiling == "L0") and
    (.promotes_to_ct == false) and
    (.opam_switch.export_sha256 == $osha) and
    (.pinned_sources.binsec.version == "0.11.3") and
    (.pinned_sources.binsec.sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
    (.pinned_sources.unisim_archisec.version == "0.0.14") and
    (.pinned_sources.unisim_archisec.sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
    (.decoder_semantics_notes.unisim_archisec_version == "0.0.14") and
    (.pinned_sources.bitwuzla.version == "0.11.0") and
    (.hosts.muninn.arch == "aarch64") and
    (.hosts.muninn.binaries.binsec.sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
    (.hosts.muninn.binaries.bitwuzla.sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
    (.hosts.huginn.arch == "x86_64") and
    (.hosts.huginn.binaries.binsec.sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
    (.hosts.huginn.binaries.bitwuzla.sha256 | type == "string" and test("^[0-9a-f]{64}$"))
' "$TOOL_LOCK" >/dev/null || fail "SFC-024: external binsec-tool-lock.json failed schema/pin validation"

LOCK_MUNINN_BINSEC="$(jq -r '.hosts.muninn.binaries.binsec.sha256' "$TOOL_LOCK")"
LOCK_MUNINN_BITWUZLA="$(jq -r '.hosts.muninn.binaries.bitwuzla.sha256' "$TOOL_LOCK")"
LOCK_HUGINN_BINSEC="$(jq -r '.hosts.huginn.binaries.binsec.sha256' "$TOOL_LOCK")"
LOCK_HUGINN_BITWUZLA="$(jq -r '.hosts.huginn.binaries.bitwuzla.sha256' "$TOOL_LOCK")"
LOCK_UNISIM_SRC_SHA="$(jq -r '.pinned_sources.unisim_archisec.sha256' "$TOOL_LOCK")"

# Independently validate Stage-0 schema + complete 4-cell fixture matrix (rejects generic admitted/proved!)
jq -e \
    --arg lsha "$TOOL_LOCK_SHA" \
    --arg osha "$OPAM_EXPORT_SHA" \
    --arg m_bin "$LOCK_MUNINN_BINSEC" \
    --arg m_bit "$LOCK_MUNINN_BITWUZLA" \
    --arg h_bin "$LOCK_HUGINN_BINSEC" \
    --arg h_bit "$LOCK_HUGINN_BITWUZLA" \
    '
    def arm64_req_checks: [
        "s0_leak_secret_branch",
        "s0_leak_secret_load",
        "s0_leak_secret_div",
        "s0_leak_unwiped_spill",
        "s0_leak_callee_saved_reg",
        "s0_trap_forced_timeout",
        "s0_clean_control",
        "s0_arm64_raw_dit_unmodeled_fail_closed",
        "s0_arm64_leak_missing_dit_restore_pc_model",
        "s0_arm64_clean_dit_roundtrip_pc_model",
        "s0_arm64_trap_unknown_sysreg_s3_7_c15_c15_7"
    ];
    def x86_req_checks: [
        "s0_leak_secret_branch",
        "s0_leak_secret_load",
        "s0_leak_secret_div",
        "s0_leak_unwiped_spill",
        "s0_leak_callee_saved_reg",
        "s0_trap_forced_timeout",
        "s0_clean_control",
        "s0_x86_64_trap_unmodeled_sysreg_rdmsr"
    ];
    def cell_valid($c; $arch; $bsha; $zsha; $req):
        ($c | type == "object") and
        ($c.schema == "silverfire.binsec.stage0-run.v1") and
        ($c.arch == $arch) and
        ($c.status == "qualified") and
        ($c.stage0_qualified == true) and
        (($c.fail_count // 1) == 0) and
        (($c.pass_count // 0) >= ($req | length)) and
        ($c.analyzer.binsec_sha256 == $bsha) and
        ($c.analyzer.bitwuzla_sha256 == $zsha) and
        ($c.analyzer.smt_solver_flag == "bitwuzla:smtlib") and
        (($c.fixtures | type == "array") and (($c.fixtures | length) >= 8)) and
        (($c.checks | type == "array") and (all($c.checks[]; .passed == true and (.log_sha256 | type == "string" and test("^[0-9a-f]{64}$"))))) and
        (([$c.checks[] | select(.passed == true) | .check_id] | unique) as $got |
         all($req[]; . as $r | ($got | index($r)) != null));

    (.schema == "silverfire.sfc024.stage0-tool-qual.v1") and
    (.requirement == "SFC-024") and
    (.evidence_ceiling == "L0") and
    (.promotes_to_ct == false) and
    (.lock_artifacts.binsec_tool_lock.sha256 == $lsha) and
    (.lock_artifacts.opam_switch_export.sha256 == $osha) and
    (.decoder_qualification_findings.lifter == "unisim_archisec 0.0.14") and
    (.decoder_qualification_findings.arm64_silent_nop_or_havoc_detected == false) and
    (.decoder_qualification_findings.x86_64_silent_nop_or_havoc_detected == false) and
    (.decoder_qualification_findings.arm64_unknown_sysreg_s3_7_c15_c15_7_rejected_fail_closed == true) and
    (.decoder_qualification_findings.x86_64_rdmsr_rejected_fail_closed == true) and
    (.stage0_summary.binsec_stage0_qualified_both_hosts == true) and
    ((.stage0_summary.total_failed // 1) == 0) and
    ((.stage0_summary.total_checks // 0) >= 38) and
    (.stage0_summary.total_passed == .stage0_summary.total_checks) and
    cell_valid(.stage0_summary.cells.muninn_aarch64_clang; "aarch64"; $m_bin; $m_bit; arm64_req_checks) and
    cell_valid(.stage0_summary.cells.muninn_aarch64_gcc;   "aarch64"; $m_bin; $m_bit; arm64_req_checks) and
    cell_valid(.stage0_summary.cells.huginn_x86_64_clang;  "x86_64";  $h_bin; $h_bit; x86_req_checks) and
    cell_valid(.stage0_summary.cells.huginn_x86_64_gcc;    "x86_64";  $h_bin; $h_bit; x86_req_checks)
    ' "$STAGE0_RECEIPT" >/dev/null \
    || fail "SFC-024: Stage-0 qualification receipt failed strict schema, complete 4-cell fixture matrix, or tool-lock hash validation"

# Build unified SFC-021 forbidden permanent-row list for local receipt_claim_validation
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
# Helper: SFC-021 Local Receipt-Claim Permanent Boundary Validation (R1-#17)
# Scope: receipt_claim_validation ONLY. Source-policy immutability verification
# is enforced externally by Warden WD-BOUNDARY-001 or pinned source-file hashes.
# ------------------------------------------------------------------------------
check_sfc021_receipt_claim_validation() {
    local bundle="$1"
    local label="$2"

    jq -e '
        (.evidence_ceiling == "L2") and
        ((.upgradable // false) != true) and
        ((.promotes_to_ct // false) != true) and
        ((.promotesToConstantTimeProof // false) != true) and
        (
            [.. | objects | select((.upgradable? == true) or (.upgradable? == "true"))] | length == 0
        )
    ' "$bundle" >/dev/null || fail "SFC-021 [receipt_claim_validation:${label}]: violates L2 native ceiling or sets upgradable/promotes_to_ct illegally"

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
        fail "SFC-021 [receipt_claim_validation:${label}]: bundle attempts to close or upgrade permanent NonUpgradableEvidence boundary: ${hit}"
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

disassemble_live_elf() {
    local elf="$1"
    local live_arch="$2"
    local out_file="$3"
    local host_arch
    host_arch="$(uname -m)"
    if command -v llvm-objdump >/dev/null 2>&1; then
        llvm-objdump -d "$elf" > "$out_file"
    elif [ "$live_arch" = "$host_arch" ] && command -v objdump >/dev/null 2>&1; then
        objdump -d "$elf" > "$out_file"
    else
        fail "llvm-objdump required to disassemble cross-arch ELF (${live_arch} on ${host_arch})"
    fi
}

# Extract live linked call graph, entry frame bound, and exact returning exit PCs for an entry symbol
extract_live_entry_graph_json() {
    local disasm_file="$1"
    local arch="$2"
    local entry_sym="$3"

    awk -v root="$entry_sym" -v arch="$arch" '
    function base_fn(s,    prev) {
        do {
            prev = s
            sub(/\.(part|cold|isra|constprop|lto_priv|llvm)\..*$/, "", s)
            sub(/\.(cold)$/, "", s)
        } while (s != prev)
        return s
    }
    function parse_imm(tok) {
        gsub(/^#|\$/, "", tok)
        gsub(/[,;].*$/, "", tok)
        if (tok ~ /^0x[0-9a-fA-F]+$/) return strtonum(tok)
        if (tok ~ /^-?[0-9]+$/) return (tok + 0 < 0 ? -(tok + 0) : (tok + 0))
        return 0
    }
    /^[0-9a-fA-F]+[[:space:]]+<[^>]+>:[[:space:]]*$/ {
        fn = $2; sub(/^</, "", fn); sub(/>:$/, "", fn)
        cur = base_fn(fn)
        if (!(cur in fn_addr)) fn_addr[cur] = "0x" tolower($1)
        next
    }
    cur != "" && /^[[:space:]]*[0-9a-fA-F]+:[[:space:]]+/ {
        line = $0
        if (index(line, "\t") == 0) next
        pc_hex = "0x" tolower($1); sub(/:$/, "", pc_hex)
        sub(/^[^\t]+\t/, "", line)
        sub(/\/\/.*$/, "", line)
        sub(/[[:space:]]+#.*$/, "", line)
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
        if (line == "" || line ~ /^\./) next
        split(line, tok, /[[:space:]]+/)
        op = tolower(tok[1])
        rest = line; sub(/^[^[:space:]]+[[:space:]]*/, "", rest)

        if (arch == "aarch64") {
            if (op == "sub" && rest ~ /^sp,[[:space:]]*sp,[[:space:]]*#/) {
                imm = rest; sub(/^sp,[[:space:]]*sp,[[:space:]]*/, "", imm)
                fb = parse_imm(imm)
                if (fb > fn_sub[cur]) fn_sub[cur] = fb
            } else if ((op == "stp" || op == "str") && rest ~ /\[sp,[[:space:]]*#-([0-9]+|0x[0-9a-fA-F]+)\]!/) {
                match(rest, /#-(0x[0-9a-fA-F]+|[0-9]+)/)
                if (RSTART > 0) fn_pre[cur] += parse_imm(substr(rest, RSTART + 2, RLENGTH - 2))
            }
        } else {
            if (op == "push" || op == "pushq") {
                fn_pre[cur] += 8
            } else if ((op == "sub" || op == "subq") && rest ~ /,?[[:space:]]*%rsp$/) {
                imm = rest; sub(/,.*$/, "", imm)
                fb = parse_imm(imm)
                if (fb > fn_sub[cur]) fn_sub[cur] = fb
            }
        }

        if (op == "ret" || op == "retq" || op == "retaa" || op == "retab") {
            fn_rets[cur] = (fn_rets[cur] == "" ? pc_hex : fn_rets[cur] "," pc_hex)
        } else if ((op == "bl" || op == "call" || op == "callq" || op == "b" || op == "jmp" || op == "jmpq") && rest ~ /<[^>]+>/) {
            raw_c = rest; sub(/^.*</, "", raw_c); sub(/>.*$/, "", raw_c)
            if (raw_c !~ /\+/) {
                c = base_fn(raw_c)
                if (c != cur && c !~ /@plt$/) {
                    key = cur SUBSEP c
                    if (!(key in edge_seen)) {
                        edge_seen[key] = 1
                        adj_cnt[cur]++
                        adj[cur, adj_cnt[cur]] = c
                    }
                }
            }
        }
    }
    END {
        if (!(root in fn_addr)) {
            printf "0||0||\n"
            exit 0
        }
        q_head = 1; q_tail = 1; q[1] = root; vis[root] = 1
        while (q_head <= q_tail) {
            u = q[q_head++]
            n = adj_cnt[u] + 0
            for (i = 1; i <= n; i++) {
                v = adj[u, i]
                if (!(v in vis)) { vis[v] = 1; q[++q_tail] = v }
            }
        }
        root_fb = (fn_sub[root] + 0) + (fn_pre[root] + 0)
        max_callee_fb = 0; reach_csv = ""
        for (i = 2; i <= q_tail; i++) {
            v = q[i]
            reach_csv = (reach_csv == "" ? v : reach_csv "," v)
            vfb = (fn_sub[v] + 0) + (fn_pre[v] + 0)
            if (vfb > max_callee_fb) max_callee_fb = vfb
        }
        derived_bound = root_fb + max_callee_fb + (q_tail > 1 ? 32 : 16)
        printf "1|%s|%d|%s|%s\n", fn_addr[root], derived_bound, fn_rets[root], reach_csv
    }' "$disasm_file" | {
        IFS='|' read -r found addr derived_bound rets_csv reach_csv
        local rets_json="[]" reach_json="[]"
        if [ -n "${rets_csv:-}" ]; then
            rets_json="$(printf '%s' "$rets_csv" | jq -R 'split(",") | map(select(length > 0)) | sort | unique')"
        fi
        if [ -n "${reach_csv:-}" ]; then
            reach_json="$(printf '%s' "$reach_csv" | jq -R 'split(",") | map(select(length > 0)) | sort | unique')"
        fi
        jq -n \
            --argjson present "$([ "${found:-0}" -eq 1 ] && echo true || echo false)" \
            --arg entry_address "${addr:-}" \
            --argjson derived_stack_bound_bytes "${derived_bound:-0}" \
            --argjson ret_exit_pcs "$rets_json" \
            --argjson reachable_callees "$reach_json" \
            '{present: $present, entry_address: $entry_address, derived_stack_bound_bytes: $derived_stack_bound_bytes, ret_exit_pcs: $ret_exit_pcs, reachable_callees: $reachable_callees}'
    }
}

# ------------------------------------------------------------------------------
# Helper: Disassemble ELF(s), verify metadata, divs, linked graph & PC-bound DIT stubs
# ------------------------------------------------------------------------------
verify_live_elf_and_disasm() {
    local bundle="$1"
    local live_elf="$2"
    local live_helper_elf="$3"
    local expected_arch="$4"
    local label="$5"
    local out_meta_file="$6"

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
        '
        (.elf.sha256 == $live_sha) and
        (.elf.arch == $live_arch) and
        (.runner.arch == $live_arch) and
        (.elf.gnu_stack == "RW_noexec") and
        (.disassembly_audit.variable_latency_div_total == 0) and
        (.disassembly_audit.unresolved_calls_total == 0)
        ' "$bundle" >/dev/null || fail "SFC-005 [${label}]: live ELF SHA-256/arch/GNU_STACK mismatch or nonzero div/unresolved call count (live_sha=${live_sha})"

    local disasm="${TMP_WORK}/${label}_live.disasm"
    disassemble_live_elf "$live_elf" "$live_arch" "$disasm"

    local helper_disasm="$disasm"
    local helper_sha="$live_sha"
    if [ -n "$live_helper_elf" ]; then
        helper_sha="$(sha256sum "$live_helper_elf" | awk '{print $1}')"
        helper_disasm="${TMP_WORK}/${label}_helper_live.disasm"
        disassemble_live_elf "$live_helper_elf" "$live_arch" "$helper_disasm"
    fi

    # Require COMPLETE signing-core subject symbol coverage (no subset closure allowed)
    local expected_syms
    expected_syms="$(jq -c --arg a "$expected_arch" '.subject_symbols[$a].signing_core | sort' "$REGISTER_JSON")"
    jq -e --argjson want "$expected_syms" '
        ([.disassembly_audit.subject_symbols[] | select(.present == true) | .symbol] | sort) == $want
    ' "$bundle" >/dev/null || fail "SFC-033 [${label}]: subject symbol coverage incomplete vs declassification_register.json"

    local sym_list
    sym_list="$(jq -r --arg a "$expected_arch" '.subject_symbols[$a].signing_core[]' "$REGISTER_JSON")"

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
            printf("variable-latency %s in %s\n", op, cur); exit 0
        }
        if (arch == "x86_64" && (op ~ /^i?div[bwlq]?$/)) {
            printf("variable-latency %s in %s\n", op, cur); exit 0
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

    # Verify BOTH SFC-023 portable helpers exist in live helper ELF with 0 variable-latency divs & >=1 exit
    local helper_sym_list helper_err
    helper_sym_list="$(jq -r --arg a "$expected_arch" '.subject_symbols[$a].portable_helpers_sfc023[]' "$REGISTER_JSON")"
    helper_err="$(awk -v arch="$expected_arch" -v syms_nl="$helper_sym_list" '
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
            printf("variable-latency %s in %s\n", op, cur); exit 0
        }
        if (arch == "x86_64" && (op ~ /^i?div[bwlq]?$/)) {
            printf("variable-latency %s in %s\n", op, cur); exit 0
        }
        if (op == "ret" || op == "retq" || op == "retaa" || op == "retab") {
            exits[cur]++
        }
    }
    END {
        for (s in want) {
            if (!(s in seen)) { printf("missing SFC-023 helper %s in live ELF\n", s); exit 0 }
            if (exits[s] + 0 < 1) { printf("SFC-023 helper %s has zero returning exits in live ELF\n", s); exit 0 }
        }
    }' "$helper_disasm")"
    if [ -n "$helper_err" ]; then
        fail "SFC-023 [${label}]: live helper ELF check failed: ${helper_err}"
    fi

    # Recompute live linked call graph & frame bounds for signing core and portable helpers
    local sign_g mont_g sha_g
    sign_g="$(extract_live_entry_graph_json "$disasm" "$expected_arch" "sfj_vault_sign_core_ct_ws")"
    mont_g="$(extract_live_entry_graph_json "$helper_disasm" "$expected_arch" "mbcrypto_ct_mont_mul_mod_u256_ws")"
    sha_g="$(extract_live_entry_graph_json "$helper_disasm" "$expected_arch" "mbcrypto_sha256_compress_sw_ws")"

    local k1_callee p256_callee
    if [ "$expected_arch" = "aarch64" ]; then
        k1_callee="sfj_k1_sign_core_ct_arm_in_dit"
        p256_callee="sfj_p256_sign_core_ct_arm_in_dit"
    else
        k1_callee="sfj_k1_sign_core_ct_x86"
        p256_callee="sfj_p256_sign_core_ct_x86"
    fi

    printf '%s' "$sign_g" | jq -e --arg k1 "$k1_callee" --arg p256 "$p256_callee" --arg arch "$expected_arch" '
        (.present == true) and
        ((.ret_exit_pcs | length) >= 1) and
        (.derived_stack_bound_bytes <= 512) and
        ((.reachable_callees | index($k1)) != null) and
        ((.reachable_callees | index($p256)) != null) and
        (
            ($arch != "aarch64") or (
                ((.reachable_callees | index("sfj_arm_dit_enter")) != null) and
                ((.reachable_callees | index("sfj_arm_dit_is_active")) != null) and
                ((.reachable_callees | index("sfj_arm_dit_leave")) != null) and
                ((.reachable_callees | index("sfj_arm64_ws_wipe_verify_all")) != null)
            )
        )
    ' >/dev/null || fail "SFC-002 [${label}]: live linked call graph from sfj_vault_sign_core_ct_ws incomplete or stack bound exceeds 512B window"

    printf '%s' "$mont_g" | jq -e '(.present == true) and ((.ret_exit_pcs | length) >= 1) and (.derived_stack_bound_bytes <= 128)' >/dev/null \
        || fail "SFC-023 [${label}]: live entry graph for mbcrypto_ct_mont_mul_mod_u256_ws invalid or frame exceeds 128B window"
    printf '%s' "$sha_g" | jq -e '(.present == true) and ((.ret_exit_pcs | length) >= 1) and (.derived_stack_bound_bytes <= 128)' >/dev/null \
        || fail "SFC-023 [${label}]: live entry graph for mbcrypto_sha256_compress_sw_ws invalid or frame exceeds 128B window"

    # Save live extracted entry graphs + target ELF hashes for per-cell raw log verification
    jq -n \
        --arg primary_elf_sha "$live_sha" \
        --arg helper_elf_sha "$helper_sha" \
        --argjson sign "$sign_g" \
        --argjson mont "$mont_g" \
        --argjson sha "$sha_g" \
        '{
            primary_elf_sha: $primary_elf_sha,
            helper_elf_sha: $helper_elf_sha,
            entry_graphs: {
                sfj_vault_sign_core_ct_ws: $sign,
                mbcrypto_ct_mont_mul_mod_u256_ws: $mont,
                mbcrypto_sha256_compress_sw_ws: $sha
            }
        }' > "$out_meta_file"

    # On aarch64: re-verify EVERY declared PC-bound DIT stub matches live ELF machine word & owner symbol
    if [ "$expected_arch" = "aarch64" ]; then
        jq -e '
            (.disassembly_audit.dit_audit.unapproved_dit_or_sysreg_count == 0) and
            (.disassembly_audit.dit_audit.pc_bound_stubs | type == "array") and
            ((.disassembly_audit.dit_audit.pc_bound_stubs | length) >= 4)
        ' "$bundle" >/dev/null || fail "SFC-004 [${label}]: unapproved ARM64 DIT/sysreg instructions present or malformed dit_audit"

        local spc ssym sword skind
        while IFS='|' read -r spc ssym sword skind; do
            [ -n "$spc" ] || continue
            case "$ssym" in
                sfj_arm_dit_enter|sfj_arm_dit_is_active|sfj_arm_dit_leave) ;;
                *) fail "SFC-004 [${label}]: PC-bound DIT stub at ${spc} belongs to forbidden symbol '${ssym}'" ;;
            esac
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
# Helper: SFC-024 + SFC-002 Strict Raw Analyzer Log Verification (with entry/callee/exit probes)
# ------------------------------------------------------------------------------
verify_raw_matrix_log() {
    local log_path="$1"
    local want_sha="$2"
    local want_bytes="$3"
    local want_elf_sha="$4"
    local require_erasure="$5"
    local stubs_json="$6"
    local want_cell_id="$7"
    local want_entry="$8"
    local want_curve_id="$9"
    local want_callee="${10}"
    local expect_callee_hit="${11}"
    local valid_exit_pcs_json="${12}"
    local label="${13}"

    test -s "$log_path" || fail "SFC-005 [${label}]: missing or empty raw analyzer log: ${log_path}"

    local live_sha live_bytes
    live_sha="$(sha256sum "$log_path" | awk '{print $1}')"
    live_bytes="$(wc -c < "$log_path" | tr -d '[:space:]')"
    [ "$live_sha" = "$want_sha" ] || fail "SFC-005 [${label}]: raw log SHA-256 mismatch (live=${live_sha} declared=${want_sha})"
    [ "$live_bytes" = "$want_bytes" ] || fail "SFC-005 [${label}]: raw log byte length mismatch (live=${live_bytes} declared=${want_bytes})"

    # Raw log MUST bind exact live ELF SHA-256 and cell/entry/curve headers
    grep -Fq "$want_elf_sha" "$log_path" || fail "SFC-005 [${label}]: raw log does not bind live ELF SHA-256 (${want_elf_sha})"
    grep -Fxq "matrix_cell_id: ${want_cell_id}" "$log_path" || fail "SFC-002 [${label}]: raw log missing exact header 'matrix_cell_id: ${want_cell_id}'"
    grep -Fxq "entry_symbol: ${want_entry}" "$log_path" || fail "SFC-002 [${label}]: raw log missing exact header 'entry_symbol: ${want_entry}'"
    grep -Fxq "curve_id: ${want_curve_id}" "$log_path" || fail "SFC-002 [${label}]: raw log missing exact header 'curve_id: ${want_curve_id}'"

    # SFC-024 hard bans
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

    # Verify any stubbed PCs belong strictly to the live-verified PC-bound DIT stub table
    local stub_pc
    while IFS= read -r stub_pc; do
        [ -n "$stub_pc" ] || continue
        local norm_pc
        norm_pc="$(printf '0x%x' "$((stub_pc))")"
        if ! printf '%s' "$stubs_json" | jq -e --arg pc "$norm_pc" 'any(.[]; .pc == $pc and .approved_owner == true)' >/dev/null 2>&1; then
            fail "SFC-024 [${label}]: raw log references unapproved stubbed PC ${norm_pc} not in verified PC-bound DIT stub table"
        fi
    done < <(grep -iEo 'stubbed[[:space:]]+pc[[:space:]]+0x[0-9a-fA-F]+' "$log_path" | awk '{print $NF}' || true)

    # Require non-vacuous execution AND explicit secure/proved markers
    grep -iEq '\[checkct:info\][[:space:]]+[1-9][0-9]*[[:space:]]+visited path(s)? covering [1-9][0-9]* instruction' "$log_path" \
        || fail "SFC-024 [${label}]: raw log lacks non-vacuous visited paths/instructions count"
    grep -iEq 'Program status is[[:space:]]*:[[:space:]]*secure' "$log_path" \
        || fail "SFC-024 [${label}]: raw log missing 'Program status is : secure'"
    grep -iEq 'verdict:[[:space:]]*proved' "$log_path" \
        || fail "SFC-024 [${label}]: raw log missing explicit 'verdict: proved'"

    # R1-#2: Verify live BINSEC execution probes for entry symbol, curve callee, and returning exit PCs
    grep -Fq "\"SELUNE_ENTRY_HIT ${want_entry} curve=${want_curve_id}\"" "$log_path" \
        || fail "SFC-002 [${label}]: raw log missing live BINSEC entry probe for ${want_entry} curve=${want_curve_id}"

    if [ -n "$want_callee" ] && [ "$want_callee" != "none" ]; then
        if [ "$expect_callee_hit" -eq 1 ]; then
            grep -Fq "\"SELUNE_CURVE_CALLEE_HIT ${want_callee}\"" "$log_path" \
                || fail "SFC-002 [${label}]: raw log missing live BINSEC curve callee probe for ${want_callee} (curve_id=${want_curve_id} path not executed!)"
        else
            if grep -Fq "\"SELUNE_CURVE_CALLEE_HIT ${want_callee}\"" "$log_path"; then
                fail "SFC-025 [${label}]: secret curve callee ${want_callee} reached on hwcap=0 path"
            fi
        fi
    fi

    local hit_exit_pcs
    hit_exit_pcs="$(grep -Eo '"SELUNE_EXIT_PC_HIT 0x[0-9a-fA-F]+"' "$log_path" | awk '{gsub(/"/,"",$2); print tolower($2)}' | sort -u || true)"
    test -n "$hit_exit_pcs" || fail "SFC-002 [${label}]: raw log reached zero concrete returning exit PCs of ${want_entry}"

    local epc
    for epc in $hit_exit_pcs; do
        if ! printf '%s' "$valid_exit_pcs_json" | jq -e --arg pc "$epc" 'index($pc) != null' >/dev/null 2>&1; then
            fail "SFC-002 [${label}]: raw log exit PC ${epc} does not match any returning exit PC of ${want_entry} in live ELF"
        fi
    done

    if [ "$require_erasure" -eq 1 ]; then
        local er_line er_pass er_tot
        er_line="$(grep -iE '\[checkct:info\][[:space:]]+[0-9]+[[:space:]]*/[[:space:]]*[0-9]+[[:space:]]+secret erasure checks pass' "$log_path" | tail -n 1 || true)"
        test -n "$er_line" || fail "SFC-003/034/035/023 [${label}]: erasure log missing secret erasure check count"
        er_pass="$(printf '%s' "$er_line" | awk '{print $2}')"
        er_tot="$(printf '%s' "$er_line" | awk '{print $4}')"
        if [ "${er_tot:-0}" -lt 1 ] || [ "${er_pass:-0}" -ne "${er_tot:-0}" ]; then
            fail "SFC-003/034/035/023 [${label}]: secret erasure checks incomplete/failed (${er_pass:-0}/${er_tot:-0})"
        fi
    fi
}

# ------------------------------------------------------------------------------
# Helper: SFC-024 Independent Raw Negative-Control Log Verification (R1-#3)
# ------------------------------------------------------------------------------
verify_raw_control_log() {
    local ctrl_kind="$1"
    local log_path="$2"
    local want_sha="$3"
    local label="$4"

    test -s "$log_path" || fail "SFC-024 [${label}:${ctrl_kind}]: missing or empty raw control log: ${log_path}"
    local live_sha
    live_sha="$(sha256sum "$log_path" | awk '{print $1}')"
    [ "$live_sha" = "$want_sha" ] || fail "SFC-024 [${label}:${ctrl_kind}]: raw control log SHA-256 mismatch (live=${live_sha} declared=${want_sha})"

    case "$ctrl_kind" in
        leaky_branch)
            grep -q 'Program status is : insecure' "$log_path" \
                || fail "SFC-024 [${label}:leaky_branch]: raw control log did not report 'Program status is : insecure'"
            ;;
        dead_store)
            grep -qE 'Secret-erasure check failure|Assertion failed|Program status is : insecure' "$log_path" \
                || fail "SFC-024 [${label}:dead_store]: raw control log did not report secret-erasure/assertion failure"
            ;;
        unmodeled_sysreg)
            grep -q 'uninterpreted' "$log_path" && grep -q 'Program status is : unknown' "$log_path" \
                || fail "SFC-024 [${label}:unmodeled_sysreg]: raw control log did not fail closed with uninterpreted + unknown"
            ;;
        *) fail "internal error: unknown control kind ${ctrl_kind}" ;;
    esac
}

# ------------------------------------------------------------------------------
# Helper: Full Single-Host Bundle Verification
# ------------------------------------------------------------------------------
verify_single_host_bundle() {
    local bundle="$1"
    local live_elf="$2"
    local live_helper_elf="$3"
    local log_dir="$4"
    local expected_arch="$5"
    local label="$6"

    # 1. SFC-021 local receipt_claim_validation FIRST
    check_sfc021_receipt_claim_validation "$bundle" "$label"

    # Determine expected external lock binary hashes for this host architecture
    local want_binsec_sha want_bitwuzla_sha
    if [ "$expected_arch" = "aarch64" ]; then
        want_binsec_sha="$LOCK_MUNINN_BINSEC"
        want_bitwuzla_sha="$LOCK_MUNINN_BITWUZLA"
    else
        want_binsec_sha="$LOCK_HUGINN_BINSEC"
        want_bitwuzla_sha="$LOCK_HUGINN_BITWUZLA"
    fi

    # 2. Strict mode == "closure", status == "proved", admitted == true, exact tool-lock + Stage-0 pins
    jq -e \
        --arg arch "$expected_arch" \
        --arg bin_sha "$want_binsec_sha" \
        --arg bit_sha "$want_bitwuzla_sha" \
        --arg uni_sha "$LOCK_UNISIM_SRC_SHA" \
        --arg opam_sha "$OPAM_EXPORT_SHA" \
        --arg lock_sha "$TOOL_LOCK_SHA" \
        --arg s0_sha "$STAGE0_RECEIPT_SHA" \
        '
        (.schema == "selune.sfc.rel-bundle.v1") and
        (.mode == "closure") and
        (.evidence_ceiling == "L2") and
        (.admitted == true) and
        (.status == "proved") and
        (.runner.arch == $arch) and
        (.runner.host | type == "string" and length > 0) and
        (.runner.replay_id | type == "string" and length > 0) and
        (.git.tree_sha | type == "string" and test("^[0-9a-f]{40}$")) and
        (.analyzer.tool == "BINSEC/Rel") and
        (.analyzer.pinned_version == "0.11.3") and
        (.analyzer.pinned_version_prefix == "0.11") and
        (.analyzer.observed_version | type == "string" and contains("0.11.3")) and
        (.analyzer.binary_sha256 == $bin_sha) and
        (.analyzer.bitwuzla_sha256 == $bit_sha) and
        (.analyzer.unisim_archisec_version == "0.0.14") and
        (.analyzer.unisim_archisec_source_sha256 == $uni_sha) and
        (.analyzer.opam_export_sha256 == $opam_sha) and
        (.analyzer.tool_lock_sha256 == $lock_sha) and
        (.analyzer.tool_lock_verified == true) and
        ((.analyzer.required_flags | sort) == ["-checkct", "-sse"]) and
        (.analyzer.stage0_qualified == true) and
        (.analyzer.stage0_receipt_sha256 == $s0_sha) and
        (.proof_matrix.complete == true) and
        (.checks.sfc002_trace_equiv.status == "proved") and
        ((.checks.sfc002_trace_equiv.declassifications_used | sort) == ["low_s_normalization", "rfc6979_retry", "s_zero_check"]) and
        (.checks.sfc003_stack_erasure.status == "proved") and
        (.checks.sfc034_register_erasure.status == "proved") and
        (.checks.sfc035_workspace_erasure.status == "proved") and
        (.checks.sfc023_portable_helpers.status == "proved") and
        (.checks.controls.leaky_branch_control_rejected == true) and
        (.checks.controls.leaky_branch_log_path | type == "string" and length > 0 and . != "unavailable") and
        (.checks.controls.leaky_branch_log_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        (.checks.controls.dead_store_control_rejected == true) and
        (.checks.controls.dead_store_log_path | type == "string" and length > 0 and . != "unavailable") and
        (.checks.controls.dead_store_log_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        (.checks.controls.unmodeled_sysreg_rejected == true) and
        (.checks.controls.unmodeled_sysreg_log_path | type == "string" and length > 0 and . != "unavailable") and
        (.checks.controls.unmodeled_sysreg_log_sha256 | type == "string" and test("^[0-9a-f]{64}$")) and
        (
            ($arch != "aarch64") or (
                (.checks.sfc004_dit_restoration.status == "proved") and
                (.checks.sfc004_dit_restoration.dit_entry_0_status == "proved") and
                (.checks.sfc004_dit_restoration.dit_entry_1_status == "proved") and
                (.checks.sfc004_dit_restoration.hwcap_absent_status == "proved")
            )
        )
        ' "$bundle" >/dev/null || fail "SFC-005/024 [${label}]: bundle mode!=closure, tool-lock/Stage-0 hash mismatch, declassifications, controls, or check verdicts invalid/incomplete"

    # 3. Cryptographic Ed25519 signature verification (SFC-005)
    verify_bundle_signature "$bundle" "$expected_arch" "$label"

    # 4. Live ELF digest, GNU_STACK, disassembly, linked call graph, frame bounds, & PC-bound DIT stubs
    local live_meta="${TMP_WORK}/${label}_live_meta.json"
    verify_live_elf_and_disasm "$bundle" "$live_elf" "$live_helper_elf" "$expected_arch" "$label" "$live_meta"

    local live_primary_sha live_helper_sha stubs_json
    live_primary_sha="$(jq -r '.primary_elf_sha' "$live_meta")"
    live_helper_sha="$(jq -r '.helper_elf_sha' "$live_meta")"
    stubs_json="$(jq -c '.disassembly_audit.dit_audit.pc_bound_stubs // []' "$bundle")"

    # 5. R1-#2: Verify EXACT frozen per-architecture, dual-curve, entry, profile, and property matrix
    local expected_matrix_json k1_callee p256_callee main_prof
    if [ "$expected_arch" = "aarch64" ]; then
        k1_callee="sfj_k1_sign_core_ct_arm_in_dit"
        p256_callee="sfj_p256_sign_core_ct_arm_in_dit"
        main_prof="dit_hwcap1"
        expected_matrix_json='[
            {"id":"sfc002_trace_equiv__k1","prop":"sfc002_trace_equiv","entry":"sfj_vault_sign_core_ct_ws","cid":1,"curve":"secp256k1","prof":"dit_hwcap1","callee":"sfj_k1_sign_core_ct_arm_in_dit","expect_callee":1,"erasure":0,"is_helper":0},
            {"id":"sfc002_trace_equiv__p256","prop":"sfc002_trace_equiv","entry":"sfj_vault_sign_core_ct_ws","cid":2,"curve":"p256","prof":"dit_hwcap1","callee":"sfj_p256_sign_core_ct_arm_in_dit","expect_callee":1,"erasure":0,"is_helper":0},
            {"id":"sfc003_stack_erasure__k1","prop":"sfc003_stack_erasure","entry":"sfj_vault_sign_core_ct_ws","cid":1,"curve":"secp256k1","prof":"dit_hwcap1","callee":"sfj_k1_sign_core_ct_arm_in_dit","expect_callee":1,"erasure":1,"is_helper":0},
            {"id":"sfc003_stack_erasure__p256","prop":"sfc003_stack_erasure","entry":"sfj_vault_sign_core_ct_ws","cid":2,"curve":"p256","prof":"dit_hwcap1","callee":"sfj_p256_sign_core_ct_arm_in_dit","expect_callee":1,"erasure":1,"is_helper":0},
            {"id":"sfc034_register_erasure__k1","prop":"sfc034_register_erasure","entry":"sfj_vault_sign_core_ct_ws","cid":1,"curve":"secp256k1","prof":"dit_hwcap1","callee":"sfj_k1_sign_core_ct_arm_in_dit","expect_callee":1,"erasure":1,"is_helper":0},
            {"id":"sfc034_register_erasure__p256","prop":"sfc034_register_erasure","entry":"sfj_vault_sign_core_ct_ws","cid":2,"curve":"p256","prof":"dit_hwcap1","callee":"sfj_p256_sign_core_ct_arm_in_dit","expect_callee":1,"erasure":1,"is_helper":0},
            {"id":"sfc035_workspace_erasure__k1","prop":"sfc035_workspace_erasure","entry":"sfj_vault_sign_core_ct_ws","cid":1,"curve":"secp256k1","prof":"dit_hwcap1","callee":"sfj_k1_sign_core_ct_arm_in_dit","expect_callee":1,"erasure":1,"is_helper":0},
            {"id":"sfc035_workspace_erasure__p256","prop":"sfc035_workspace_erasure","entry":"sfj_vault_sign_core_ct_ws","cid":2,"curve":"p256","prof":"dit_hwcap1","callee":"sfj_p256_sign_core_ct_arm_in_dit","expect_callee":1,"erasure":1,"is_helper":0},
            {"id":"sfc004_dit0__k1","prop":"sfc004_dit_restoration","entry":"sfj_vault_sign_core_ct_ws","cid":1,"curve":"secp256k1","prof":"dit_entry_0_hwcap1","callee":"sfj_k1_sign_core_ct_arm_in_dit","expect_callee":1,"erasure":0,"is_helper":0},
            {"id":"sfc004_dit1__k1","prop":"sfc004_dit_restoration","entry":"sfj_vault_sign_core_ct_ws","cid":1,"curve":"secp256k1","prof":"dit_entry_1_hwcap1","callee":"sfj_k1_sign_core_ct_arm_in_dit","expect_callee":1,"erasure":0,"is_helper":0},
            {"id":"sfc025_hwcap0__k1","prop":"sfc004_dit_restoration","entry":"sfj_vault_sign_core_ct_ws","cid":1,"curve":"secp256k1","prof":"hwcap_absent","callee":"sfj_k1_sign_core_ct_arm_in_dit","expect_callee":0,"erasure":0,"is_helper":0},
            {"id":"sfc004_dit0__p256","prop":"sfc004_dit_restoration","entry":"sfj_vault_sign_core_ct_ws","cid":2,"curve":"p256","prof":"dit_entry_0_hwcap1","callee":"sfj_p256_sign_core_ct_arm_in_dit","expect_callee":1,"erasure":0,"is_helper":0},
            {"id":"sfc004_dit1__p256","prop":"sfc004_dit_restoration","entry":"sfj_vault_sign_core_ct_ws","cid":2,"curve":"p256","prof":"dit_entry_1_hwcap1","callee":"sfj_p256_sign_core_ct_arm_in_dit","expect_callee":1,"erasure":0,"is_helper":0},
            {"id":"sfc025_hwcap0__p256","prop":"sfc004_dit_restoration","entry":"sfj_vault_sign_core_ct_ws","cid":2,"curve":"p256","prof":"hwcap_absent","callee":"sfj_p256_sign_core_ct_arm_in_dit","expect_callee":0,"erasure":0,"is_helper":0},
            {"id":"sfc023_helper__mbcrypto_ct_mont_mul_mod_u256_ws","prop":"sfc023_portable_helper_ct_erasure","entry":"mbcrypto_ct_mont_mul_mod_u256_ws","cid":0,"curve":"portable_helper","prof":"portable_helper","callee":"none","expect_callee":0,"erasure":1,"is_helper":1},
            {"id":"sfc023_helper__mbcrypto_sha256_compress_sw_ws","prop":"sfc023_portable_helper_ct_erasure","entry":"mbcrypto_sha256_compress_sw_ws","cid":0,"curve":"portable_helper","prof":"portable_helper","callee":"none","expect_callee":0,"erasure":1,"is_helper":1}
        ]'
    else
        k1_callee="sfj_k1_sign_core_ct_x86"
        p256_callee="sfj_p256_sign_core_ct_x86"
        main_prof="adx_bmi2_1"
        expected_matrix_json='[
            {"id":"sfc002_trace_equiv__k1","prop":"sfc002_trace_equiv","entry":"sfj_vault_sign_core_ct_ws","cid":1,"curve":"secp256k1","prof":"adx_bmi2_1","callee":"sfj_k1_sign_core_ct_x86","expect_callee":1,"erasure":0,"is_helper":0},
            {"id":"sfc002_trace_equiv__p256","prop":"sfc002_trace_equiv","entry":"sfj_vault_sign_core_ct_ws","cid":2,"curve":"p256","prof":"adx_bmi2_1","callee":"sfj_p256_sign_core_ct_x86","expect_callee":1,"erasure":0,"is_helper":0},
            {"id":"sfc003_stack_erasure__k1","prop":"sfc003_stack_erasure","entry":"sfj_vault_sign_core_ct_ws","cid":1,"curve":"secp256k1","prof":"adx_bmi2_1","callee":"sfj_k1_sign_core_ct_x86","expect_callee":1,"erasure":1,"is_helper":0},
            {"id":"sfc003_stack_erasure__p256","prop":"sfc003_stack_erasure","entry":"sfj_vault_sign_core_ct_ws","cid":2,"curve":"p256","prof":"adx_bmi2_1","callee":"sfj_p256_sign_core_ct_x86","expect_callee":1,"erasure":1,"is_helper":0},
            {"id":"sfc034_register_erasure__k1","prop":"sfc034_register_erasure","entry":"sfj_vault_sign_core_ct_ws","cid":1,"curve":"secp256k1","prof":"adx_bmi2_1","callee":"sfj_k1_sign_core_ct_x86","expect_callee":1,"erasure":1,"is_helper":0},
            {"id":"sfc034_register_erasure__p256","prop":"sfc034_register_erasure","entry":"sfj_vault_sign_core_ct_ws","cid":2,"curve":"p256","prof":"adx_bmi2_1","callee":"sfj_p256_sign_core_ct_x86","expect_callee":1,"erasure":1,"is_helper":0},
            {"id":"sfc035_workspace_erasure__k1","prop":"sfc035_workspace_erasure","entry":"sfj_vault_sign_core_ct_ws","cid":1,"curve":"secp256k1","prof":"adx_bmi2_1","callee":"sfj_k1_sign_core_ct_x86","expect_callee":1,"erasure":1,"is_helper":0},
            {"id":"sfc035_workspace_erasure__p256","prop":"sfc035_workspace_erasure","entry":"sfj_vault_sign_core_ct_ws","cid":2,"curve":"p256","prof":"adx_bmi2_1","callee":"sfj_p256_sign_core_ct_x86","expect_callee":1,"erasure":1,"is_helper":0},
            {"id":"sfc023_helper__mbcrypto_ct_mont_mul_mod_u256_ws","prop":"sfc023_portable_helper_ct_erasure","entry":"mbcrypto_ct_mont_mul_mod_u256_ws","cid":0,"curve":"portable_helper","prof":"portable_helper","callee":"none","expect_callee":0,"erasure":1,"is_helper":1},
            {"id":"sfc023_helper__mbcrypto_sha256_compress_sw_ws","prop":"sfc023_portable_helper_ct_erasure","entry":"mbcrypto_sha256_compress_sw_ws","cid":0,"curve":"portable_helper","prof":"portable_helper","callee":"none","expect_callee":0,"erasure":1,"is_helper":1}
        ]'
    fi

    local expected_ids_json
    expected_ids_json="$(printf '%s' "$expected_matrix_json" | jq -c 'map(.id) | sort')"
    jq -e --argjson want "$expected_ids_json" '
        (.proof_matrix.cells | type == "object") and
        ((.proof_matrix.cells | keys | sort) == $want) and
        ((.proof_matrix.executed_cell_ids | sort) == $want)
    ' "$bundle" >/dev/null || fail "SFC-002 [${label}]: incomplete proof_matrix (missing dual-curve P-256 or SFC-023 portable helper cells)"

    local seen_shas_file="${TMP_WORK}/${label}_seen_shas.txt"
    : > "$seen_shas_file"

    local m_id m_prop m_entry m_cid m_curve m_prof m_callee m_exp_callee m_erasure m_is_helper
    while IFS=$'\t' read -r m_id m_prop m_entry m_cid m_curve m_prof m_callee m_exp_callee m_erasure m_is_helper; do
        local want_elf_sha valid_exits_json
        if [ "$m_is_helper" -eq 1 ]; then
            want_elf_sha="$live_helper_sha"
        else
            want_elf_sha="$live_primary_sha"
        fi
        valid_exits_json="$(jq -c --arg e "$m_entry" '.entry_graphs[$e].ret_exit_pcs' "$live_meta")"

        jq -e \
            --arg id "$m_id" \
            --arg arch "$expected_arch" \
            --arg prop "$m_prop" \
            --arg entry "$m_entry" \
            --argjson cid "$m_cid" \
            --arg curve "$m_curve" \
            --arg prof "$m_prof" \
            --arg callee "$m_callee" \
            --arg esha "$want_elf_sha" \
            '
            .proof_matrix.cells[$id] |
            (.status == "proved") and
            (.arch == $arch) and
            (.property == $prop) and
            (.entry_symbol == $entry) and
            (.curve_id == $cid) and
            (.curve == $curve) and
            (.profile == $prof) and
            (.expected_callee == $callee) and
            (.target_elf_sha256 == $esha) and
            (.entry_hit == true) and
            ((.analyzed_exit_pcs | type == "array") and ((.analyzed_exit_pcs | length) >= 1)) and
            ((.unmodeled_instructions | length) == 0)
            ' "$bundle" >/dev/null || fail "SFC-002 [${label}:${m_id}]: matrix cell metadata, status, or entry/exit binding invalid"

        local rpath rsha rbytes cmdline
        rpath="$(jq -r --arg id "$m_id" '.proof_matrix.cells[$id].raw_log_path // ""' "$bundle")"
        rsha="$(jq -r --arg id "$m_id" '.proof_matrix.cells[$id].raw_log_sha256 // ""' "$bundle")"
        rbytes="$(jq -r --arg id "$m_id" '.proof_matrix.cells[$id].raw_log_bytes // 0' "$bundle")"
        cmdline="$(jq -r --arg id "$m_id" '.proof_matrix.cells[$id].command_line // ""' "$bundle")"

        printf '%s' "$cmdline" | grep -Fq -- '-sse' || fail "SFC-005 [${label}:${m_id}]: command_line missing -sse"
        printf '%s' "$cmdline" | grep -Fq -- '-checkct' || fail "SFC-005 [${label}:${m_id}]: command_line missing -checkct"
        printf '%s' "$cmdline" | grep -Fq -- 'bitwuzla' || fail "SFC-005 [${label}:${m_id}]: command_line missing pinned bitwuzla solver"
        test -n "$rpath" && [ "$rpath" != "unavailable" ] || fail "SFC-005 [${label}:${m_id}]: missing raw_log_path"

        case "$rpath" in
            */*|*..*) fail "SFC-005 [${label}:${m_id}]: raw_log_path must be a safe basename (got '${rpath}')" ;;
        esac

        if grep -Fxq "$rsha" "$seen_shas_file"; then
            fail "SFC-003/034/035 [${label}:${m_id}]: aliased raw log SHA-256 (${rsha}); each matrix cell requires an independent run log"
        fi
        echo "$rsha" >> "$seen_shas_file"

        verify_raw_matrix_log \
            "${log_dir}/${rpath}" "$rsha" "$rbytes" "$want_elf_sha" "$m_erasure" "$stubs_json" \
            "$m_id" "$m_entry" "$m_cid" "$m_callee" "$m_exp_callee" "$valid_exits_json" \
            "${label}:${m_id}"
    done < <(printf '%s' "$expected_matrix_json" | jq -r '.[] | [.id, .prop, .entry, .cid, .curve, .prof, .callee, .expect_callee, .erasure, .is_helper] | @tsv')

    # 6. Independently validate all 3 raw negative-control logs on disk (R1-#3)
    local ckind cpath csha
    for ckind in leaky_branch dead_store unmodeled_sysreg; do
        cpath="$(jq -r --arg k "${ckind}_log_path" '.checks.controls[$k] // ""' "$bundle")"
        csha="$(jq -r --arg k "${ckind}_log_sha256" '.checks.controls[$k] // ""' "$bundle")"
        case "$cpath" in
            ""|unavailable|*/*|*..*)
                fail "SFC-024 [${label}:${ckind}]: control log path must be a safe basename (got '${cpath}')"
                ;;
        esac
        if grep -Fxq "$csha" "$seen_shas_file"; then
            fail "SFC-024 [${label}:${ckind}]: control log SHA-256 (${csha}) aliases another log"
        fi
        echo "$csha" >> "$seen_shas_file"
        verify_raw_control_log "$ckind" "${log_dir}/${cpath}" "$csha" "$label"
    done
}

# ------------------------------------------------------------------------------
# Execute Full Single-Host Verification on BOTH Architectures
# ------------------------------------------------------------------------------
verify_single_host_bundle "$AARCH64_BUNDLE" "$AARCH64_ELF" "$AARCH64_HELPER_ELF" "$AARCH64_LOG_DIR" "aarch64" "aarch64"
verify_single_host_bundle "$X86_BUNDLE"     "$X86_ELF"     "$X86_HELPER_ELF"     "$X86_LOG_DIR"     "x86_64"  "x86_64"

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
        --arg tool_lock_sha "$TOOL_LOCK_SHA" \
        --arg stage0_sha "$STAGE0_RECEIPT_SHA" \
        --arg perm_sha "$(sha256sum "$PERM_MANIFEST" | awk '{print $1}')" \
        '{
            schema: $schema,
            mode: "closure",
            evidence_ceiling: "L2",
            admitted: true,
            status: "proved",
            closes: ["JasminSf018", "R1-23", "R1-19"],
            upgrades: [],
            permanent_boundary_check_sfc021: {
                scope: "receipt_claim_validation",
                receipt_claims_clean: true,
                source_policy_immutability_verified_locally: false,
                external_enforcement: "Source-policy immutability is NOT verified by this local bundle verifier; it MUST be enforced externally by Warden WD-BOUNDARY-001 or pinned source-file hashes on the audited tree.",
                permanent_manifest_sha256: $perm_sha
            },
            tool_lock_sha256: $tool_lock_sha,
            stage0_receipt_sha256: $stage0_sha,
            trust_registry_sha256: $reg_sha,
            frozen_git_tree_sha: $tree_sha,
            verified_at_utc: $verified_at_utc,
            conjunctive_hosts: {
                aarch64: {
                    host: $arm_host,
                    elf_sha256: $arm_elf_sha,
                    bundle_sha256: $arm_bundle_sha,
                    matrix_cells_verified: 16,
                    curves_verified: ["secp256k1", "p256"],
                    sfc023_helpers_verified: ["mbcrypto_ct_mont_mul_mod_u256_ws", "mbcrypto_sha256_compress_sw_ws"],
                    status: "proved"
                },
                x86_64: {
                    host: $x86_host,
                    elf_sha256: $x86_elf_sha,
                    bundle_sha256: $x86_bundle_sha,
                    matrix_cells_verified: 10,
                    curves_verified: ["secp256k1", "p256"],
                    sfc023_helpers_verified: ["mbcrypto_ct_mont_mul_mod_u256_ws", "mbcrypto_sha256_compress_sw_ws"],
                    status: "proved"
                }
            }
        }' > "$OUT_CONJUNCTIVE"
fi

echo "PASS [verify-rel-bundle]: dual-host conjunctive closure VERIFIED (aarch64=${ARM_HOST}:${ARM_ELF_SHA:0:12}[16 cells] + x86_64=${X86_HOST}:${X86_ELF_SHA:0:12}[10 cells], tree=${ARM_TREE:0:12}, tool-lock+Stage0 OK, SFC-021 receipt_claim_validation OK)"
