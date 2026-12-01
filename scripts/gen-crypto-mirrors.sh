#!/usr/bin/env bash
# Deterministic cryptographic mirror verifier and canonical digest generator (B2).
# Pure bash + POSIX coreutils (awk, sed, sha256sum, diff) — ZERO Python.
#
# Usage:
#   scripts/gen-crypto-mirrors.sh [--check] [--print-digests] [--root <REPO_ROOT>]
#
# Verifies:
#   1. Canonical SHA-256 content digests of mirrored production function blocks in:
#        - libs/crypto_field/fe9.mbt
#        - libs/crypto_field/mont.mbt
#        - libs/crypto_core/limbs.mbt
#   2. Normalized structural mirror diff (fixed rewrite rules, zero textual diff) between:
#        - libs/crypto_field/fe9.mbt::fe9_secp_store_canon  <-> proofs/crypto/mont_fe9_kernels.mbt::spec_fe9_secp_canon
#        - libs/crypto_field/fe9.mbt::fe9_secp_reduce_d17   <-> proofs/crypto/mont_fe9_kernels.mbt::fe9_secp256k1_fold_limbs
#        - libs/crypto_field/mont.mbt::sbb_borrow_bit       <-> proofs/crypto/mont_fe9_kernels.mbt::spec_sbb_borrow_bit
#        - libs/crypto_field/mont.mbt::ct_sub_if_ge_pure    <-> proofs/crypto/mont_fe9_kernels.mbt::spec_ct_sub_if_ge
#        - libs/crypto_field/mont.mbt::mont_mul_u256        <-> proofs/crypto/mont_fe9_kernels.mbt::mont_mul_u256_spec
#   3. Exact structural & constant parity across production and proof mirrors:
#        - Reduction constants: 977, 31264, 4294968273 (0x1_0000_03D1), 256, 8
#        - Prime limb constants: SECP_P0..SECP_P8 (536869935..16777215)
#        - Carry masks: 0x1fffffff (29-bit), 0x00ffffff (24-bit), 0xffffffff (32-bit),
#          plus rejection of truncated 28-bit mask drift (0x0fffffff)
#        - Limb counts (9 Fe9 limbs, 17 d0..d16 sums, 8 CIOS 32-bit passes)
#        - Shift counts (>> 29, << 8, >> 24, << 3, >> 32, << 32)
#        - Radix-2^32 widening limb mirrors in libs/crypto_core/limbs.mbt vs
#          proofs/crypto/{ecdsa_kernels,crypto_kernels}.mbt

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
DO_CHECK=0
DO_PRINT_DIGESTS=0

usage() {
  cat <<'EOF'
Usage: scripts/gen-crypto-mirrors.sh [OPTIONS]

Options:
  --check           Run deterministic mirror structural diffs & constant parity checks (default)
  --print-digests   Print canonical SHA-256 digests of mirrored production & proof blocks
  --root <DIR>      Repository root to inspect (default: script parent repo root)
  -h, --help        Show this help text
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --check)
      DO_CHECK=1
      shift
      ;;
    --print-digests)
      DO_PRINT_DIGESTS=1
      shift
      ;;
    --root)
      [ $# -ge 2 ] || { echo "error: --root requires a directory path" >&2; exit 2; }
      ROOT="$2"
      shift 2
      ;;
    --root=*)
      ROOT="${1#--root=}"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "error: unknown option '$1'" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [ "$DO_CHECK" -eq 0 ] && [ "$DO_PRINT_DIGESTS" -eq 0 ]; then
  DO_CHECK=1
fi

FE9_PROD="$ROOT/libs/crypto_field/fe9.mbt"
MONT_PROD="$ROOT/libs/crypto_field/mont.mbt"
PARAMS_PROD="$ROOT/libs/crypto_field/params.mbt"
LIMBS_PROD="$ROOT/libs/crypto_core/limbs.mbt"

MONT_FE9_PROOF="$ROOT/proofs/crypto/mont_fe9_kernels.mbt"
ECDSA_PROOF="$ROOT/proofs/crypto/ecdsa_kernels.mbt"
CRYPTO_PROOF="$ROOT/proofs/crypto/crypto_kernels.mbt"

for f in "$FE9_PROD" "$MONT_PROD" "$PARAMS_PROD" "$LIMBS_PROD" \
         "$MONT_FE9_PROOF" "$ECDSA_PROOF" "$CRYPTO_PROOF"; do
  if [ ! -f "$f" ]; then
    echo "FAIL: missing required source file: $f" >&2
    exit 1
  fi
done

TMPDIR_WORK="$(mktemp -d "${TMPDIR:-/tmp}/gen-crypto-mirrors.XXXXXX")"
cleanup() {
  rm -rf "${TMPDIR_WORK:?}"
}
trap cleanup EXIT

# Extract a top-level MoonBit function block (from `fn <name>(` or `pub fn <name>(` to its closing `}`).
extract_fn_block() {
  local file="$1"
  local fn_name="$2"
  awk -v target="$fn_name" '
    BEGIN { found = 0; in_fn = 0; depth = 0 }
    !in_fn && $0 ~ "^(pub )?fn " target "\\(" {
      in_fn = 1
      found = 1
    }
    in_fn {
      print
      line = $0
      sub(/\/\/.*/, "", line)
      n1 = gsub(/\{/, "{", line)
      n2 = gsub(/\}/, "}", line)
      depth += n1 - n2
      if (depth == 0 && $0 ~ /\}/) {
        in_fn = 0
      }
    }
    END {
      if (!found) {
        exit 3
      }
    }
  ' "$file"
}

# Extract only the executable body statements of a function block (strip signature, comments, blanks).
extract_fn_body_canonical() {
  local file="$1"
  local fn_name="$2"
  extract_fn_block "$file" "$fn_name" | awk '
    BEGIN { body = 0 }
    {
      line = $0
      sub(/\/\/.*/, "", line)
      if (!body) {
        if (line ~ /\{[[:space:]]*$/) {
          body = 1
        }
        next
      }
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
      if (line == "") next
      gsub(/[[:space:]]+/, " ", line)
      print line
    }
  ' | sed '$ { /^}$/d; }'
}

# Canonicalize a single MoonBit function block for stable content digesting.
canonical_block_sha256() {
  local file="$1"
  local fn_name="$2"
  extract_fn_block "$file" "$fn_name" \
    | sed 's|//.*$||' \
    | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' \
    | sed '/^$/d' \
    | tr -s ' ' \
    | sha256sum | awk '{print $1}'
}

# Normalize hex masks (lowercase, strip underscores) inside a file or stream.
normalize_hex_tokens() {
  tr 'A-F' 'a-f' | sed 's/_//g'
}

count_regex_in_stream() {
  local pat="$1"
  awk -v p="$pat" '
    {
      s = $0
      while (match(s, p)) {
        c++
        s = substr(s, RSTART + RLENGTH)
      }
    }
    END { print c + 0 }
  '
}

# Fixed rewrite rule normalizers for production <-> proof mirror diffing
norm_fe9_secp_canon() {
  sed -E \
    -e 's/\bSPEC_FE9_M29\b/M29/g' \
    -e 's/\bFE9_M29\b/M29/g' \
    -e 's/\bSPEC_FE9_M24\b/M24/g' \
    -e 's/\bFE9_M24\b/M24/g' \
    -e 's/^out\.unsafe_set\(([0-8]), (.*)\)$/OUT[\1]=\2/' \
    -e 's/^l([0-8]): (.*),$/OUT[\1]=\2/' \
    -e '/^\{$/d' \
    -e '/^\}$/d'
}

norm_fe9_secp_reduce_d17() {
  sed -E \
    -e 's/\bSPEC_FE9_M29\b/M29/g' \
    -e 's/\bFE9_M29\b/M29/g' \
    -e 's/\bSPEC_FE9_M24\b/M24/g' \
    -e 's/\bFE9_M24\b/M24/g' \
    -e 's/\bd\[([0-9]+)\]/d\1/g' \
    -e 's/^fe9_secp_store_canon\($/CANON_CALL(/' \
    -e 's/^spec_fe9_secp_canon\($/CANON_CALL(/' \
    -e '/^out,$/d'
}

norm_sbb_borrow_bit() {
  cat
}

norm_ct_sub_if_ge() {
  sed -E \
    -e 's/\bspec_sbb_borrow_bit\b/SBB_BORROW_BIT/g' \
    -e 's/\bsbb_borrow_bit\b/SBB_BORROW_BIT/g' \
    -e 's/^@core\.U256::from_limbs\($/U256_RET(/' \
    -e 's/^\{$/U256_RET(/' \
    -e 's/^\}$/)/' \
    -e 's/^l[0-3]: (.*)$/\1/'
}

norm_mont_mul_u256() {
  sed -E \
    -e 's/^let mask32 = (0xFFFF_FFFFUL|SPEC_FE9_M32)$/let mask32 = M32/' \
    -e 's/\bspec_sbb_borrow_bit\b/SBB_BORROW_BIT/g' \
    -e 's/\bsbb_borrow_bit\b/SBB_BORROW_BIT/g' \
    -e 's/^@core\.U256::from_limbs\($/U256_RET(/' \
    -e 's/^\{$/U256_RET(/' \
    -e 's/^\}$/)/' \
    -e 's/^l[0-3]: (.*)$/\1/'
}

# Print canonical SHA-256 digests of all mirrored production and proof function blocks
print_digests() {
  local manifest="$TMPDIR_WORK/digests.txt"
  : > "$manifest"

  local pairs=(
    "prod|libs/crypto_field/fe9.mbt|fe9_secp_store_canon"
    "prod|libs/crypto_field/fe9.mbt|fe9_secp_reduce_d17"
    "prod|libs/crypto_field/fe9.mbt|fe9_p256_store_canon"
    "prod|libs/crypto_field/fe9.mbt|fe9_p256_reduce_d17"
    "prod|libs/crypto_field/mont.mbt|sbb_borrow_bit"
    "prod|libs/crypto_field/mont.mbt|ct_sub_if_ge_pure"
    "prod|libs/crypto_field/mont.mbt|mont_mul_u256"
    "prod|libs/crypto_field/mont.mbt|mont_from_normal"
    "prod|libs/crypto_field/mont.mbt|mont_to_normal"
    "prod|libs/crypto_field/mont.mbt|mont_reduce_u512_total"
    "prod|libs/crypto_core/limbs.mbt|adc_u64"
    "prod|libs/crypto_core/limbs.mbt|sbb_u64"
    "prod|libs/crypto_core/limbs.mbt|mac_u64"
    "mirror|proofs/crypto/mont_fe9_kernels.mbt|spec_fe9_secp_canon"
    "mirror|proofs/crypto/mont_fe9_kernels.mbt|fe9_secp256k1_fold_limbs"
    "mirror|proofs/crypto/mont_fe9_kernels.mbt|fe9_secp256k1_d17_reduce_lt_2p"
    "mirror|proofs/crypto/mont_fe9_kernels.mbt|fe9_p256_solinas_reduce"
    "mirror|proofs/crypto/mont_fe9_kernels.mbt|spec_sbb_borrow_bit"
    "mirror|proofs/crypto/mont_fe9_kernels.mbt|spec_ct_sub_if_ge"
    "mirror|proofs/crypto/mont_fe9_kernels.mbt|mont_mul_u256_spec"
    "mirror|proofs/crypto/mont_fe9_kernels.mbt|mont_from_normal_spec"
    "mirror|proofs/crypto/mont_fe9_kernels.mbt|mont_to_normal_spec"
    "mirror|proofs/crypto/mont_fe9_kernels.mbt|mont_reduce_u512_spec"
    "mirror|proofs/crypto/ecdsa_kernels.mbt|ecdsa_shift_adc_u32_in_u64"
    "mirror|proofs/crypto/ecdsa_kernels.mbt|ecdsa_shift_sbb_u32_in_u64"
    "mirror|proofs/crypto/ecdsa_kernels.mbt|ecdsa_shift_mac_u32_in_u64"
    "mirror|proofs/crypto/ecdsa_kernels.mbt|ecdsa_mul977_u32_split"
    "mirror|proofs/crypto/ecdsa_kernels.mbt|ecdsa_secp256k1_fold_carry_bound"
    "mirror|proofs/crypto/crypto_kernels.mbt|widening_adc_u32_in_u64"
  )

  local entry role rel fn sha
  for entry in "${pairs[@]}"; do
    IFS='|' read -r role rel fn <<< "$entry"
    sha="$(canonical_block_sha256 "$ROOT/$rel" "$fn")"
    printf "%s\t%s::%s\t%s\n" "$role" "$rel" "$fn" "$sha" >> "$manifest"
  done

  local bundle_sha
  bundle_sha="$(sha256sum "$manifest" | awk '{print $1}')"
  cat "$manifest"
  printf "bundle\tcanonical_mirror_manifest\t%s\n" "$bundle_sha"
}

FAILURES=0

fail_msg() {
  echo "FAIL: $*" >&2
  FAILURES=$((FAILURES + 1))
}

pass_msg() {
  echo "PASS: $*"
}

check_normalized_pair() {
  local label="$1"
  local prod_file="$2"
  local prod_fn="$3"
  local mirror_file="$4"
  local mirror_fn="$5"
  local norm_fn="$6"

  local p_out="$TMPDIR_WORK/${label}.prod"
  local m_out="$TMPDIR_WORK/${label}.mirror"

  if ! extract_fn_body_canonical "$prod_file" "$prod_fn" | "$norm_fn" > "$p_out"; then
    fail_msg "[$label] could not extract production function $prod_fn from $prod_file"
    return
  fi
  if ! extract_fn_body_canonical "$mirror_file" "$mirror_fn" | "$norm_fn" > "$m_out"; then
    fail_msg "[$label] could not extract mirror function $mirror_fn from $mirror_file"
    return
  fi

  if diff -u --label "prod:$prod_fn" --label "mirror:$mirror_fn" "$p_out" "$m_out" > "$TMPDIR_WORK/${label}.diff"; then
    local p_sha m_sha
    p_sha="$(sha256sum "$p_out" | awk '{print $1}')"
    m_sha="$(sha256sum "$m_out" | awk '{print $1}')"
    pass_msg "[$label] structural mirror diff clean (normalized sha256=$p_sha)"
  else
    fail_msg "[$label] structural mirror drift detected between $prod_fn and $mirror_fn:"
    cat "$TMPDIR_WORK/${label}.diff" >&2
  fi
}

check_equal_int() {
  local label="$1"
  local got="$2"
  local expected="$3"
  if [ "$got" -eq "$expected" ]; then
    pass_msg "[$label] count=$got (expected=$expected)"
  else
    fail_msg "[$label] count=$got != expected=$expected"
  fi
}

check_contains() {
  local label="$1"
  local file="$2"
  local pat="$3"
  if grep -Eq "$pat" "$file"; then
    pass_msg "[$label] matched in $(basename "$file")"
  else
    fail_msg "[$label] missing pattern '$pat' in $file"
  fi
}

run_checks() {
  echo "=== [B2] Deterministic Crypto Mirror & Structural Parity Check ==="
  echo "root: $ROOT"

  # 1. Normalized structural mirror diffs (catches ANY constant, shift, mask, or statement drift)
  check_normalized_pair "fe9_secp_canon" \
    "$FE9_PROD" "fe9_secp_store_canon" \
    "$MONT_FE9_PROOF" "spec_fe9_secp_canon" \
    norm_fe9_secp_canon

  check_normalized_pair "fe9_secp_reduce_d17" \
    "$FE9_PROD" "fe9_secp_reduce_d17" \
    "$MONT_FE9_PROOF" "fe9_secp256k1_fold_limbs" \
    norm_fe9_secp_reduce_d17

  check_normalized_pair "mont_sbb_borrow_bit" \
    "$MONT_PROD" "sbb_borrow_bit" \
    "$MONT_FE9_PROOF" "spec_sbb_borrow_bit" \
    norm_sbb_borrow_bit

  check_normalized_pair "mont_ct_sub_if_ge" \
    "$MONT_PROD" "ct_sub_if_ge_pure" \
    "$MONT_FE9_PROOF" "spec_ct_sub_if_ge" \
    norm_ct_sub_if_ge

  check_normalized_pair "mont_mul_u256" \
    "$MONT_PROD" "mont_mul_u256" \
    "$MONT_FE9_PROOF" "mont_mul_u256_spec" \
    norm_mont_mul_u256

  # 2. Exact reduction constant parity: 31264, 977, 4294968273 (0x1_0000_03D1)
  local prod_d17_31264 mirror_d17_31264 prod_d17_977 mirror_d17_977
  prod_d17_31264="$(extract_fn_body_canonical "$FE9_PROD" "fe9_secp_reduce_d17" | count_regex_in_stream '31264UL')"
  mirror_d17_31264="$(extract_fn_body_canonical "$MONT_FE9_PROOF" "fe9_secp256k1_fold_limbs" | count_regex_in_stream '31264UL')"
  check_equal_int "const_31264_prod_d17" "$prod_d17_31264" 10
  check_equal_int "const_31264_mirror_d17" "$mirror_d17_31264" "$prod_d17_31264"

  prod_d17_977="$(extract_fn_body_canonical "$FE9_PROD" "fe9_secp_reduce_d17" | count_regex_in_stream '977UL')"
  mirror_d17_977="$(extract_fn_body_canonical "$MONT_FE9_PROOF" "fe9_secp256k1_fold_limbs" | count_regex_in_stream '977UL')"
  check_equal_int "const_977_prod_d17" "$prod_d17_977" 1
  check_equal_int "const_977_mirror_d17" "$mirror_d17_977" "$prod_d17_977"

  check_contains "const_31264_smt_lemma" "$MONT_FE9_PROOF" 'c31264 == 31264UL'
  check_contains "const_977_smt_ecdsa_lemma" "$ECDSA_PROOF" 'c977 == 977UL'
  check_contains "const_4294968273_params_hex" "$PARAMS_PROD" 'const SECP256K1_P_C : UInt64 = 0x1_0000_03D1UL'
  check_contains "const_4294968273_mirror_hex" "$MONT_FE9_PROOF" 'const SPEC_SECP256K1_P_C : UInt64 = 0x1_0000_03D1UL'
  check_contains "const_4294968273_smt_ecdsa" "$ECDSA_PROOF" 'c_p == 4294968273UL'

  # 3. Carry mask parity (0x1fffffff, 0x00ffffff, 0xffffffff) & zero 0x0fffffff 28-bit mask drift
  local fe9_m29_hex mirror_m29_hex fe9_m24_hex mirror_m24_hex
  local limbs_m32_hex mont_m32_hex mirror_m32_hex
  fe9_m29_hex="$(grep -E '^const FE9_M29 : UInt64 =' "$FE9_PROD" | normalize_hex_tokens | grep -Eo '0x[0-9a-f]+' | head -n 1 || true)"
  mirror_m29_hex="$(grep -E '^const SPEC_FE9_M29 : UInt64 =' "$MONT_FE9_PROOF" | normalize_hex_tokens | grep -Eo '0x[0-9a-f]+' | head -n 1 || true)"
  if [ "$fe9_m29_hex" = "0x1fffffff" ] && [ "$mirror_m29_hex" = "0x1fffffff" ]; then
    pass_msg "[mask_0x1fffffff] FE9_M29 == SPEC_FE9_M29 == 0x1fffffff"
  else
    fail_msg "[mask_0x1fffffff] mismatch prod='$fe9_m29_hex' mirror='$mirror_m29_hex'"
  fi

  # Verify no 29-bit mask drifted to truncated 28-bit 0x0fffffff
  local bad_28_prod bad_28_mirror
  bad_28_prod="$(grep -E '^const FE9_M29' "$FE9_PROD" | normalize_hex_tokens | grep -c '0x0fffffff' || true)"
  bad_28_mirror="$(grep -E '^const SPEC_FE9_M29' "$MONT_FE9_PROOF" | normalize_hex_tokens | grep -c '0x0fffffff' || true)"
  check_equal_int "no_mask_0x0fffffff_drift_prod" "$bad_28_prod" 0
  check_equal_int "no_mask_0x0fffffff_drift_mirror" "$bad_28_mirror" 0

  fe9_m24_hex="$(grep -E '^const FE9_M24 : UInt64 =' "$FE9_PROD" | normalize_hex_tokens | grep -Eo '0x[0-9a-f]+' | head -n 1 || true)"
  mirror_m24_hex="$(grep -E '^const SPEC_FE9_M24 : UInt64 =' "$MONT_FE9_PROOF" | normalize_hex_tokens | grep -Eo '0x[0-9a-f]+' | head -n 1 || true)"
  if [ "$fe9_m24_hex" = "0x00ffffff" ] && [ "$mirror_m24_hex" = "0x00ffffff" ]; then
    pass_msg "[mask_0x00ffffff] FE9_M24 == SPEC_FE9_M24 == 0x00ffffff"
  else
    fail_msg "[mask_0x00ffffff] mismatch prod='$fe9_m24_hex' mirror='$mirror_m24_hex'"
  fi

  limbs_m32_hex="$(grep -E '^const MASK32_U64 : UInt64 =' "$LIMBS_PROD" | normalize_hex_tokens | grep -Eo '0x[0-9a-f]+' | head -n 1 || true)"
  mont_m32_hex="$(grep -E 'let mask32 = 0x' "$MONT_PROD" | normalize_hex_tokens | grep -Eo '0x[0-9a-f]+' | head -n 1 || true)"
  mirror_m32_hex="$(grep -E '^const SPEC_FE9_M32 : UInt64 =' "$MONT_FE9_PROOF" | normalize_hex_tokens | grep -Eo '0x[0-9a-f]+' | head -n 1 || true)"
  if [ "$limbs_m32_hex" = "0xffffffff" ] && [ "$mont_m32_hex" = "0xffffffff" ] && [ "$mirror_m32_hex" = "0xffffffff" ]; then
    pass_msg "[mask_0xffffffff] MASK32_U64 == mont.mask32 == SPEC_FE9_M32 == 0xffffffff"
  else
    fail_msg "[mask_0xffffffff] mismatch limbs='$limbs_m32_hex' mont='$mont_m32_hex' mirror='$mirror_m32_hex'"
  fi

  # 4. Limb counts & prime limb constants (9 Fe9 limbs, 17 d0..d16 sums, 8 CIOS passes)
  local prod_secp_p_limbs prod_p256_p_limbs
  prod_secp_p_limbs="$(grep -Ec '^const SECP_P[0-8] : Int64 =' "$FE9_PROD")"
  prod_p256_p_limbs="$(grep -Ec '^const P256_P[0-8] : Int64 =' "$FE9_PROD")"
  check_equal_int "limb_count_secp_p" "$prod_secp_p_limbs" 9
  check_equal_int "limb_count_p256_p" "$prod_p256_p_limbs" 9

  check_contains "secp_p0_hex_prod" "$FE9_PROD" '^const SECP_P0 : Int64 = 0x1FFF_FC2FL'
  check_contains "secp_p1_hex_prod" "$FE9_PROD" '^const SECP_P1 : Int64 = 0x1FFF_FFF7L'
  check_contains "secp_p8_hex_prod" "$FE9_PROD" '^const SECP_P8 : Int64 = 0x00FF_FFFFL'
  check_contains "secp_p0_dec_smt" "$MONT_FE9_PROOF" '536869935UL \+ c977 == 536870912UL'
  check_contains "secp_p1_dec_smt" "$MONT_FE9_PROOF" '536870903UL \+ 8UL \+ 1UL == 536870912UL'
  check_contains "secp_p8_dec_smt" "$MONT_FE9_PROOF" '16777215UL \+ 1UL == 16777216UL'

  local prod_cios_pass mirror_cios_pass
  prod_cios_pass="$(extract_fn_body_canonical "$MONT_PROD" "mont_mul_u256" | count_regex_in_stream 'for pass = 0; pass < 8; pass = pass [+] 1')"
  mirror_cios_pass="$(extract_fn_body_canonical "$MONT_FE9_PROOF" "mont_mul_u256_spec" | count_regex_in_stream 'for pass = 0; pass < 8; pass = pass [+] 1')"
  check_equal_int "cios_pass_count_prod" "$prod_cios_pass" 1
  check_equal_int "cios_pass_count_mirror" "$mirror_cios_pass" 1

  # 5. Shift count parity across fe9_secp_reduce_d17 <-> fe9_secp256k1_fold_limbs
  local sh_op sh_prod sh_mirror
  for sh_op in '>> 29' '<< 8' '>> 24' '<< 3'; do
    sh_prod="$(extract_fn_body_canonical "$FE9_PROD" "fe9_secp_reduce_d17" | count_regex_in_stream "$sh_op")"
    sh_mirror="$(extract_fn_body_canonical "$MONT_FE9_PROOF" "fe9_secp256k1_fold_limbs" | count_regex_in_stream "$sh_op")"
    check_equal_int "d17_shift_${sh_op// /_}" "$sh_mirror" "$sh_prod"
  done

  # Shift count parity in mont_mul_u256 <-> mont_mul_u256_spec
  for sh_op in '>> 32' '<< 32'; do
    sh_prod="$(extract_fn_body_canonical "$MONT_PROD" "mont_mul_u256" | count_regex_in_stream "$sh_op")"
    sh_mirror="$(extract_fn_body_canonical "$MONT_FE9_PROOF" "mont_mul_u256_spec" | count_regex_in_stream "$sh_op")"
    check_equal_int "mont_shift_${sh_op// /_}" "$sh_mirror" "$sh_prod"
  done

  # 6. Radix-2^32 limb parity: libs/crypto_core/limbs.mbt vs proofs/crypto/{ecdsa_kernels,crypto_kernels}.mbt
  check_contains "limbs_base32_prod" "$LIMBS_PROD" '^const BASE32_U64 : UInt64 = 0x1_0000_0000UL'
  check_contains "limbs_adc_shift32_prod" "$LIMBS_PROD" 'let hi_sum = \(a >> 32\) \+ \(b >> 32\) \+ \(lo_sum >> 32\)'
  check_contains "limbs_sbb_base32_prod" "$LIMBS_PROD" 'let lo_diff = BASE32_U64 \+ \(a & MASK32_U64\) - \(b & MASK32_U64\) - bin'
  check_contains "limbs_mac_no_overflow_prod" "$LIMBS_PROD" '\{ lo: s2\.value, hi: prod\.hi \+ s1\.carry \+ s2\.carry \}'
  check_contains "ecdsa_adc_radix32_proof" "$ECDSA_PROOF" 'lo \+ carry_out \* 4294967296UL == a \+ b \+ carry_in'
  check_contains "ecdsa_sbb_radix32_proof" "$ECDSA_PROOF" 'lo \+ b \+ borrow_in == a \+ borrow_out \* 4294967296UL'
  check_contains "ecdsa_mac_radix32_proof" "$ECDSA_PROOF" 'hi \* 4294967296UL \+ lo == a \* b \+ acc \+ carry_in'
  check_contains "crypto_adc_radix32_proof" "$CRYPTO_PROOF" 'pub fn widening_adc_u32_in_u64\('
  check_contains "mont_d17_composed_lt_2p_proof" "$MONT_FE9_PROOF" 'pub fn fe9_secp256k1_d17_reduce_lt_2p\('

  if [ "$FAILURES" -gt 0 ]; then
    echo "MIRROR_CHECK_FAILED: $FAILURES check(s) failed" >&2
    return 1
  fi
  echo "MIRROR_CHECK_PASSED: 0 drift, all structural diffs & constant parities verified"
}

if [ "$DO_PRINT_DIGESTS" -eq 1 ]; then
  print_digests
fi

if [ "$DO_CHECK" -eq 1 ]; then
  run_checks
fi
