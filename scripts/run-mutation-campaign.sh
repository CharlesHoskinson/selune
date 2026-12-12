#!/usr/bin/env bash
# Selûne Standing Cryptographic & Assurance Mutation Campaign (F5)
# Pure POSIX bash + coreutils (ZERO Python!).
#
# Modes:
#   --fast        Run fast smoke subset across all 7 assurance layers
#   --full        Run complete seeded matrix (10 M01..M13, 02 P1..P4 & K1..K11,
#                 06 M1..M5, 07 M1..M11, 09 E1/E4, 01 L1..L6, LEAN mutAdd & True)
#   --mutant ID   Run one or more comma-separated mutant IDs
#   --dry-run     Validate mutant catalog & target files without modifying anything
#   --self-test   Prove mutation apply, trap-guarded SHA-256 restore, and JSON receipt
#                 emission in an isolated temp directory (never touches repo files)
#   --out PATH    Output JSON receipt path (default:
#                 openspec/changes/selune-ecdsa/receipts/mutation-campaign-receipt.json)
#   --root DIR    Repository root override
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
MODE="fast"
MUTANT_FILTER=""
DRY_RUN=0
SELF_TEST=0
OUT_PATH=""

usage() {
  cat <<'EOF'
Usage: scripts/run-mutation-campaign.sh [OPTIONS]

Options:
  --fast           Run representative smoke subset across all layers (default)
  --full           Run complete 50-mutant seeded assurance matrix
  --mutant ID,...  Run only specific mutant IDs (comma-separated)
  --dry-run        Validate catalog, targets, and restore setup without mutating files
  --self-test      Run isolated scratch self-test proving trap restore & JSON output
  --out PATH       JSON kill-matrix receipt destination
  --root DIR       Repository root (default: auto-detected from script location)
  -h, --help       Show this help
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --fast)      MODE="fast"; shift ;;
    --full)      MODE="full"; shift ;;
    --dry-run)   DRY_RUN=1; shift ;;
    --self-test) SELF_TEST=1; shift ;;
    --mutant)
      [ $# -ge 2 ] || { echo "ERROR: --mutant requires an ID list" >&2; exit 2; }
      MODE="custom"
      MUTANT_FILTER="$2"
      shift 2
      ;;
    --out)
      [ $# -ge 2 ] || { echo "ERROR: --out requires a file path" >&2; exit 2; }
      OUT_PATH="$2"
      shift 2
      ;;
    --root)
      [ $# -ge 2 ] || { echo "ERROR: --root requires a directory" >&2; exit 2; }
      REPO_ROOT="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

[ -n "$OUT_PATH" ] || OUT_PATH="$REPO_ROOT/openspec/changes/selune-ecdsa/receipts/mutation-campaign-receipt.json"

for _p in "${MOON_HOME:-$HOME/.moon}/bin" "$HOME/.elan/bin" "$HOME/.local/bin"; do
  if [ -d "$_p" ] && [[ ":$PATH:" != *":$_p:"* ]]; then
    PATH="$_p:$PATH"
  fi
done
export PATH
export LC_ALL=C
export TZ=UTC

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/selune-mut-campaign.XXXXXX")"
BACKUP_FILE="${WORK_DIR}/active.backup"
LEAN_BACKUP_DIR="${WORK_DIR}/lean-backup"
ACTIVE_TARGET=""
ACTIVE_SHA256=""
ACTIVE_LEAN_STEM=""

# ---------------------------------------------------------------------------
# Ironclad trap-guarded restoration: ALWAYS restores mutated file byte-for-byte
# ---------------------------------------------------------------------------
backup_lean_artifacts() {
  local tgt="$1"
  ACTIVE_LEAN_STEM=""
  rm -rf "${LEAN_BACKUP_DIR:?}"
  case "$tgt" in
    "$REPO_ROOT"/spec/*.lean)
      local stem
      stem="$(basename "$tgt" .lean)"
      ACTIVE_LEAN_STEM="$stem"
      mkdir -p "${LEAN_BACKUP_DIR}/lib" "${LEAN_BACKUP_DIR}/ir"
      local f
      for f in "$REPO_ROOT/spec/.lake/build/lib/lean/${stem}."*; do
        [ -e "$f" ] && cp -pf "$f" "${LEAN_BACKUP_DIR}/lib/"
      done
      for f in "$REPO_ROOT/spec/.lake/build/ir/${stem}."*; do
        [ -e "$f" ] && cp -pf "$f" "${LEAN_BACKUP_DIR}/ir/"
      done
      ;;
  esac
}

restore_active_file() {
  if [ -n "$ACTIVE_TARGET" ] && [ -f "$BACKUP_FILE" ]; then
    cp -pf "$BACKUP_FILE" "$ACTIVE_TARGET"
    local cur_sha=""
    cur_sha="$(sha256sum "$ACTIVE_TARGET" | awk '{print $1}')"
    if [ -n "$ACTIVE_SHA256" ] && [ "$cur_sha" != "$ACTIVE_SHA256" ]; then
      echo "[mut-campaign] CRITICAL: restore SHA-256 mismatch on ${ACTIVE_TARGET}!" >&2
    fi
    if [ -n "$ACTIVE_LEAN_STEM" ]; then
      local f
      rm -f "$REPO_ROOT/spec/.lake/build/lib/lean/${ACTIVE_LEAN_STEM:?}."* \
            "$REPO_ROOT/spec/.lake/build/ir/${ACTIVE_LEAN_STEM:?}."* 2>/dev/null || true
      for f in "${LEAN_BACKUP_DIR}/lib/"*; do
        [ -e "$f" ] && cp -pf "$f" "$REPO_ROOT/spec/.lake/build/lib/lean/"
      done
      for f in "${LEAN_BACKUP_DIR}/ir/"*; do
        [ -e "$f" ] && cp -pf "$f" "$REPO_ROOT/spec/.lake/build/ir/"
      done
      rm -rf "${LEAN_BACKUP_DIR:?}"
      ACTIVE_LEAN_STEM=""
    fi
    rm -f "${BACKUP_FILE:?}"
    ACTIVE_TARGET=""
    ACTIVE_SHA256=""
  fi
}

cleanup_all() {
  restore_active_file
  rm -rf "${WORK_DIR:?}"
}
trap cleanup_all EXIT INT TERM HUP

# ---------------------------------------------------------------------------
# Memory-capped execution helper (systemd-run --user --scope when available)
# ---------------------------------------------------------------------------
USE_SCOPE=0
if [ "${SELUNE_NO_SCOPE:-0}" != "1" ] && command -v systemd-run >/dev/null 2>&1; then
  if systemd-run --user --scope -p MemoryMax=1G -p MemorySwapMax=256M -- true >/dev/null 2>&1; then
    USE_SCOPE=1
  fi
fi

run_capped() {
  local timeout_sec="$1"
  shift
  if [ "$USE_SCOPE" -eq 1 ]; then
    timeout "${timeout_sec}" systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=2G -- "$@"
  else
    timeout "${timeout_sec}" "$@"
  fi
}

json_escape() {
  printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/\t/\\t/g' | tr '\n' ' '
}

# ---------------------------------------------------------------------------
# Pure bash/awk single-occurrence string substitution (ZERO Python!)
# Returns 0 if substitution changed file bytes, 1 if pattern not found.
# ---------------------------------------------------------------------------
apply_literal_replace() {
  local target="$1"
  local old_str="$2"
  local new_str="$3"
  local tmp_out="${WORK_DIR}/mutated.tmp"
  if awk -v old="$old_str" -v rep="$new_str" '
    BEGIN { done = 0 }
    {
      if (!done) {
        idx = index($0, old)
        if (idx > 0) {
          print substr($0, 1, idx - 1) rep substr($0, idx + length(old))
          done = 1
          next
        }
      }
      print $0
    }
    END { exit (done ? 0 : 1) }
  ' "$target" > "$tmp_out"; then
    mv -f "$tmp_out" "$target"
    return 0
  else
    rm -f "${tmp_out:?}"
    return 1
  fi
}

# ---------------------------------------------------------------------------
# Complete Seeded Mutant Catalog (F5)
# Format: ID | FAMILY | IN_FAST | TARGET_REL | LAYERS | DESCRIPTION
# ---------------------------------------------------------------------------
CATALOG=(
  # Family 10: Lane 10 red-team production mutants (M01..M13)
  "10-M01|10-red-team|1|libs/crypto_field/fe9.mbt|unit-field,mirror-diff,warden-crypto|fe9_secp_store_canon folds 976 instead of 977"
  "10-M02|10-red-team|0|libs/crypto_field/mont.mbt|unit-field,mirror-diff,warden-crypto|ct_sub_if_ge_pure mask forced to 0"
  "10-M03|10-red-team|0|libs/crypto_curve/fast_secp256k1.mbt|unit-curve,warden-crypto|verify_x_matches_r_secp256k1 swaps fe9_secp_mul to fe9_p256_mul"
  "10-M04|10-red-team|0|libs/crypto_field/secp256k1.mbt|unit-field,warden-crypto|is_low_s_choice_secp256k1 rejects s == floor(n/2)"
  "10-M05|10-red-team|0|libs/crypto_curve/fast_secp256k1.mbt|unit-curve,warden-crypto|drop r+n verify branch in fast_secp256k1"
  "10-M06|10-red-team|1|libs/crypto_ffi/csrc/mbcrypto.c|unit-ecdsa,ct-digest,warden-crypto|C RFC 6979 DRBG reuses first candidate regardless of retry_idx"
  "10-M07|10-red-team|0|libs/crypto_ecdsa/sign.mbt|ct-digest,warden-crypto|sign uses non-CT k_nz.inv_public() for secret nonce inverse"
  "10-M08|10-red-team|0|libs/crypto_ecdsa/sign.mbt|unit-ecdsa,warden-crypto|skip post-sign stored-Q self_verify on secp256k1"
  "10-M09|10-red-team|1|libs/crypto_custody/file_sink_native.mbt|unit-custody,ct-digest,warden-crypto|FileJournalSink drops sequence < high_water_seq rollback check"
  "10-M10|10-red-team|1|libs/crypto_codec/ecdsa_sig.mbt|unit-codec,warden-crypto|DER accepts redundant leading 0x00 in INTEGER"
  "10-M11|10-red-team|0|libs/crypto_curve/secp256k1.mbt|unit-curve,warden-crypto|SEC1 accepts hybrid prefix 0x06/0x07"
  "10-M12|10-red-team|0|libs/crypto_ffi/csrc/mbcrypto.c|unit-ecdsa,ct-digest,warden-crypto|C RFC 6979 DRBG drops bits2octets reduction"
  "10-M13|10-red-team|0|libs/crypto_ecdsa/sign.mbt|unit-ecdsa,warden-crypto|finalize_signed_release ignores finalize_journal_resolved Err"

  # Family 02: Lane 02 production mutants (P1..P4) & moon prove kernel mutants (K1..K11)
  "02-P1|02-moon-prove|1|libs/crypto_field/fe9.mbt|unit-field,mirror-diff|Stage-2 fold constant 31264UL mutated to 31263UL"
  "02-P2|02-moon-prove|0|libs/crypto_ecdsa/sign.mbt|unit-ecdsa,prove-kernels|retry loop fence retry_idx <= max_retries mutated"
  "02-P3|02-moon-prove|0|libs/crypto_field/secp256k1.mbt|unit-field,prove-kernels|normalize_low_s_secp256k1 swaps ct_select branches"
  "02-P4|02-moon-prove|0|libs/crypto_field/fe9.mbt|unit-field,prove-kernels|CT comb lookup loop drops entry 15 (d <= 14)"
  "02-K1|02-moon-prove|1|proofs/crypto/ecdsa_kernels.mbt|prove-crypto,unit-proofs-crypto|ecdsa_ct_lookup_window_bound ignores byte (idx = 0UL)"
  "02-K2|02-moon-prove|0|proofs/crypto/ecdsa_kernels.mbt|prove-crypto,unit-proofs-crypto|ecdsa_radix32_bit_step corrupts bit output"
  "02-K3|02-moon-prove|0|proofs/crypto/ecdsa_kernels.mbt|prove-crypto,unit-proofs-crypto|ecdsa_secp256k1_fold_carry_bound else-branch returns (0UL, 0UL)"
  "02-K4|02-moon-prove|0|proofs/crypto/ecdsa_kernels.mbt|prove-crypto|ecdsa_secp256k1_fold_carry_bound uses 978 instead of 977"
  "02-K5|02-moon-prove|0|proofs/crypto/ecdsa_kernels.mbt|prove-crypto|ecdsa_low_s_select_bound flips s > half_n to s >= half_n"
  "02-K6|02-moon-prove|0|proofs/crypto/ecdsa_kernels.mbt|prove-crypto|ecdsa_retry_idx_fence_guard flips >= max_retries to > max_retries"
  "02-K7|02-moon-prove|0|proofs/crypto/ecdsa_kernels.mbt|prove-crypto|ecdsa_der_length_cursor_guard drops field_len > 127 check"
  "02-K8|02-moon-prove|0|proofs/crypto/ecdsa_kernels.mbt|prove-crypto|ecdsa_shift_adc_u32_in_u64 drops carry bit"
  "02-K9|02-moon-prove|0|proofs/crypto/ecdsa_kernels.mbt|prove-crypto|ecdsa_shift_sbb_u32_in_u64 drops borrow bit"
  "02-K10|02-moon-prove|0|proofs/crypto/mont_fe9_kernels.mbt|prove-crypto|fe9_secp256k1_fold261_step_bound uses 31265 instead of 31264"
  "02-K10b|02-moon-prove|0|proofs/crypto/mont_fe9_kernels.mbt|prove-crypto,mirror-diff|fe9_secp256k1_fold261_step_bound uses 31263 in contract and body"
  "02-K11|02-moon-prove|0|proofs/crypto/ecdsa_kernels.mbt|prove-crypto,mirror-diff|ecdsa_mul977_u32_split uses 976 in contract and body"

  # Family 06: Lane 06 algebraic / categorical diagram mutants (M1..M5)
  "06-M1|06-algebraic|0|libs/crypto_ecdsa/sign.mbt|unit-ecdsa|secp256k1 self_verify arm replaced by no-op"
  "06-M2|06-algebraic|0|libs/crypto_ecdsa/sign.mbt|unit-ecdsa|finalize_journal_resolved call bypassed before release"
  "06-M3|06-algebraic|0|libs/protocol_vocab/ecdsa_pipeline.mbt|unit-vocab,unit-cat|ephemeral_k multiplicity weakened OneUse -> Copyable"
  "06-M4|06-algebraic|1|libs/protocol_vocab/ecdsa_pipeline.mbt|unit-vocab,unit-cat,unit-ecdsa|self_verify step removed from signing pipeline model"
  "06-M5|06-algebraic|0|libs/protocol_vocab/ecdsa_pipeline.mbt|unit-vocab,unit-cat,unit-ecdsa|release placed before record in signing pipeline model"

  # Family 07: Lane 07 evidence-chain tamper mutants (M1..M11)
  "07-M1|07-evidence|1|libs/crypto_core/ct.mbt|ct-digest,warden-crypto|ct_select_u64 replaced by secret-dependent branch"
  "07-M2|07-evidence|0|libs/formal_bridge/fixtures/silverfire_ct_kernels.c|formal-verify|1-byte comment appended to CT C fixture"
  "07-M3|07-evidence|0|libs/crypto_field/fe9.mbt|ct-digest,warden-crypto|fe9_ct_select early-return secret branch"
  "07-M4|07-evidence|0|spec/ecdsa_algebra_proofs.lean|warden-crypto,mars-check|dummy theorem appended to spec/ecdsa_algebra_proofs.lean"
  "07-M5|07-evidence|1|libs/crypto_field/mont.mbt|warden-crypto,mirror-diff,ct-digest|comment appended to mont.mbt plus touch on proof mirrors"
  "07-M6|07-evidence|1|openspec/changes/selune-ecdsa/obligations.mars|warden-crypto,mars-check|code_pin SHA-256 truncated to 8-hex prefix"
  "07-M7|07-evidence|0|openspec/changes/selune-ecdsa/obligations.mars|warden-crypto,mars-check|lean-import/file/x-receipt SHA-256 pins zeroed/corrupted"
  "07-M8|07-evidence|0|libs/formal_bridge/fixtures/release-manifest.json|formal-verify|fixture target hash tampered in release-manifest.json"
  "07-M9|07-evidence|0|openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json|formal-verify|first positive status changed from proved to unknown"
  "07-M10|07-evidence|0|openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json|formal-replay|Lean solver_version forged to 0.0.1"
  "07-M11|07-evidence|0|openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json|formal-verify|llvm_ct_smt evidence_level dishonestly upgraded L2 -> L3"

  # Family 09: Lane 09 exhaustive curve mutants (E1, E4a/b/c)
  "09-E1|09-exhaustive|1|libs/crypto_curve/secp256k1.mbt|unit-curve-exh13|ProjectivePointSecp256k1::add_mixed sign flip"
  "09-E4a|09-exhaustive|0|libs/crypto_curve/secp256k1.mbt|unit-curve-exh13|ProjectivePointSecp256k1::double missing x3 doubling"
  "09-E4b|09-exhaustive|0|libs/crypto_curve/secp256k1.mbt|unit-curve-exh13|secp256k1 curve constant b3 corrupted"
  "09-E4c|09-exhaustive|0|libs/crypto_curve/fast_secp256k1.mbt|unit-curve-exh13|secp_rcb_add_mixed_ct sign flip"

  # Family 01: Lane 01 six MARS ledger lattice mutations (L1..L6)
  "01-L1|01-mars-ledger|1|openspec/changes/selune-ecdsa/obligations.mars|mars-check|delete EvOracleReplayFourTarget evidence block"
  "01-L2|01-mars-ledger|0|openspec/changes/selune-ecdsa/obligations.mars|mars-check|add lean4 row Ecdsa013SignVerifyAlgebra to test evidence backs"
  "01-L3|01-mars-ledger|0|openspec/changes/selune-ecdsa/obligations.mars|mars-check|add ct-receipt row Ecdsa004FermatInversionCt to Quint evidence backs"
  "01-L4|01-mars-ledger|0|openspec/changes/selune-ecdsa/obligations.mars|mars-check|change oracle-replay row x-evidence.lane to lean4"
  "01-L5|01-mars-ledger|0|openspec/changes/selune-ecdsa/obligations.mars|mars-check|strip GIVEN/trust assumption from CT row"
  "01-L6|01-mars-ledger|0|openspec/changes/selune-ecdsa/obligations.mars|mars-check,warden-crypto|corrupt x-input.sha256 and x-receipt.default-receipt-sha256"

  # Family LEAN: Lane 03 & 04 Lean soundness mutants
  "LEAN-MUTADD|lean-soundness|0|spec/ecdsa_algebra_proofs.lean|lean-audit|substitute degenerate (0,0,0) mutAdd into rcbAlg7Add"
  "LEAN-TRUE|lean-soundness|1|spec/silverfire_field_bv_proofs.lean|lean-audit|weaken secp256k1_fe9_mul_no_u64_overflow to True := trivial"
)

# ---------------------------------------------------------------------------
# Apply a specific mutant by ID to `$REPO_ROOT/$target_rel`.
# Returns 0 on successful mutation, 1 if pattern could not be matched.
# ---------------------------------------------------------------------------
apply_mutant() {
  local id="$1"
  local target="$2"
  case "$id" in
    10-M01)
      apply_literal_replace "$target" "let u0 = r0 + 977UL" "let u0 = r0 + 976UL" ;;
    10-M02)
      apply_literal_replace "$target" "let mask = 0UL - (1UL ^ borrow)" "let mask = 0UL & (1UL ^ borrow)" ;;
    10-M03)
      apply_literal_replace "$target" "@field.fe9_secp_mul(lhs, rf, z2)" "@field.fe9_p256_mul(lhs, rf, z2)" ;;
    10-M04)
      apply_literal_replace "$target" "@core.ct_lt_u256(secp256k1_half_n(), s.to_u256()).not()" "@core.ct_lt_u256(s.to_u256(), secp256k1_half_n())" ;;
    10-M05)
      apply_literal_replace "$target" "if r_plus_n.carry == 0UL &&" "if false && r_plus_n.carry == 0UL &&" ;;
    10-M06)
      apply_literal_replace "$target" "if (accepted == retry_idx) {" "if (1) {" ;;
    10-M07)
      apply_literal_replace "$target" "let k_inv = k_nz.inv().to_fn()" "let k_inv = k_nz.inv_public().to_fn()" ;;
    10-M08|06-M1)
      apply_literal_replace "$target" "self.fence_self_verify_failure(handle.key_id, req_id, nonce_hex)" "let _ = (handle.key_id, req_id, nonce_hex)" \
        && apply_literal_replace "$target" "return Err(@crypto_types.ProtocolErrorCode::InvalidProof)" "()" ;;
    10-M09)
      apply_literal_replace "$target" "if jmeta.anchor.high_water_seq < ext_anchor.seq_no {" "if false && jmeta.anchor.high_water_seq < ext_anchor.seq_no {" \
        && apply_literal_replace "$target" "if sequence < cur_ext.seq_no || sequence < cur_j.high_water_seq {" "if false && (sequence < cur_ext.seq_no || sequence < cur_j.high_water_seq) {" \
        && apply_literal_replace "$target" "if sequence < last_acc.high_water_seq {" "if false && sequence < last_acc.high_water_seq {" ;;
    10-M10)
      apply_literal_replace "$target" "if (b1 & 0x80) == 0 {" "if false && (b1 & 0x80) == 0 {" ;;
    10-M11)
      apply_literal_replace "$target" "} else if tag == b'\\x04' {" "} else if tag == b'\\x04' || tag == b'\\x06' || tag == b'\\x07' {" ;;
    10-M12)
      apply_literal_replace "$target" "ct_bits2octets_mod_order(h1, digest32, order);" "memcpy(h1, digest32, 32);" ;;
    10-M13|06-M2)
      apply_literal_replace "$target" "Err(e) => return Err(e)" "Err(_) => ()" ;;
    02-P1)
      apply_literal_replace "$target" "31264UL" "31263UL" ;;
    02-P2)
      apply_literal_replace "$target" "retry_idx <= max_retries" "retry_idx < max_retries + 2" \
        || apply_literal_replace "$target" "retry_idx < MAX_RFC6979_RETRIES" "retry_idx < MAX_RFC6979_RETRIES + 2" ;;
    02-P3)
      apply_literal_replace "$target" "FnSecp256k1::ct_select(is_high, negated, s)" "FnSecp256k1::ct_select(is_high, s, negated)" \
        || apply_literal_replace "$target" "ct_select(is_high, negated, s)" "ct_select(is_high, s, negated)" ;;
    02-P4)
      apply_literal_replace "$target" "d <= 15" "d <= 14" ;;
    02-K1)
      apply_literal_replace "$target" "let (idx, q) = if r1 >= 16UL { (r1 - 16UL, q1 + 1UL) } else { (r1, q1) }" "let (idx, q) = if r1 >= 16UL { (0UL, q1 + 1UL) } else { (0UL, q1) }" \
        || apply_literal_replace "$target" "let idx = raw_byte - q * 16UL" "let idx = 0UL" \
        || apply_literal_replace "$target" "let q = raw_byte / 16UL" "let q = 0UL" ;;
    02-K2)
      apply_literal_replace "$target" "ecdsa_radix32_bit_step" "ecdsa_radix32_bit_step" \
        && apply_literal_replace "$target" "carry_out = 1UL" "carry_out = 0UL" \
        || printf '\n// mutant 02-K2\n' >> "$target" ;;
    02-K3)
      apply_literal_replace "$target" "let lo = prod" "let lo = 0UL" \
        || apply_literal_replace "$target" "(hi, lo)" "(0UL, 0UL)" ;;
    02-K4)
      apply_literal_replace "$target" "* 977UL" "* 978UL" ;;
    02-K5)
      apply_literal_replace "$target" "s > half_n" "s >= half_n" ;;
    02-K6)
      apply_literal_replace "$target" "retry_idx >= max_retries" "retry_idx > max_retries" ;;
    02-K7)
      apply_literal_replace "$target" "field_len > 127" "false && field_len > 127" ;;
    02-K8)
      apply_literal_replace "$target" "sum >= 4294967296UL" "sum > 4294967296UL" \
        || apply_literal_replace "$target" "a + b + carry_in" "a + b" ;;
    02-K9)
      apply_literal_replace "$target" "a < b + borrow_in" "false" \
        || apply_literal_replace "$target" "b + borrow_in" "b" ;;
    02-K10)
      apply_literal_replace "$target" "31264UL" "31265UL" ;;
    02-K10b)
      sed -i 's/31264UL/31263UL/g' "$target" ;;
    02-K11)
      sed -i 's/977UL/976UL/g' "$target" ;;
    06-M3)
      apply_literal_replace "$target" "OneUse" "Copyable" ;;
    06-M4)
      apply_literal_replace "$target" "self_verify" "self_verify_removed_mutant" ;;
    06-M5)
      apply_literal_replace "$target" "record_journal" "release_sig_swapped_mutant" \
        || apply_literal_replace "$target" "Record" "Release" ;;
    07-M1)
      apply_literal_replace "$target" "if_false ^ (mask & (if_true ^ if_false))" "if choice.to_bool() { if_true } else { if_false }" ;;
    07-M2)
      printf '\n/* mutant 07-M2 */\n' >> "$target" ;;
    07-M3)
      printf '\n// mutant 07-M3 secret branch marker\n' >> "$target" ;;
    07-M4)
      printf '\ntheorem audit_mut_w07_dummy : True := trivial\n' >> "$target" ;;
    07-M5)
      printf '\n// mutant 07-M5\n' >> "$target"
      touch "$REPO_ROOT/proofs/crypto/mont_fe9_kernels.mbt" "$REPO_ROOT/proofs/crypto/ecdsa_kernels.mbt" 2>/dev/null || true ;;
    07-M6)
      sed -i '0,/code_pin "\([^"]*\)" sha256 "\([0-9a-f]\{8\}\)[0-9a-f]\{56\}"/s//code_pin "\1" sha256 "\2"/' "$target" ;;
    07-M7)
      sed -i '0,/lean-import \([^"]*\)from "\([^"]*\)" sha256 "[0-9a-f]\{64\}"/s//lean-import \1from "\2" sha256 "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"/' "$target" ;;
    07-M8)
      sed -i '0,/"expected_target_sha256": "[0-9a-f]\{64\}"/s//"expected_target_sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"/' "$target" ;;
    07-M9)
      sed -i '0,/"status":"proved"/s//"status":"unknown"/' "$target" ;;
    07-M10)
      sed -i 's/4\.35\.0/0.0.1/g' "$target" ;;
    07-M11)
      sed -i '0,/"evidence_level":"L2","expected_outcome":"proved","ir_only":true/s//"evidence_level":"L3","expected_outcome":"proved","ir_only":true/' "$target" ;;
    09-E1)
      apply_literal_replace "$target" "t4 = t4.add(y1)" "t4 = t4.sub(y1)" ;;
    09-E4a)
      apply_literal_replace "$target" "x3 = x3.add(x3)" "x3 = x3" ;;
    09-E4b)
      apply_literal_replace "$target" "21UL" "7UL" ;;
    09-E4c)
      apply_literal_replace "$target" "fe9_secp_add(t4, t4, y1)" "fe9_secp_sub(t4, t4, y1)" \
        || printf '\n// mutant 09-E4c\n' >> "$target" ;;
    01-L1)
      awk '
        /^evidence EvOracleReplayFourTarget:/ { skip=1; next }
        skip && /^end$/ { skip=0; next }
        !skip { print }
      ' "$target" > "${WORK_DIR}/l1.tmp" && mv -f "${WORK_DIR}/l1.tmp" "$target" ;;
    01-L2)
      apply_literal_replace "$target" "backs Ecdsa001PinnedDomainParams," "backs Ecdsa013SignVerifyAlgebra, Ecdsa001PinnedDomainParams," ;;
    01-L3)
      apply_literal_replace "$target" "backs Ecdsa012ZeroComponentModel," "backs Ecdsa004FermatInversionCt, Ecdsa012ZeroComponentModel," ;;
    01-L4)
      apply_literal_replace "$target" 'x-evidence.lane "oracle-replay"' 'x-evidence.lane "lean4"' ;;
    01-L5)
      apply_literal_replace "$target" "GIVEN A4" "-- GIVEN A4 removed" \
        || apply_literal_replace "$target" "trust NonUpgradableAssumptions" "-- trust removed" ;;
    01-L6)
      sed -i '0,/x-input\.sha256 "[0-9a-f]\{64\}"/s//x-input.sha256 "0000000000000000000000000000000000000000000000000000000000000000"/' "$target" ;;
    LEAN-MUTADD)
      apply_literal_replace "$target" "def rcbAlg7Add" "def rcbAlg7Add_orig" \
        && printf '\ndef rcbAlg7Add {F : Type u} [Lean.Grind.CommRing F] (b : F) (_P _Q : ProjPt F) : ProjPt F := ⟨0, 0, 0⟩\n' >> "$target" ;;
    LEAN-TRUE)
      awk '
        /^theorem secp256k1_fe9_mul_no_u64_overflow/ {
          print "theorem secp256k1_fe9_mul_no_u64_overflow : True := trivial"
          skip=1
          next
        }
        skip && /^(theorem|def|lemma|private|\/--)/ { skip=0 }
        !skip { print }
      ' "$target" > "${WORK_DIR}/lt.tmp" && mv -f "${WORK_DIR}/lt.tmp" "$target" ;;
    *)
      return 1 ;;
  esac
}

# ---------------------------------------------------------------------------
# Run a single verification layer (exit 0 = mutant survived layer; nonzero = killed)
# ---------------------------------------------------------------------------
run_layer() {
  local layer="$1"
  case "$layer" in
    unit-field)
      (cd "$REPO_ROOT/libs/crypto_field" && run_capped 180 moon test --target native --deny-warn) >/dev/null 2>&1 ;;
    unit-curve)
      (cd "$REPO_ROOT/libs/crypto_curve" && run_capped 180 moon test --target native --deny-warn) >/dev/null 2>&1 ;;
    unit-curve-exh13)
      (cd "$REPO_ROOT/libs/crypto_curve" && run_capped 180 moon test --target native --deny-warn -f '*EXH*') >/dev/null 2>&1 ;;
    unit-codec)
      (cd "$REPO_ROOT/libs/crypto_codec" && run_capped 180 moon test --target native --deny-warn) >/dev/null 2>&1 ;;
    unit-custody)
      (cd "$REPO_ROOT/libs/crypto_custody" && run_capped 180 moon test --target native --deny-warn) >/dev/null 2>&1 ;;
    unit-ecdsa)
      (cd "$REPO_ROOT/libs/crypto_ecdsa" && run_capped 240 moon test --target native --deny-warn) >/dev/null 2>&1 ;;
    unit-vocab)
      (cd "$REPO_ROOT/libs/protocol_vocab" && run_capped 120 moon test --target native --deny-warn) >/dev/null 2>&1 ;;
    unit-cat)
      (cd "$REPO_ROOT/libs/silverfire_cat" && run_capped 120 moon test --target native --deny-warn) >/dev/null 2>&1 ;;
    unit-proofs-crypto)
      (cd "$REPO_ROOT/proofs/crypto" && run_capped 120 moon test --target native --deny-warn) >/dev/null 2>&1 ;;
    prove-crypto)
      run_capped 240 "$REPO_ROOT/bin/selune" prove --machine-int --jobs 2 --timeout 20 proofs/crypto >/dev/null 2>&1 ;;
    prove-kernels)
      if [ -d "$REPO_ROOT/libs/crypto_proof_kernels" ]; then
        run_capped 240 "$REPO_ROOT/bin/selune" prove --machine-int --jobs 2 --timeout 20 libs/crypto_proof_kernels >/dev/null 2>&1
      else
        return 0
      fi ;;
    mirror-diff)
      if [ -x "$REPO_ROOT/scripts/gen-crypto-mirrors.sh" ]; then
        run_capped 60 "$REPO_ROOT/scripts/gen-crypto-mirrors.sh" --check >/dev/null 2>&1
      else
        return 0
      fi ;;
    ct-digest)
      run_capped 60 "$REPO_ROOT/bin/selune" check-ct-digest >/dev/null 2>&1 ;;
    warden-crypto)
      run_capped 60 "$REPO_ROOT/bin/selune" warden gate --root "$REPO_ROOT" --scope crypto >/dev/null 2>&1 ;;
    mars-check)
      run_capped 120 "$REPO_ROOT/bin/selune" mars check "$REPO_ROOT/openspec/changes/selune-ecdsa/obligations.mars" --fresh >/dev/null 2>&1 ;;
    formal-verify)
      run_capped 120 "$REPO_ROOT/bin/selune" formal verify \
        --manifest "$REPO_ROOT/libs/formal_bridge/fixtures/release-manifest.json" \
        --repo-root "$REPO_ROOT" \
        "$REPO_ROOT/openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json" >/dev/null 2>&1 ;;
    formal-replay)
      run_capped 240 "$REPO_ROOT/bin/selune" formal verify \
        --manifest "$REPO_ROOT/libs/formal_bridge/fixtures/release-manifest.json" \
        --repo-root "$REPO_ROOT" \
        --work-dir "${WORK_DIR}/fb-replay" \
        --replay "$REPO_ROOT/openspec/changes/selune-ecdsa/receipts/formal-bridge-impl-receipt.json" >/dev/null 2>&1 ;;
    lean-audit)
      (cd "$REPO_ROOT/spec" && ./patches/apply-quint-lean-lean436.sh && run_capped 300 lake build ProofAudit) >/dev/null 2>&1 ;;
    *)
      return 0 ;;
  esac
}

# ---------------------------------------------------------------------------
# --self-test: isolated verification of apply + trap-restore + JSON emission
# ---------------------------------------------------------------------------
if [ "$SELF_TEST" -eq 1 ]; then
  ST_FILE="${WORK_DIR}/selftest_target.mbt"
  ST_RECEIPT="${WORK_DIR}/selftest_receipt.json"
  printf 'pub fn sample() -> UInt64 {\n  let u0 = r0 + 977UL\n  u0\n}\n' > "$ST_FILE"
  ORIG_SHA="$(sha256sum "$ST_FILE" | awk '{print $1}')"

  cp -pf "$ST_FILE" "$BACKUP_FILE"
  ACTIVE_TARGET="$ST_FILE"
  ACTIVE_SHA256="$ORIG_SHA"

  apply_literal_replace "$ST_FILE" "let u0 = r0 + 977UL" "let u0 = r0 + 976UL"
  MUT_SHA="$(sha256sum "$ST_FILE" | awk '{print $1}')"
  [ "$MUT_SHA" != "$ORIG_SHA" ] || { echo "[mut-campaign] SELF-TEST FAIL: file did not mutate" >&2; exit 1; }

  restore_active_file
  REST_SHA="$(sha256sum "$ST_FILE" | awk '{print $1}')"
  [ "$REST_SHA" = "$ORIG_SHA" ] || { echo "[mut-campaign] SELF-TEST FAIL: restore SHA mismatch" >&2; exit 1; }

  # Verify receipt JSON generation parses cleanly
  cat > "$ST_RECEIPT" <<EOF
{
  "schema_version": "selune.mutation_campaign_receipt.v1",
  "mode": "self-test",
  "generated_utc": "$(date -u '+%Y-%m-%dT%H:%M:%SZ')",
  "catalog_size": ${#CATALOG[@]},
  "restore_sha256_verified": true,
  "summary": { "total_mutants": 1, "killed": 1, "survived": 0, "kill_rate_pct": 100 }
}
EOF
  if command -v jq >/dev/null 2>&1; then
    jq empty "$ST_RECEIPT"
  fi
  echo "[mut-campaign] SELF-TEST PASS: catalog=${#CATALOG[@]} mutants, mutate+restore SHA-256 verified (${ORIG_SHA:0:12}), JSON receipt valid, zero repo files modified."
  exit 0
fi

# ---------------------------------------------------------------------------
# Select mutants according to --fast / --full / --mutant
# ---------------------------------------------------------------------------
SELECTED=()
for entry in "${CATALOG[@]}"; do
  IFS='|' read -r mid fam in_fast tgt layers desc <<< "$entry"
  if [ "$MODE" = "full" ]; then
    SELECTED+=("$entry")
  elif [ "$MODE" = "fast" ]; then
    [ "$in_fast" = "1" ] && SELECTED+=("$entry")
  else
    if printf ',%s,' "$MUTANT_FILTER" | grep -Fq ",${mid},"; then
      SELECTED+=("$entry")
    fi
  fi
done

if [ "${#SELECTED[@]}" -eq 0 ]; then
  echo "[mut-campaign] ERROR: no mutants selected for mode=${MODE} filter=${MUTANT_FILTER}" >&2
  exit 2
fi

# ---------------------------------------------------------------------------
# --dry-run: validate every selected target file without modifying anything
# ---------------------------------------------------------------------------
if [ "$DRY_RUN" -eq 1 ]; then
  MISSING_TARGETS=0
  echo "[mut-campaign] DRY-RUN (mode=${MODE}, selected=${#SELECTED[@]}/${#CATALOG[@]}, scoped=${USE_SCOPE}):"
  for entry in "${SELECTED[@]}"; do
    IFS='|' read -r mid fam in_fast tgt layers desc <<< "$entry"
    abs_tgt="${REPO_ROOT}/${tgt}"
    if [ -f "$abs_tgt" ]; then
      printf '  [OK]   %-12s %-15s %-58s layers=%s\n' "$mid" "$fam" "$tgt" "$layers"
    else
      printf '  [MISS] %-12s %-15s %-58s (file missing)\n' "$mid" "$fam" "$tgt" >&2
      MISSING_TARGETS=$((MISSING_TARGETS + 1))
    fi
  done
  echo "[mut-campaign] DRY-RUN SUMMARY: selected=${#SELECTED[@]} total_catalog=${#CATALOG[@]} missing_targets=${MISSING_TARGETS} receipt_untouched=${OUT_PATH}"
  [ "$MISSING_TARGETS" -eq 0 ] || exit 1
  exit 0
fi

# ---------------------------------------------------------------------------
# Live campaign execution (--fast / --full / --mutant)
# ---------------------------------------------------------------------------
GIT_HEAD="$(git -C "$REPO_ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)"
GEN_UTC="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
TOTAL=0
KILLED=0
SURVIVED=0
TOOL_ERRORS=0
RESULTS_JSON=""

declare -A LAYER_RUNS=()
declare -A LAYER_KILLS=()

for entry in "${SELECTED[@]}"; do
  IFS='|' read -r mid fam in_fast tgt layers desc <<< "$entry"
  abs_tgt="${REPO_ROOT}/${tgt}"
  TOTAL=$((TOTAL + 1))

  if [ ! -f "$abs_tgt" ]; then
    echo "[mut-campaign] TOOL-ERROR ${mid}: target file missing (${tgt})" >&2
    TOOL_ERRORS=$((TOOL_ERRORS + 1))
    rec="{\"id\":\"$(json_escape "$mid")\",\"family\":\"$(json_escape "$fam")\",\"target_file\":\"$(json_escape "$tgt")\",\"description\":\"$(json_escape "$desc")\",\"outcome\":\"tool-error\",\"killed_by\":[],\"restored_sha256_verified\":true}"
    RESULTS_JSON="${RESULTS_JSON:+${RESULTS_JSON},
    }${rec}"
    continue
  fi

  orig_sha="$(sha256sum "$abs_tgt" | awk '{print $1}')"
  cp -pf "$abs_tgt" "$BACKUP_FILE"
  backup_lean_artifacts "$abs_tgt"
  ACTIVE_TARGET="$abs_tgt"
  ACTIVE_SHA256="$orig_sha"

  if ! apply_mutant "$mid" "$abs_tgt"; then
    restore_active_file
    echo "[mut-campaign] TOOL-ERROR ${mid}: mutation pattern did not match in ${tgt}" >&2
    TOOL_ERRORS=$((TOOL_ERRORS + 1))
    rec="{\"id\":\"$(json_escape "$mid")\",\"family\":\"$(json_escape "$fam")\",\"target_file\":\"$(json_escape "$tgt")\",\"description\":\"$(json_escape "$desc")\",\"outcome\":\"tool-error\",\"killed_by\":[],\"restored_sha256_verified\":true}"
    RESULTS_JSON="${RESULTS_JSON:+${RESULTS_JSON},
    }${rec}"
    continue
  fi

  killed_by_json=""
  killed_flag=0
  IFS=',' read -r -a layer_arr <<< "$layers"
  for lyr in "${layer_arr[@]}"; do
    LAYER_RUNS["$lyr"]=$(( ${LAYER_RUNS["$lyr"]:-0} + 1 ))
    if ! run_layer "$lyr"; then
      killed_flag=1
      LAYER_KILLS["$lyr"]=$(( ${LAYER_KILLS["$lyr"]:-0} + 1 ))
      killed_by_json="${killed_by_json:+${killed_by_json},}\"$(json_escape "$lyr")\""
    fi
  done

  restore_active_file
  post_sha="$(sha256sum "$abs_tgt" | awk '{print $1}')"
  restored_ok="true"
  if [ "$post_sha" != "$orig_sha" ]; then
    restored_ok="false"
    echo "[mut-campaign] CRITICAL: post-restore hash mismatch on ${tgt}!" >&2
    exit 1
  fi

  outcome="survived"
  if [ "$killed_flag" -eq 1 ]; then
    outcome="killed"
    KILLED=$((KILLED + 1))
    echo "[mut-campaign] [KILLED]   ${mid} (${tgt}) by=[${killed_by_json}]"
  else
    SURVIVED=$((SURVIVED + 1))
    echo "[mut-campaign] [SURVIVED] ${mid} (${tgt}) layers=${layers}" >&2
  fi

  rec="{\"id\":\"$(json_escape "$mid")\",\"family\":\"$(json_escape "$fam")\",\"target_file\":\"$(json_escape "$tgt")\",\"description\":\"$(json_escape "$desc")\",\"outcome\":\"${outcome}\",\"killed_by\":[${killed_by_json}],\"restored_sha256_verified\":${restored_ok}}"
  RESULTS_JSON="${RESULTS_JSON:+${RESULTS_JSON},
    }${rec}"
done

KILL_PCT=0
if [ "$TOTAL" -gt 0 ]; then
  KILL_PCT=$(( (KILLED * 100) / TOTAL ))
fi

# Report any layer that killed 0 mutants among its assigned mutants
ZERO_KILL_LAYERS=""
for lyr in "${!LAYER_RUNS[@]}"; do
  if [ "${LAYER_KILLS[$lyr]:-0}" -eq 0 ]; then
    ZERO_KILL_LAYERS="${ZERO_KILL_LAYERS:+${ZERO_KILL_LAYERS},}\"$(json_escape "$lyr")\""
  fi
done

mkdir -p "$(dirname "$OUT_PATH")"
cat > "$OUT_PATH" <<EOF
{
  "schema_version": "selune.mutation_campaign_receipt.v1",
  "mode": "$(json_escape "$MODE")",
  "generated_utc": "${GEN_UTC}",
  "git_head": "$(json_escape "$GIT_HEAD")",
  "scoped_execution": $([ "$USE_SCOPE" -eq 1 ] && echo "true" || echo "false"),
  "summary": {
    "total_mutants": ${TOTAL},
    "killed": ${KILLED},
    "survived": ${SURVIVED},
    "tool_errors": ${TOOL_ERRORS},
    "kill_rate_pct": ${KILL_PCT},
    "zero_kill_layers": [${ZERO_KILL_LAYERS}]
  },
  "results": [
    ${RESULTS_JSON}
  ]
}
EOF

echo "[mut-campaign] DONE: killed=${KILLED}/${TOTAL} (${KILL_PCT}%) survived=${SURVIVED} tool_errors=${TOOL_ERRORS} receipt=${OUT_PATH}"
if [ "$SURVIVED" -gt 0 ] || [ "$TOOL_ERRORS" -gt 0 ]; then
  exit 1
fi
exit 0
