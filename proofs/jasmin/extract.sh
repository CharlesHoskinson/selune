#!/usr/bin/env bash
set -euo pipefail

# Extract EasyCrypt typing and lowering models from libs/crypto_jasmin/jazz/x86_64/*.jazz,
# verify bit-identical assembly regeneration, and write repo-relative MANIFEST.txt.

export LC_ALL=C
export TZ=UTC

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
# shellcheck source=proofs/jasmin/lib.sh
source "$SCRIPT_DIR/lib.sh"

if [[ -z "${_SELUNE_JASMIN_NIX:-}" ]] && { \
  ! command -v jasminc >/dev/null 2>&1 \
  || ! command -v jasmin2ec >/dev/null 2>&1 \
  || ! command -v easycrypt >/dev/null 2>&1 \
  || ! command -v z3 >/dev/null 2>&1 \
  || ! command -v cvc5 >/dev/null 2>&1; \
}; then
  if command -v nix >/dev/null 2>&1; then
    export _SELUNE_JASMIN_NIX=1
    exec nix shell "$JASMIN_NIXPKGS#jasmin-compiler" "$JASMIN_NIXPKGS#easycrypt" "$JASMIN_NIXPKGS#z3" "$JASMIN_NIXPKGS#cvc5" -c bash "$0" "$@"
  fi
fi

for cmd in jasminc jasmin2ec easycrypt z3 cvc5 sha256sum cmp diff awk; do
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
    nix_lib="$(nix build --no-link --print-out-paths "$JASMIN_NIXPKGS#jasmin-compiler.lib" 2>/dev/null || true)"
    if [[ -n "$nix_lib" && -d "$nix_lib/lib/easycrypt/jasmin" ]]; then
      printf '%s\n' "$nix_lib/lib/easycrypt/jasmin"
      return 0
    fi
  fi

  echo "ERROR: could not locate Jasmin EasyCrypt stdlib; set JASMIN_ECLIB" >&2
  exit 1
}

MANIFEST="$SCRIPT_DIR/MANIFEST.txt"
# Check the active tools against the committed MANIFEST.txt before any
# compiler run. To move to new tool versions, update JASMIN_NIXPKGS in lib.sh
# and the "Tool versions" block of MANIFEST.txt first.
if [[ -s "$MANIFEST" ]]; then
  check_tool_versions "$MANIFEST" || exit 1
else
  echo "ERROR: missing $MANIFEST; cannot check tool versions" >&2
  exit 1
fi
echo "PASS [toolchain] jasminc, jasmin2ec, easycrypt, z3, cvc5 versions match MANIFEST.txt"

ECLIB="$(resolve_eclib)"

WORKDIR="$(mktemp -d)"
trap 'rm -rf "${WORKDIR:?}"' EXIT
mkdir -p "$WORKDIR/asm_regen"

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

mkdir -p "$SCRIPT_DIR/extracted" "$SCRIPT_DIR/extracted_lowering"

for name in "${ALL_MODULES[@]}"; do
  jazz_src="$REPO_ROOT/libs/crypto_jasmin/jazz/x86_64/${name}.jazz"
  asm_ref="$REPO_ROOT/libs/crypto_jasmin/gen/x86_64/${name}.s"
  asm_out="$WORKDIR/asm_regen/${name}.s"
  jasminc_log="$WORKDIR/jasminc_${name}.log"
  [[ -s "$jazz_src" ]] || { echo "ERROR: missing $jazz_src" >&2; exit 1; }
  [[ -s "$asm_ref" ]] || { echo "ERROR: missing $asm_ref" >&2; exit 1; }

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
    echo "ERROR: regenerated ${name}.s differs from committed $asm_ref" >&2
    exit 1
  }
  echo "PASS [repro] libs/crypto_jasmin/gen/x86_64/${name}.s bit-identical"

  fn_args=()
  IFS=, read -ra fn_list <<< "${FUNCS[$name]}"
  for fn in "${fn_list[@]}"; do
    fn_args+=("--function=$fn")
  done

  ec_base="${OUT_EC[$name]}"
  jasmin2ec --arch=x86-64 --compile=typing --array-model=warray --global-model=sign=unsigned \
    "${fn_args[@]}" \
    --output-array="$SCRIPT_DIR/extracted" \
    -o "$SCRIPT_DIR/extracted/${ec_base}.ec" \
    "$jazz_src"
  echo "PASS [extract typing] proofs/jasmin/extracted/${ec_base}.ec"

  if [[ -n "${HAS_LOWERING[$name]:-}" ]]; then
    jasmin2ec --arch=x86-64 --compile=lowering --global-model=sign=unsigned \
      "${fn_args[@]}" \
      --output-array="$SCRIPT_DIR/extracted_lowering" \
      -o "$SCRIPT_DIR/extracted_lowering/${ec_base}_low.ec" \
      "$jazz_src"
    echo "PASS [extract lowering] proofs/jasmin/extracted_lowering/${ec_base}_low.ec"
  fi
done

for ec in Array4.ec Array5.ec Array6.ec Array8.ec Array11.ec Array12.ec \
          Array28.ec Array32.ec Array68.ec Array96.ec Array132.ec Array257.ec \
          WArray32.ec WArray40.ec WArray48.ec WArray64.ec WArray88.ec WArray96.ec \
          WArray224.ec WArray256.ec WArray264.ec WArray514.ec WArray544.ec WArray768.ec \
          Secp256k1_fp.ec Secp256k1_fn.ec P256_fp_mont.ec P256_fn_mont.ec \
          Secp256k1_point_ct.ec P256_point_ct.ec Secp256k1_point_pub.ec P256_point_pub.ec; do
  easycrypt compile -no-eco -I Jasmin:"$ECLIB" -I "$SCRIPT_DIR/extracted" "$SCRIPT_DIR/extracted/$ec" >/dev/null 2>&1
  echo "PASS [easycrypt compile] proofs/jasmin/extracted/$ec"
done

for ec in BArray32.ec BArray40.ec \
          Secp256k1_fp_low.ec Secp256k1_fn_low.ec P256_fp_mont_low.ec P256_fn_mont_low.ec; do
  easycrypt compile -no-eco -I Jasmin:"$ECLIB" -I "$SCRIPT_DIR/extracted_lowering" "$SCRIPT_DIR/extracted_lowering/$ec" >/dev/null 2>&1
  echo "PASS [easycrypt compile] proofs/jasmin/extracted_lowering/$ec"
done

{
  echo "Silverfire Jasmin x86-64 EasyCrypt Proof Manifest"
  echo ""
  echo "Tool versions:"
  echo "  jasminc:   $(tool_version jasminc)"
  echo "  jasmin2ec: $(tool_version jasmin2ec)"
  echo "  easycrypt: $(tool_version easycrypt)"
  echo "  z3:        $(tool_version z3)"
  echo "  cvc5:      $(tool_version cvc5)"
  echo ""
  echo "SHA-256 checksums (Jasmin sources & committed asm):"
  (
    cd "$REPO_ROOT"
    for name in "${ALL_MODULES[@]}"; do
      sha256sum "libs/crypto_jasmin/jazz/x86_64/${name}.jazz"
      sha256sum "libs/crypto_jasmin/gen/x86_64/${name}.s"
    done
  )
  echo ""
  echo "SHA-256 checksums (extracted EasyCrypt theories):"
  (
    cd "$REPO_ROOT"
    for ec in proofs/jasmin/extracted/*.ec proofs/jasmin/extracted_lowering/*.ec; do
      sha256sum "$ec"
    done | LC_ALL=C sort -k 2
  )
  echo ""
  echo "SHA-256 checksums (hand-written EasyCrypt proofs):"
  (
    cd "$REPO_ROOT"
    for ec in proofs/jasmin/proofs/*.ec; do
      sha256sum "$ec"
    done | LC_ALL=C sort -k 2
  )
  echo ""
  echo "SHA-256 checksums (Jasmin EasyCrypt stdlib *.ec):"
  (
    cd "$ECLIB"
    for ec in *.ec; do
      sha256sum "$ec"
    done | LC_ALL=C sort -k 2
  )
} > "$MANIFEST"

echo "Wrote proofs/jasmin/MANIFEST.txt"
