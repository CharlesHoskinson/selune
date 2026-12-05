#!/usr/bin/env bash
set -euo pipefail

# Standalone verifier for Silverfire Jasmin x86-64 EasyCrypt proofs.
# Usage: ./proofs/jasmin/check.sh

export LC_ALL=C
export TZ=UTC

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

if [[ -z "${_SELUNE_JASMIN_NIX:-}" ]] && { \
  ! command -v jasminc >/dev/null 2>&1 \
  || ! command -v jasmin2ec >/dev/null 2>&1 \
  || ! command -v easycrypt >/dev/null 2>&1 \
  || ! command -v z3 >/dev/null 2>&1 \
  || ! command -v cvc5 >/dev/null 2>&1; \
}; then
  if command -v nix >/dev/null 2>&1; then
    export _SELUNE_JASMIN_NIX=1
    exec nix shell nixpkgs#jasmin-compiler nixpkgs#easycrypt nixpkgs#z3 nixpkgs#cvc5 -c bash "$0" "$@"
  fi
fi

for cmd in jasminc jasmin2ec easycrypt z3 cvc5 sha256sum cmp diff awk sed grep; do
  command -v "$cmd" >/dev/null 2>&1 || {
    echo "ERROR: required command not found in PATH: $cmd" >&2
    exit 1
  }
done

resolve_eclib() {
  if [[ -n "${JASMIN_ECLIB:-}" ]]; then
    [[ -d "$JASMIN_ECLIB" ]] || {
      echo "ERROR: JASMIN_ECLIB directory does not exist: $JASMIN_ECLIB" >&2
      exit 1
    }
    printf '%s\n' "$JASMIN_ECLIB"
    return 0
  fi

  local prefix
  prefix="$(cd "$(dirname "$(command -v jasmin2ec)")/.." && pwd)"
  for cand in \
    "$prefix/lib/easycrypt/jasmin" \
    "$prefix/share/jasmin/easycrypt" \
    "$prefix/share/easycrypt/jasmin"; do
    if [[ -d "$cand" ]]; then
      printf '%s\n' "$cand"
      return 0
    fi
  done

  if command -v opam >/dev/null 2>&1; then
    local opam_share
    opam_share="$(opam var share 2>/dev/null || true)"
    if [[ -n "$opam_share" ]]; then
      for cand in "$opam_share/jasmin/easycrypt" "$opam_share/easycrypt/jasmin"; do
        if [[ -d "$cand" ]]; then
          printf '%s\n' "$cand"
          return 0
        fi
      done
    fi
  fi

  if command -v nix >/dev/null 2>&1; then
    local nix_lib
    nix_lib="$(nix build --no-link --print-out-paths nixpkgs#jasmin-compiler.lib 2>/dev/null || true)"
    if [[ -n "$nix_lib" && -d "$nix_lib/lib/easycrypt/jasmin" ]]; then
      printf '%s\n' "$nix_lib/lib/easycrypt/jasmin"
      return 0
    fi
  fi

  echo "ERROR: could not locate Jasmin EasyCrypt stdlib; set JASMIN_ECLIB" >&2
  exit 1
}

ECLIB="$(resolve_eclib)"
MANIFEST="$SCRIPT_DIR/MANIFEST.txt"
[[ -s "$MANIFEST" ]] || {
  echo "ERROR: missing $MANIFEST" >&2
  exit 1
}

WORKDIR="$(mktemp -d)"
trap 'rm -rf "${WORKDIR:?}"' EXIT
mkdir -p "$WORKDIR/asm_regen" "$WORKDIR/extracted" "$WORKDIR/extracted_lowering"

FIELD_MODULES=(secp256k1_fp secp256k1_fn p256_fp_mont p256_fn_mont)
POINT_CT_MODULES=(secp256k1_point_ct p256_point_ct)
POINT_PUB_MODULES=(secp256k1_point_pub p256_point_pub)
ALL_MODULES=("${FIELD_MODULES[@]}" "${POINT_CT_MODULES[@]}" "${POINT_PUB_MODULES[@]}")

declare -A OUT_EC=(
  [secp256k1_fp]="Secp256k1_fp"
  [secp256k1_fn]="Secp256k1_fn"
  [p256_fp_mont]="P256_fp_mont"
  [p256_fn_mont]="P256_fn_mont"
  [secp256k1_point_ct]="Secp256k1_point_ct"
  [p256_point_ct]="P256_point_ct"
  [secp256k1_point_pub]="Secp256k1_point_pub"
  [p256_point_pub]="P256_point_pub"
)

declare -A FUNCS=(
  [secp256k1_fp]="sfj_k1_fp_add,sfj_k1_fp_sub,sfj_k1_fp_neg,sfj_k1_fp_mul,sfj_k1_fp_sqr,sfj_k1_fp_cselect,sfj_k1_fp_inv_ct,sfj_k1_fp_sqrt_pub"
  [secp256k1_fn]="sfj_k1_fn_add,sfj_k1_fn_sub,sfj_k1_fn_mul,sfj_k1_fn_inv_ct"
  [p256_fp_mont]="sfj_p256_fp_to_mont,sfj_p256_fp_from_mont,sfj_p256_fp_mul_mont,sfj_p256_fp_sqr_mont,sfj_p256_fp_add,sfj_p256_fp_sub,sfj_p256_fp_neg,sfj_p256_fp_cselect,sfj_p256_fp_inv_ct,sfj_p256_fp_sqrt_pub"
  [p256_fn_mont]="sfj_p256_fn_add,sfj_p256_fn_sub,sfj_p256_fn_mul,sfj_p256_fn_inv_ct"
  [secp256k1_point_ct]="sfj_k1_scalar_mul_base_ct_x86,sfj_k1_sign_core_ct_x86"
  [p256_point_ct]="sfj_p256_scalar_mul_base_ct_x86,sfj_p256_sign_core_ct_x86"
  [secp256k1_point_pub]="sfj_k1_verify_ecdsa_x86,sfj_k1_verify_bip340_x86,sfj_k1_pub_decompress_x86"
  [p256_point_pub]="sfj_p256_verify_x86,sfj_p256_pub_decompress_x86"
)

declare -A HAS_LOWERING=(
  [secp256k1_fp]=1
  [secp256k1_fn]=1
  [p256_fp_mont]=1
  [p256_fn_mont]=1
)

declare -A NEEDS_STACK_ZERO=(
  [secp256k1_fp]=1
  [secp256k1_fn]=1
  [p256_fp_mont]=1
  [p256_fn_mont]=1
  [secp256k1_point_ct]=1
  [p256_point_ct]=1
)

manifest_sha() {
  local rel="$1"
  local match
  match="$(awk -v target="$rel" 'NF == 2 && $2 == target { print $1; exit }' "$MANIFEST")"
  [[ -n "$match" ]] || {
    echo "ERROR: missing SHA-256 entry in MANIFEST.txt for $rel" >&2
    exit 1
  }
  printf '%s\n' "$match"
}

echo "=== 1. Verifying live Jasmin sources, committed asm, MANIFEST hashes, and extraction ==="
for name in "${ALL_MODULES[@]}"; do
  jazz_rel="libs/crypto_jasmin/jazz/x86_64/${name}.jazz"
  asm_rel="libs/crypto_jasmin/gen/x86_64/${name}.s"
  jazz_src="$REPO_ROOT/$jazz_rel"
  asm_ref="$REPO_ROOT/$asm_rel"
  asm_out="$WORKDIR/asm_regen/${name}.s"
  jasminc_log="$WORKDIR/jasminc_${name}.log"
  [[ -s "$jazz_src" ]] || { echo "ERROR: missing $jazz_rel" >&2; exit 1; }
  [[ -s "$asm_ref" ]] || { echo "ERROR: missing $asm_rel" >&2; exit 1; }

  want_jazz_sha="$(manifest_sha "$jazz_rel")"
  want_asm_sha="$(manifest_sha "$asm_rel")"
  got_jazz_sha="$(sha256sum "$jazz_src" | awk '{print $1}')"
  got_asm_sha="$(sha256sum "$asm_ref" | awk '{print $1}')"

  [[ "$got_jazz_sha" == "$want_jazz_sha" ]] || {
    echo "ERROR: $jazz_rel sha256 mismatch ($got_jazz_sha != $want_jazz_sha)" >&2
    exit 1
  }
  [[ "$got_asm_sha" == "$want_asm_sha" ]] || {
    echo "ERROR: $asm_rel sha256 mismatch ($got_asm_sha != $want_asm_sha)" >&2
    exit 1
  }

  jasminc_flags=(-arch x86-64 -wall)
  if [[ -n "${NEEDS_STACK_ZERO[$name]:-}" ]]; then
    jasminc_flags+=(-stack-zero loopSCT)
  fi
  if ! jasminc "${jasminc_flags[@]}" -o "$asm_out" "$jazz_src" 2>"$jasminc_log"; then
    cat "$jasminc_log" >&2
    exit 1
  fi
  grep -q '\.note\.GNU-stack' "$asm_out" || printf '\t.section\t".note.GNU-stack", "", %%progbits\n' >> "$asm_out"
  cmp -s "$asm_ref" "$asm_out" || {
    echo "ERROR: regenerated ${name}.s differs from committed $asm_rel" >&2
    exit 1
  }
  echo "PASS [repro] $asm_rel bit-identical ($got_asm_sha)"

  fn_args=()
  IFS=, read -ra fn_list <<< "${FUNCS[$name]}"
  for fn in "${fn_list[@]}"; do
    fn_args+=("--function=$fn")
  done

  ec_base="${OUT_EC[$name]}"
  jasmin2ec --arch=x86-64 --compile=typing --array-model=warray --global-model=sign=unsigned \
    "${fn_args[@]}" \
    --output-array="$WORKDIR/extracted" \
    -o "$WORKDIR/extracted/${ec_base}.ec" \
    "$jazz_src"

  if [[ -n "${HAS_LOWERING[$name]:-}" ]]; then
    jasmin2ec --arch=x86-64 --compile=lowering --global-model=sign=unsigned \
      "${fn_args[@]}" \
      --output-array="$WORKDIR/extracted_lowering" \
      -o "$WORKDIR/extracted_lowering/${ec_base}_low.ec" \
      "$jazz_src"
  fi
done

shopt -s nullglob
extracted_files=("$SCRIPT_DIR/extracted/"*.ec)
extracted_low_files=("$SCRIPT_DIR/extracted_lowering/"*.ec)
proof_files=("$SCRIPT_DIR/proofs/"*.ec)
shopt -u nullglob
[[ "${#extracted_files[@]}" -eq 32 ]] || {
  echo "ERROR: expected 32 extracted typing files in $SCRIPT_DIR/extracted, found ${#extracted_files[@]}" >&2
  exit 1
}
[[ "${#extracted_low_files[@]}" -eq 6 ]] || {
  echo "ERROR: expected 6 extracted lowering files in $SCRIPT_DIR/extracted_lowering, found ${#extracted_low_files[@]}" >&2
  exit 1
}
[[ "${#proof_files[@]}" -eq 47 ]] || {
  echo "ERROR: expected 47 proof files in $SCRIPT_DIR/proofs, found ${#proof_files[@]}" >&2
  exit 1
}

diff -ru "$SCRIPT_DIR/extracted" "$WORKDIR/extracted"
echo "PASS [extract-diff] extracted/ matches fresh jasmin2ec --compile=typing"
diff -ru "$SCRIPT_DIR/extracted_lowering" "$WORKDIR/extracted_lowering"
echo "PASS [extract-diff] extracted_lowering/ matches fresh jasmin2ec --compile=lowering"

for ec in "${extracted_files[@]}"; do
  rel="proofs/jasmin/extracted/$(basename "$ec")"
  want_sha="$(manifest_sha "$rel")"
  got_sha="$(sha256sum "$ec" | awk '{print $1}')"
  [[ "$got_sha" == "$want_sha" ]] || {
    echo "ERROR: $rel sha256 mismatch ($got_sha != $want_sha)" >&2
    exit 1
  }
done

for ec in "${extracted_low_files[@]}"; do
  rel="proofs/jasmin/extracted_lowering/$(basename "$ec")"
  want_sha="$(manifest_sha "$rel")"
  got_sha="$(sha256sum "$ec" | awk '{print $1}')"
  [[ "$got_sha" == "$want_sha" ]] || {
    echo "ERROR: $rel sha256 mismatch ($got_sha != $want_sha)" >&2
    exit 1
  }
done

for ec in "${proof_files[@]}"; do
  rel="proofs/jasmin/proofs/$(basename "$ec")"
  want_sha="$(manifest_sha "$rel")"
  got_sha="$(sha256sum "$ec" | awk '{print $1}')"
  [[ "$got_sha" == "$want_sha" ]] || {
    echo "ERROR: $rel sha256 mismatch ($got_sha != $want_sha)" >&2
    exit 1
  }
done

stdlib_checked=0
while IFS=$'\t' read -r want_sha ec_name; do
  [[ -s "$ECLIB/$ec_name" ]] || {
    echo "ERROR: missing pinned Jasmin stdlib file: $ECLIB/$ec_name" >&2
    exit 1
  }
  got_sha="$(sha256sum "$ECLIB/$ec_name" | awk '{print $1}')"
  [[ "$got_sha" == "$want_sha" ]] || {
    echo "ERROR: Jasmin stdlib $ec_name sha256 mismatch ($got_sha != $want_sha)" >&2
    exit 1
  }
  stdlib_checked=$((stdlib_checked + 1))
done < <(awk '
  /^SHA-256 checksums \(Jasmin EasyCrypt stdlib/ { in_sec = 1; next }
  in_sec && /^$/ { in_sec = 0; next }
  in_sec && NF == 2 { printf "%s\t%s\n", $1, $2 }
' "$MANIFEST")
[[ "$stdlib_checked" -ge 15 ]] || {
  echo "ERROR: expected >= 15 Jasmin stdlib checksums in MANIFEST.txt, checked $stdlib_checked" >&2
  exit 1
}
echo "PASS [manifest] extracted, proof, and $stdlib_checked Jasmin stdlib files match MANIFEST.txt SHA-256 digests"

echo "=== 2. Auditing proofs/*.ec for admit / axiom / abort / pragma and expected 98 lemmas (awk, comment-stripped) ==="

EXPECTED_LEMMAS="\
sfj_k1_fp_add_spec sfj_k1_fp_add_low_equiv sfj_k1_fp_add_low_spec \
sfj_k1_fp_sub_spec sfj_k1_fp_sub_low_equiv sfj_k1_fp_sub_low_spec \
sfj_k1_fp_neg_spec sfj_k1_fp_neg_low_equiv sfj_k1_fp_neg_low_spec \
sfj_k1_fp_cselect_spec sfj_k1_fp_cselect_low_equiv sfj_k1_fp_cselect_low_spec \
sfj_k1_fp_mul_spec sfj_k1_fp_mul_low_equiv sfj_k1_fp_mul_low_spec \
sfj_k1_fp_sqr_spec sfj_k1_fp_sqr_low_equiv sfj_k1_fp_sqr_low_spec \
sfj_k1_fp_inv_ct_spec sfj_k1_fp_inv_ct_low_equiv sfj_k1_fp_inv_ct_low_spec \
sfj_k1_fp_sqrt_pub_spec sfj_k1_fp_sqrt_pub_low_equiv sfj_k1_fp_sqrt_pub_low_spec \
sfj_k1_fp_sqr_eq_mul sfj_k1_fp_sqr_eq_mul_low \
sfj_k1_fn_add_spec sfj_k1_fn_add_low_equiv sfj_k1_fn_add_low_spec \
sfj_k1_fn_sub_spec sfj_k1_fn_sub_low_equiv sfj_k1_fn_sub_low_spec \
sfj_k1_fn_mul_spec sfj_k1_fn_mul_low_equiv sfj_k1_fn_mul_low_spec \
sfj_k1_fn_inv_ct_spec sfj_k1_fn_inv_ct_low_equiv sfj_k1_fn_inv_ct_low_spec \
sfj_p256_fp_to_mont_spec sfj_p256_fp_to_mont_low_equiv sfj_p256_fp_to_mont_low_spec \
sfj_p256_fp_from_mont_spec sfj_p256_fp_from_mont_low_equiv sfj_p256_fp_from_mont_low_spec \
sfj_p256_fp_mul_mont_spec sfj_p256_fp_mul_mont_low_equiv sfj_p256_fp_mul_mont_low_spec \
sfj_p256_fp_sqr_mont_spec sfj_p256_fp_sqr_mont_low_equiv sfj_p256_fp_sqr_mont_low_spec \
sfj_p256_fp_add_spec sfj_p256_fp_add_low_equiv sfj_p256_fp_add_low_spec \
sfj_p256_fp_sub_spec sfj_p256_fp_sub_low_equiv sfj_p256_fp_sub_low_spec \
sfj_p256_fp_neg_spec sfj_p256_fp_neg_low_equiv sfj_p256_fp_neg_low_spec \
sfj_p256_fp_cselect_spec sfj_p256_fp_cselect_low_equiv sfj_p256_fp_cselect_low_spec \
sfj_p256_fp_inv_ct_spec sfj_p256_fp_inv_ct_low_equiv sfj_p256_fp_inv_ct_low_spec \
sfj_p256_fp_sqrt_pub_spec sfj_p256_fp_sqrt_pub_low_equiv sfj_p256_fp_sqrt_pub_low_spec \
p256_fp_mont_roundtrip p256_fp_mont_roundtrip_low_equiv p256_fp_mont_roundtrip_low \
sfj_p256_fn_add_spec sfj_p256_fn_add_low_equiv sfj_p256_fn_add_low_spec \
sfj_p256_fn_sub_spec sfj_p256_fn_sub_low_equiv sfj_p256_fn_sub_low_spec \
sfj_p256_fn_mul_spec sfj_p256_fn_mul_low_equiv sfj_p256_fn_mul_low_spec \
sfj_p256_fn_inv_ct_spec sfj_p256_fn_inv_ct_low_equiv sfj_p256_fn_inv_ct_low_spec \
sfj_k1_scalar_mul_base_ct_x86_spec sfj_k1_scalar_mul_base_ct_x86_G_spec \
sfj_k1_sign_core_ct_x86_spec sfj_k1_sign_core_ecdsa_verify_spec \
sfj_p256_scalar_mul_base_ct_x86_spec sfj_p256_scalar_mul_base_ct_x86_G_spec \
sfj_p256_sign_core_ct_x86_spec sfj_p256_sign_core_ecdsa_verify_spec \
sfj_k1_verify_ecdsa_x86_spec sfj_k1_verify_bip340_x86_spec sfj_k1_pub_decompress_x86_spec \
pub_sfj_p256_pub_decompress_x86_null_spec pub_sfj_p256_pub_decompress_x86_spec \
pub_sfj_p256_verify_x86_bad_header_spec pub_sfj_p256_verify_x86_spec"

awk -v expected_str="$EXPECTED_LEMMAS" '
BEGIN {
  depth = 0
  hits = 0
  cur_file = ""
  n_exp = split(expected_str, exp_arr, /[[:space:]]+/)
}
FNR == 1 {
  if (cur_file != "" && depth != 0) {
    printf "FAIL [audit] %s: unclosed EasyCrypt comment (depth=%d)\n", cur_file, depth > "/dev/stderr"
    hits++
  }
  depth = 0
  cur_file = FILENAME
}
{
  line = $0
  n = length(line)
  cleaned = ""
  i = 1
  while (i <= n) {
    two = (i < n) ? substr(line, i, 2) : ""
    if (two == "(*") {
      depth++
      cleaned = cleaned " "
      i += 2
    } else if (depth > 0 && two == "*)") {
      depth--
      cleaned = cleaned " "
      i += 2
    } else if (depth > 0) {
      i += 1
    } else {
      cleaned = cleaned substr(line, i, 1)
      i += 1
    }
  }
  if (cleaned ~ /(^|[^A-Za-z0-9_])(admit|axiom|abort|pragma)([^A-Za-z0-9_]|$)/) {
    printf "FAIL [audit] %s:%d: %s\n", FILENAME, FNR, line > "/dev/stderr"
    hits++
  }
  if (cleaned ~ /^[[:space:]]*lemma[[:space:]]+[A-Za-z0-9_]+/) {
    tmp = cleaned
    sub(/^[[:space:]]*lemma[[:space:]]+/, "", tmp)
    sub(/[^A-Za-z0-9_].*$/, "", tmp)
    seen_lemma[tmp] = 1
  }
}
END {
  if (cur_file != "" && depth != 0) {
    printf "FAIL [audit] %s: unclosed EasyCrypt comment (depth=%d)\n", cur_file, depth > "/dev/stderr"
    hits++
  }
  for (k = 1; k <= n_exp; k++) {
    lname = exp_arr[k]
    if (lname != "" && !(lname in seen_lemma)) {
      printf "FAIL [audit] missing expected lemma: %s\n", lname > "/dev/stderr"
      hits++
    }
  }
  if (hits > 0) {
    exit 1
  }
}
' "${proof_files[@]}"
echo "PASS [audit] 0 admits/axioms/aborts/pragmas and all 98 expected lemmas verified across ${#proof_files[@]} proof files"

echo "=== 3. Checking all extracted & proof theories in EasyCrypt (-no-eco -p Z3 -p CVC5) ==="
run_ec() {
  local label="$1"
  shift
  local raw raw_lines clean rc=0
  raw="$(easycrypt compile -no-eco "$@" 2>&1)" || rc=$?
  raw_lines="$(printf '%s\n' "$raw" | tr '\r' '\n')"
  clean="$(printf '%s\n' "$raw_lines" | grep -vE '^[[:space:]]*\[[-\\|/]\] \[[0-9]+\][[:space:]]+[0-9]+(\.[0-9]+)?%[[:space:]]*\([^)]*\)[[:space:]]*$' | sed '/^[[:space:]]*$/d' || true)"
  if [[ -n "$clean" ]]; then
    printf '%s\n' "$clean"
  fi
  if [[ "$rc" -ne 0 ]]; then
    echo "FAIL [easycrypt] $label (exit $rc)" >&2
    exit "$rc"
  fi
  if printf '%s\n' "$raw_lines" | grep -qiE '(^|[[:space:]]|\[)warning\b'; then
    echo "FAIL [easycrypt] warning emitted in $label" >&2
    exit 1
  fi
  echo "PASS [easycrypt] $label"
}

for ec in Array4.ec Array5.ec Array6.ec Array8.ec Array11.ec Array12.ec \
          Array28.ec Array32.ec Array68.ec Array96.ec Array132.ec Array257.ec \
          WArray32.ec WArray40.ec WArray48.ec WArray64.ec WArray88.ec WArray96.ec \
          WArray224.ec WArray256.ec WArray264.ec WArray514.ec WArray544.ec WArray768.ec \
          Secp256k1_fp.ec Secp256k1_fn.ec P256_fp_mont.ec P256_fn_mont.ec \
          Secp256k1_point_ct.ec P256_point_ct.ec Secp256k1_point_pub.ec P256_point_pub.ec; do
  run_ec "extracted/$ec" -I Jasmin:"$ECLIB" -I "$SCRIPT_DIR/extracted" \
    "$SCRIPT_DIR/extracted/$ec"
done

for ec in BArray32.ec BArray40.ec \
          Secp256k1_fp_low.ec Secp256k1_fn_low.ec P256_fp_mont_low.ec P256_fn_mont_low.ec; do
  run_ec "extracted_lowering/$ec" -I Jasmin:"$ECLIB" -I "$SCRIPT_DIR/extracted_lowering" \
    "$SCRIPT_DIR/extracted_lowering/$ec"
done

for ec in Common.ec \
          Primes.ec \
          SafeGCDPoly.ec \
          SafeGCD.ec \
          SafeGCDWords.ec \
          Secp256k1_fp_proof.ec \
          Secp256k1_fn_proof.ec \
          Secp256k1_fp_sqrt_proof.ec \
          Secp256k1_fp_inv_proof.ec \
          Secp256k1_fn_inv_proof.ec \
          P256_fp_mont_proof.ec \
          P256_fn_mont_proof.ec \
          P256_fp_sqrt_proof.ec \
          P256_fp_inv_proof.ec \
          P256_fn_inv_proof.ec \
          LoweringCommon.ec \
          Secp256k1_fp_low_proof.ec \
          Secp256k1_fn_low_proof.ec \
          Secp256k1_fp_sqrt_low_proof.ec \
          Secp256k1_fp_inv_low_proof.ec \
          Secp256k1_fn_inv_low_proof.ec \
          P256_fp_mont_low_proof.ec \
          P256_fn_mont_low_proof.ec \
          P256_fp_sqrt_low_proof.ec \
          P256_fp_inv_low_proof.ec \
          P256_fn_inv_low_proof.ec \
          EllipticCurve.ec \
          Secp256k1_curve.ec \
          P256_curve.ec \
          SafeGCDVar.ec \
          Secp256k1_glv.ec \
          Secp256k1_point_ct_proof.ec \
          P256_point_ct_proof.ec \
          Secp256k1_point_pub_field_proof.ec \
          Secp256k1_point_pub_inv_proof.ec \
          Secp256k1_point_pub_glv_proof.ec \
          Secp256k1_point_pub_jac_proof.ec \
          Secp256k1_point_pub_coz_proof.ec \
          Secp256k1_point_pub_lc_proof.ec \
          Secp256k1_point_pub_proof.ec \
          P256_pub_math.ec \
          P256_point_pub_field_proof.ec \
          P256_point_pub_inv_proof.ec \
          P256_point_pub_jac_proof.ec \
          P256_point_pub_coz_proof.ec \
          P256_point_pub_decompress_proof.ec \
          P256_point_pub_proof.ec; do
  run_ec "proofs/$ec" -I Jasmin:"$ECLIB" \
    -I "$SCRIPT_DIR/extracted" \
    -I "$SCRIPT_DIR/extracted_lowering" \
    -I "$SCRIPT_DIR/proofs" \
    -p Z3 -p CVC5 \
    "$SCRIPT_DIR/proofs/$ec"
done

echo "PASS [jasmin-proof] 35/35 x86-64 kernels verified (26 field/scalar typing+lowering, 9 point/sign/verify/decompress typing, 0 admits/axioms, 0 warnings)."
