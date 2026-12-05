#!/usr/bin/env bash
set -euo pipefail

# Multi-compiler -O2 -S assembly + LLVM-IR constant-time, stack-free, and
# release-build test-hook isolation gate for mbcrypto.c (CAG-17 / CAG-19 / SF-01 /
# R1-02 / A1-11 / A1-12).
# Portable, fail-closed, zero-Python (POSIX bash + awk + nm).

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SOURCE_PATH="${SCRIPT_DIR}/mbcrypto.c"
ARCH_NAME="$(uname -m)"
TARGET_SYMS=(
  "mbcrypto_rfc6979_select_candidate_ct"
  "mbcrypto_safegcd62_divsteps_ct"
  "mbcrypto_ct_modinv_u256"
  "mbcrypto_ct_mont_mul_mod_u256_ws"
)
STACK_FREE_SYMS=(
  "mbcrypto_ct_mont_mul_mod_u256_ws"
  "mbcrypto_sha256_compress_sw_ws"
)
if [ "${ARCH_NAME}" = "aarch64" ] || [ "${ARCH_NAME}" = "arm64" ]; then
  TARGET_SYMS+=("mbcrypto_sha256_compress_block_armv8")
  STACK_FREE_SYMS+=("mbcrypto_sha256_compress_block_armv8")
fi
ALLOW_SINGLE_COMPILER=0

usage() {
  printf 'Usage: %s [--source PATH] [--allow-single-compiler]\n' "$0" >&2
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --source)
      if [ "$#" -lt 2 ]; then
        printf 'FAIL: --source requires a file path\n' >&2
        usage
        exit 2
      fi
      SOURCE_PATH="$2"
      shift 2
      ;;
    --source=*)
      SOURCE_PATH="${1#--source=}"
      shift
      ;;
    --allow-single-compiler)
      ALLOW_SINGLE_COMPILER=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'FAIL: unknown argument: %s\n' "$1" >&2
      usage
      exit 2
      ;;
  esac
done

if [ ! -f "${SOURCE_PATH}" ]; then
  printf 'FAIL: source file not found: %s\n' "${SOURCE_PATH}" >&2
  exit 1
fi

SOURCE_DIR="$(cd "$(dirname "${SOURCE_PATH}")" && pwd)"

TMP_WORK="$(mktemp -d "${TMPDIR:-/tmp}/mbcrypto-ct-asm.XXXXXX")"
cleanup() {
  rm -rf "${TMP_WORK:?}"
}
trap cleanup EXIT

check_asm_file() {
  local cc_name="$1"
  local asm_file="$2"
  local sym="$3"

  awk -v cc="${cc_name}" -v sym="${sym}" '
    BEGIN {
      in_fn = 0
      found = 0
      insn_count = 0
      violations = 0

      # ARM64 conditional/compare branches (both Clang dotted b.<cc>, GCC undotted b<cc>, and Armv8.8 bc.<cc>)
      forbid["cbz"] = 1;  forbid["cbnz"] = 1
      forbid["tbz"] = 1;  forbid["tbnz"] = 1
      forbid["b.eq"] = 1; forbid["b.ne"] = 1; forbid["beq"] = 1; forbid["bne"] = 1; forbid["bc.eq"] = 1; forbid["bc.ne"] = 1
      forbid["b.cs"] = 1; forbid["b.hs"] = 1; forbid["bcs"] = 1; forbid["bhs"] = 1; forbid["bc.cs"] = 1; forbid["bc.hs"] = 1
      forbid["b.cc"] = 1; forbid["b.lo"] = 1; forbid["bcc"] = 1; forbid["blo"] = 1; forbid["bc.cc"] = 1; forbid["bc.lo"] = 1
      forbid["b.mi"] = 1; forbid["b.pl"] = 1; forbid["bmi"] = 1; forbid["bpl"] = 1; forbid["bc.mi"] = 1; forbid["bc.pl"] = 1
      forbid["b.vs"] = 1; forbid["b.vc"] = 1; forbid["bvs"] = 1; forbid["bvc"] = 1; forbid["bc.vs"] = 1; forbid["bc.vc"] = 1
      forbid["b.hi"] = 1; forbid["b.ls"] = 1; forbid["bhi"] = 1; forbid["bls"] = 1; forbid["bc.hi"] = 1; forbid["bc.ls"] = 1
      forbid["b.ge"] = 1; forbid["b.lt"] = 1; forbid["bge"] = 1; forbid["blt"] = 1; forbid["bc.ge"] = 1; forbid["bc.lt"] = 1
      forbid["b.gt"] = 1; forbid["b.le"] = 1; forbid["bgt"] = 1; forbid["ble"] = 1; forbid["bc.gt"] = 1; forbid["bc.le"] = 1

      # x86_64 conditional jumps and loop-family conditional transfers
      forbid["je"] = 1;   forbid["jne"] = 1
      forbid["jz"] = 1;   forbid["jnz"] = 1
      forbid["ja"] = 1;   forbid["jae"] = 1
      forbid["jb"] = 1;   forbid["jbe"] = 1
      forbid["jc"] = 1;   forbid["jnc"] = 1
      forbid["jg"] = 1;   forbid["jge"] = 1
      forbid["jl"] = 1;   forbid["jle"] = 1
      forbid["js"] = 1;   forbid["jns"] = 1
      forbid["jo"] = 1;   forbid["jno"] = 1
      forbid["jp"] = 1;   forbid["jnp"] = 1
      forbid["jpe"] = 1;  forbid["jpo"] = 1
      forbid["jna"] = 1;  forbid["jnae"] = 1
      forbid["jnb"] = 1;  forbid["jnbe"] = 1
      forbid["jng"] = 1;  forbid["jnge"] = 1
      forbid["jnl"] = 1;  forbid["jnle"] = 1
      forbid["jcxz"] = 1; forbid["jecxz"] = 1; forbid["jrcxz"] = 1
      forbid["loop"] = 1; forbid["loope"] = 1; forbid["loopne"] = 1
      forbid["loopz"] = 1; forbid["loopnz"] = 1

      # Variable-time division opcodes
      forbid["udiv"] = 1;  forbid["sdiv"] = 1
      forbid["div"] = 1;   forbid["idiv"] = 1
      forbid["divq"] = 1;  forbid["idivq"] = 1
      forbid["divl"] = 1;  forbid["idivl"] = 1
      forbid["divw"] = 1;  forbid["idivw"] = 1
      forbid["divb"] = 1;  forbid["idivb"] = 1

      start_re = "^[[:space:]]*_?" sym ":[[:space:]]*((//|#|;).*)?$"
      size_re  = "^[[:space:]]*\\.size[[:space:]]+_?" sym "([[:space:]]*,|$)"
    }
    {
      line = $0
      sub(/\r$/, "", line)

      if (!in_fn) {
        if (line ~ start_re) {
          in_fn = 1
          found = 1
        }
        next
      }

      if (line ~ size_re || line ~ /^[[:space:]]*\.cfi_endproc([[:space:]]|$)/) {
        in_fn = 0
        next
      }
      if (line ~ /^[[:space:]]*\.(section|text|data|rodata|bss|ident|addrsig|globl|global|type)[[:space:]]/) {
        in_fn = 0
        next
      }
      if (line ~ /^[A-Za-z_][A-Za-z0-9_$.]*:/ && line !~ /^L(BB|tmp|func_end|CFI|set)[0-9_]*/) {
        in_fn = 0
        next
      }

      # Strip leading whitespace and any inline label prefix (e.g. .L2: cbz ...)
      s = line
      sub(/^[[:space:]]+/, "", s)
      if (s ~ /^[A-Za-z0-9_.$-]+:/) {
        sub(/^[A-Za-z0-9_.$-]+:[[:space:]]*/, "", s)
      }

      # Skip blank lines, comments, and assembler directives
      if (s == "" || s ~ /^(\/\/|#|;|@)/ || s ~ /^\./) {
        next
      }

      # Extract lowercase instruction mnemonic (first token)
      tok = s
      sub(/[[:space:]].*$/, "", tok)
      mnem = tolower(tok)
      if (mnem == "") {
        next
      }

      insn_count++
      if ((mnem in forbid) || mnem ~ /^bc\.[a-z]+$/ || mnem ~ /^loop(e|ne|z|nz)?[wlq]?$/) {
        printf "FAIL [%s -O2 -S] %s line %d: forbidden opcode %s | %s\n", cc, sym, NR, mnem, line > "/dev/stderr"
        violations++
      }
    }
    END {
      if (!found) {
        printf "FAIL [%s -O2 -S] symbol %s missing from assembly\n", cc, sym > "/dev/stderr"
        exit 1
      }
      if (insn_count == 0) {
        printf "FAIL [%s -O2 -S] symbol %s has empty instruction body\n", cc, sym > "/dev/stderr"
        exit 1
      }
      if (violations > 0) {
        printf "FAIL [%s -O2 -S] %s: %d forbidden instruction(s) across %d instructions\n", cc, sym, violations, insn_count > "/dev/stderr"
        exit 1
      }
      printf "PASS [%s -O2 -S] %s: 0 forbidden opcodes (%d instructions audited)\n", cc, sym, insn_count
    }
  ' "${asm_file}"
}

check_llvm_ir_file() {
  local ir_file="$1"
  local sym="$2"

  awk -v sym="${sym}" '
    BEGIN {
      in_fn = 0
      found = 0
      body_lines = 0
      violations = 0
      def_re = "^define[[:space:]].*@" sym "\\("
    }
    {
      line = $0
      sub(/\r$/, "", line)

      if (!in_fn) {
        if (line ~ def_re) {
          in_fn = 1
          found = 1
        }
        next
      }

      if (line ~ /^}[[:space:]]*$/) {
        in_fn = 0
        next
      }

      # Strip LLVM IR comments beginning with ";"
      code = line
      sub(/;.*$/, "", code)
      trimmed = code
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", trimmed)
      if (trimmed == "") {
        next
      }
      body_lines++

      if (code ~ /(^|[[:space:]])br[[:space:]]+i1([[:space:]]|,|$)/ ||
          code ~ /(^|[[:space:]])switch[[:space:]]/ ||
          code ~ /(^|[[:space:]])udiv[[:space:]]/ ||
          code ~ /(^|[[:space:]])sdiv[[:space:]]/ ||
          code ~ /(^|[[:space:]])urem[[:space:]]/ ||
          code ~ /(^|[[:space:]])srem[[:space:]]/) {
        printf "FAIL [clang -O2 -emit-llvm] %s line %d: forbidden IR op | %s\n", sym, NR, trimmed > "/dev/stderr"
        violations++
      }
    }
    END {
      if (!found) {
        printf "FAIL [clang -O2 -emit-llvm] symbol @%s missing from LLVM IR\n", sym > "/dev/stderr"
        exit 1
      }
      if (body_lines == 0) {
        printf "FAIL [clang -O2 -emit-llvm] symbol @%s has empty IR body\n", sym > "/dev/stderr"
        exit 1
      }
      if (violations > 0) {
        printf "FAIL [clang -O2 -emit-llvm] @%s: %d forbidden IR op(s) across %d IR lines\n", sym, violations, body_lines > "/dev/stderr"
        exit 1
      }
      printf "PASS [clang -O2 -emit-llvm] @%s: 0 forbidden IR ops (%d IR lines audited)\n", sym, body_lines
    }
  ' "${ir_file}"
}

check_asm_no_secret_stack_stores() {
  local cc_name="$1"
  local asm_file="$2"
  local sym="$3"

  awk -v cc="${cc_name}" -v sym="${sym}" '
    BEGIN {
      in_fn = 0
      found = 0
      sp_refs = 0
      violations = 0
      start_re = "^[[:space:]]*_?" sym ":[[:space:]]*((//|#|;).*)?$"
      size_re  = "^[[:space:]]*\\.size[[:space:]]+_?" sym "([[:space:]]*,|$)"
    }
    {
      line = $0
      sub(/\r$/, "", line)
      if (!in_fn) {
        if (line ~ start_re) {
          in_fn = 1
          found = 1
        }
        next
      }
      if (line ~ size_re || line ~ /^[[:space:]]*\.cfi_endproc([[:space:]]|$)/) {
        in_fn = 0
        next
      }
      if (line ~ /^[[:space:]]*\.(section|text|data|rodata|bss|ident|addrsig|globl|global|type)[[:space:]]/) {
        in_fn = 0
        next
      }
      if (line ~ /^[A-Za-z_][A-Za-z0-9_$.]*:/ && line !~ /^L(BB|tmp|func_end|CFI|set)[0-9_]*/) {
        in_fn = 0
        next
      }

      s = line
      sub(/^[[:space:]]+/, "", s)
      if (s ~ /^[A-Za-z0-9_.$-]+:/) {
        sub(/^[A-Za-z0-9_.$-]+:[[:space:]]*/, "", s)
      }
      if (s == "" || s ~ /^(\/\/|#|;|@)/ || s ~ /^\./) {
        next
      }

      low = tolower(s)
      # Check stack memory operands (aarch64: [sp...], x86_64: (%rsp) / (%rbp))
      if (low ~ /\[sp([,\]])|\(%rsp\)|\(%rbp\)/) {
        sp_refs++
        # Allow ONLY callee-saved GPR prologue/epilogue save/restore:
        # aarch64: stp/ldp/str/ldr of x19..x30 only (no x0..x18, w*, v*, q*, d*, s*)
        if (low ~ /^(stp|ldp)[[:space:]]+(x19|x2[0-9]|x30|fp|lr),[[:space:]]*(x19|x2[0-9]|x30|fp|lr),[[:space:]]*\[sp/) {
          next
        }
        if (low ~ /^(str|ldr)[[:space:]]+(x19|x2[0-9]|x30|fp|lr),[[:space:]]*\[sp/) {
          next
        }
        # x86_64 callee-save mov to/from stack frame slots for rbx/rbp/r12..r15
        if (low ~ /^movq?[[:space:]]+%(rbx|rbp|r1[2-5]),[[:space:]]*[0-9-]*\(%rsp\)/ ||
            low ~ /^movq?[[:space:]]+[0-9-]*\(%rsp\),[[:space:]]*%(rbx|rbp|r1[2-5])/) {
          next
        }
        printf "FAIL [%s -O2 -S stack-free] %s line %d: non-callee-save stack access | %s\n", cc, sym, NR, line > "/dev/stderr"
        violations++
      }
    }
    END {
      if (!found) {
        printf "FAIL [%s -O2 -S stack-free] symbol %s missing from assembly\n", cc, sym > "/dev/stderr"
        exit 1
      }
      if (violations > 0) {
        printf "FAIL [%s -O2 -S stack-free] %s: %d secret/spill stack access(es)\n", cc, sym, violations > "/dev/stderr"
        exit 1
      }
      printf "PASS [%s -O2 -S stack-free] %s: 0 secret stack stores (%d callee-save sp ops)\n", cc, sym, sp_refs
    }
  ' "${asm_file}"
}

check_llvm_no_alloca() {
  local ir_file="$1"
  local sym="$2"

  awk -v sym="${sym}" '
    BEGIN {
      in_fn = 0
      found = 0
      violations = 0
      def_re = "^define[[:space:]].*@" sym "\\("
    }
    {
      line = $0
      sub(/\r$/, "", line)
      if (!in_fn) {
        if (line ~ def_re) {
          in_fn = 1
          found = 1
        }
        next
      }
      if (line ~ /^}[[:space:]]*$/) {
        in_fn = 0
        next
      }
      code = line
      sub(/;.*$/, "", code)
      if (code ~ /(^|[[:space:]])alloca[[:space:]]/) {
        printf "FAIL [clang -O2 -emit-llvm stack-free] @%s line %d: forbidden alloca | %s\n", sym, NR, code > "/dev/stderr"
        violations++
      }
    }
    END {
      if (!found) {
        printf "FAIL [clang -O2 -emit-llvm stack-free] symbol @%s missing from LLVM IR\n", sym > "/dev/stderr"
        exit 1
      }
      if (violations > 0) {
        printf "FAIL [clang -O2 -emit-llvm stack-free] @%s: %d alloca(s)\n", sym, violations > "/dev/stderr"
        exit 1
      }
      printf "PASS [clang -O2 -emit-llvm stack-free] @%s: 0 stack allocas\n", sym
    }
  ' "${ir_file}"
}

check_release_no_test_hooks() {
  local cc_bin="$1"
  local obj_out="${TMP_WORK:?}/mbcrypto_release.o"
  if ! "${cc_bin}" -std=c11 -O2 -DSELUNE_RELEASE_BUILD -c -I "${SOURCE_DIR}" -I "${SCRIPT_DIR}" "${SOURCE_PATH}" -o "${obj_out}"; then
    printf 'FAIL [A1-11 release-build] compilation failed for %s\n' "${SOURCE_PATH}" >&2
    return 1
  fi
  local leaked
  leaked="$(nm "${obj_out}" | awk '$3 ~ /(^|_)(g_test_|mbcrypto_test_)/ { print $0 }')"
  if [ -n "${leaked}" ]; then
    printf 'FAIL [A1-11 release-build] test-hook symbols leaked into release object:\n%s\n' "${leaked}" >&2
    return 1
  fi
  printf 'PASS [A1-11 release-build] %s: 0 g_test_*/mbcrypto_test_* symbols in release object\n' "${cc_bin}"

  # Negative controls: SELUNE_RELEASE_BUILD + MBCRYPTO_TEST_HOOKS or SELUNE_VAULT_TEST_HOOKS MUST fail compilation!
  if "${cc_bin}" -std=c11 -O2 -DSELUNE_RELEASE_BUILD -DMBCRYPTO_TEST_HOOKS -c -I "${SOURCE_DIR}" -I "${SCRIPT_DIR}" "${SOURCE_PATH}" -o "${TMP_WORK:?}/neg_hooks1.o" >/dev/null 2>&1; then
    printf 'FAIL [A1-11 neg-1] SELUNE_RELEASE_BUILD + MBCRYPTO_TEST_HOOKS unexpectedly compiled!\n' >&2
    return 1
  fi
  if "${cc_bin}" -std=c11 -O2 -DSELUNE_RELEASE_BUILD -DSELUNE_VAULT_TEST_HOOKS -c -I "${SOURCE_DIR}" -I "${SCRIPT_DIR}" "${SOURCE_PATH}" -o "${TMP_WORK:?}/neg_hooks2.o" >/dev/null 2>&1; then
    printf 'FAIL [A1-11 neg-2] SELUNE_RELEASE_BUILD + SELUNE_VAULT_TEST_HOOKS unexpectedly compiled!\n' >&2
    return 1
  fi
  printf 'PASS [A1-11 release-guard] %s rejects SELUNE_RELEASE_BUILD with MBCRYPTO_TEST_HOOKS or SELUNE_VAULT_TEST_HOOKS\n' "${cc_bin}"
  return 0
}

checked_compilers=0
checked_lanes=0
checked_gcc=0
checked_clang=0
checked_llvm_ir=0
failed=0

for cc in gcc clang; do
  if ! command -v "${cc}" >/dev/null 2>&1; then
    if [ "${ALLOW_SINGLE_COMPILER}" -eq 0 ]; then
      printf 'FAIL: required compiler '\''%s'\'' not found on PATH (all 3 lanes gcc asm, clang asm, clang LLVM-IR are mandatory; pass --allow-single-compiler only for local diagnostics)\n' "${cc}" >&2
      failed=1
    fi
    continue
  fi
  checked_compilers=$((checked_compilers + 1))

  asm_out="${TMP_WORK:?}/mbcrypto_${cc}.s"
  if ! "${cc}" -std=c11 -O2 -DSELUNE_RELEASE_BUILD -S -I "${SOURCE_DIR}" -I "${SCRIPT_DIR}" "${SOURCE_PATH}" -o "${asm_out}"; then
    printf 'FAIL [%s -O2 -S] compilation failed for %s\n' "${cc}" "${SOURCE_PATH}" >&2
    failed=1
    continue
  fi
  cc_asm_ok=1
  for sym in "${TARGET_SYMS[@]}"; do
    if ! check_asm_file "${cc}" "${asm_out}" "${sym}"; then
      cc_asm_ok=0
      failed=1
    fi
  done
  for sym in "${STACK_FREE_SYMS[@]}"; do
    if ! check_asm_no_secret_stack_stores "${cc}" "${asm_out}" "${sym}"; then
      cc_asm_ok=0
      failed=1
    fi
  done
  if [ "${cc_asm_ok}" -eq 1 ]; then
    checked_lanes=$((checked_lanes + 1))
    if [ "${cc}" = "gcc" ]; then
      checked_gcc=1
    else
      checked_clang=1
    fi
  fi

  if [ "${cc}" = "clang" ]; then
    ir_out="${TMP_WORK:?}/mbcrypto.ll"
    if ! clang -std=c11 -O2 -DSELUNE_RELEASE_BUILD -S -emit-llvm -I "${SOURCE_DIR}" -I "${SCRIPT_DIR}" "${SOURCE_PATH}" -o "${ir_out}"; then
      printf 'FAIL [clang -O2 -emit-llvm] compilation failed for %s\n' "${SOURCE_PATH}" >&2
      failed=1
      continue
    fi
    ir_ok=1
    for sym in "${TARGET_SYMS[@]}"; do
      if ! check_llvm_ir_file "${ir_out}" "${sym}"; then
        ir_ok=0
        failed=1
      fi
    done
    for sym in "${STACK_FREE_SYMS[@]}"; do
      if ! check_llvm_no_alloca "${ir_out}" "${sym}"; then
        ir_ok=0
        failed=1
      fi
    done
    if ! check_release_no_test_hooks clang; then
      ir_ok=0
      failed=1
    fi
    if [ "${ir_ok}" -eq 1 ]; then
      checked_lanes=$((checked_lanes + 1))
      checked_llvm_ir=1
    fi
  fi
done

if [ "${checked_compilers}" -eq 0 ]; then
  printf 'FAIL: neither gcc nor clang is installed on PATH\n' >&2
  exit 1
fi

if [ "${ALLOW_SINGLE_COMPILER}" -eq 0 ]; then
  if [ "${checked_gcc}" -ne 1 ] || [ "${checked_clang}" -ne 1 ] || [ "${checked_llvm_ir}" -ne 1 ]; then
    printf 'FAIL: multi-compiler CT gate requires all 3 lanes (gcc=%d, clang=%d, llvm_ir=%d)\n' \
      "${checked_gcc}" "${checked_clang}" "${checked_llvm_ir}" >&2
    exit 1
  fi
fi

if [ "${failed}" -ne 0 ]; then
  exit 1
fi

printf 'OK: CT assembly and LLVM-IR gate passed (%d compiler(s), %d lane(s) checked) for %s\n' \
  "${checked_compilers}" "${checked_lanes}" "${SOURCE_PATH}"
