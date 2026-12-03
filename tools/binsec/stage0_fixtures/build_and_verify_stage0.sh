#!/usr/bin/env bash
# Stage-0 Linked Analyzer Qualification Harness (SFC-024)
#
# Pure bash (zero Python). Compiles all deterministic Stage-0 C/asm fixtures,
# records exact source and ELF SHA-256 digests, and executes BINSEC/Rel 0.11.3
# + Bitwuzla 0.11.0 Stage-0 qualification checks on aarch64 or x86_64.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ARCH="$(uname -m)"
HOST_NAME="$(hostname)"
CC_BIN="clang"
OUT_DIR=""
JSON_OUT=""
TIMEOUT_SEC=5
FORCED_TIMEOUT_SEC=2

while [ "$#" -gt 0 ]; do
  case "$1" in
    --out-dir)
      OUT_DIR="$2"
      shift 2
      ;;
    --json-out)
      JSON_OUT="$2"
      shift 2
      ;;
    --cc)
      CC_BIN="$2"
      shift 2
      ;;
    --timeout)
      TIMEOUT_SEC="$2"
      shift 2
      ;;
    --help|-h)
      echo "Usage: $0 [--out-dir DIR] [--json-out FILE] [--cc clang|gcc] [--timeout SEC]"
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

if [ -z "$OUT_DIR" ]; then
  if [ -d "/mnt/ai-scratch" ] && [ -w "/mnt/ai-scratch" ]; then
    OUT_DIR="/mnt/ai-scratch/selune-stage0-${ARCH}-${CC_BIN}"
  else
    OUT_DIR="/tmp/selune-stage0-${ARCH}-${CC_BIN}"
  fi
fi

export PATH="$HOME/.local/bin:$PATH"

case "$ARCH" in
  aarch64|x86_64) ;;
  *)
    echo "Unsupported host architecture: $ARCH" >&2
    exit 2
    ;;
esac

if ! command -v "$CC_BIN" >/dev/null 2>&1; then
  echo "Missing C compiler: $CC_BIN" >&2
  exit 2
fi
if ! command -v objdump >/dev/null 2>&1; then
  echo "Missing objdump" >&2
  exit 2
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "Missing jq" >&2
  exit 2
fi

BINSEC_BIN="$(command -v binsec 2>/dev/null || true)"
BITWUZLA_BIN="$(command -v bitwuzla 2>/dev/null || true)"

mkdir -p "${OUT_DIR:?}/bin" "${OUT_DIR:?}/ini" "${OUT_DIR:?}/logs"

CFLAGS=(-std=c11 -O2 -Wall -Wextra -Werror -fno-lto -fno-stack-protector -fno-pie -no-pie)
if [ "$ARCH" = "x86_64" ]; then
  CFLAGS+=(-mno-red-zone)
fi

FIXTURES=(
  leak_secret_branch
  leak_secret_load
  leak_secret_div
  leak_unwiped_spill
  leak_missing_dit_restore
  leak_callee_saved_reg
  trap_unmodeled_sysreg
  trap_forced_timeout
  clean_control
)

CC_REAL="$(readlink -f "$(command -v "$CC_BIN")")"
CC_SHA256="$(sha256sum "$CC_REAL" | awk '{print $1}')"
CC_VER="$("$CC_BIN" --version | head -n 1)"

echo "=== Stage-0 Fixture Build ($HOST_NAME / $ARCH / $CC_BIN) ==="
FIXTURE_META_NDJSON="${OUT_DIR:?}/fixtures_meta.ndjson"
: > "$FIXTURE_META_NDJSON"

for name in "${FIXTURES[@]}"; do
  src="${SCRIPT_DIR}/${name}.c"
  elf="${OUT_DIR}/bin/${name}.elf"
  if [ ! -f "$src" ]; then
    echo "Missing fixture source: $src" >&2
    exit 2
  fi
  "$CC_BIN" "${CFLAGS[@]}" -o "$elf" "$src"
  "$elf"
  src_sha="$(sha256sum "$src" | awk '{print $1}')"
  elf_sha="$(sha256sum "$elf" | awk '{print $1}')"
  echo "BUILT|${name}|src=${src_sha}|elf=${elf_sha}"
  jq -nc \
    --arg id "$name" \
    --arg source "tools/binsec/stage0_fixtures/${name}.c" \
    --arg source_sha256 "$src_sha" \
    --arg elf_path "$elf" \
    --arg elf_sha256 "$elf_sha" \
    --arg arch "$ARCH" \
    --arg compiler "$CC_BIN" \
    '{id:$id, source:$source, source_sha256:$source_sha256, elf_path:$elf_path, elf_sha256:$elf_sha256, arch:$arch, compiler:$compiler, smoke_exec_ok:true}' \
    >> "$FIXTURE_META_NDJSON"
done

if [ -z "$BINSEC_BIN" ] || [ -z "$BITWUZLA_BIN" ]; then
  echo "FAIL-CLOSED: missing required analyzer tools (binsec='${BINSEC_BIN:-MISSING}', bitwuzla='${BITWUZLA_BIN:-MISSING}')" >&2
  if [ -n "$JSON_OUT" ]; then
    jq -n \
      --arg host "$HOST_NAME" \
      --arg arch "$ARCH" \
      --arg measured_at_utc "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
      --arg compiler "$CC_BIN" \
      --arg compiler_version "$CC_VER" \
      --arg compiler_sha256 "$CC_SHA256" \
      --arg binsec_status "${BINSEC_BIN:-missing}" \
      --arg bitwuzla_status "${BITWUZLA_BIN:-missing}" \
      --slurpfile fixtures "$FIXTURE_META_NDJSON" \
      '{
        schema: "silverfire.binsec.stage0-run.v1",
        requirement: "SFC-024",
        host: $host,
        arch: $arch,
        measured_at_utc: $measured_at_utc,
        compiler: {name: $compiler, version: $compiler_version, sha256: $compiler_sha256},
        status: "missing_tool",
        stage0_qualified: false,
        binsec: $binsec_status,
        bitwuzla: $bitwuzla_status,
        fixtures: $fixtures,
        checks: []
      }' > "$JSON_OUT"
  fi
  exit 1
fi

BINSEC_REAL="$(readlink -f "$BINSEC_BIN")"
BINSEC_SHA256="$(sha256sum "$BINSEC_REAL" | awk '{print $1}')"
BINSEC_VER="$("$BINSEC_BIN" -version 2>&1 | head -n 1)"

BITWUZLA_REAL="$(readlink -f "$BITWUZLA_BIN")"
BITWUZLA_SHA256="$(sha256sum "$BITWUZLA_REAL" | awk '{print $1}')"
BITWUZLA_VER="$("$BITWUZLA_BIN" --version 2>&1 | head -n 1)"

echo "=== Stage-0 Analyzer Info ==="
echo "BINSEC:   $BINSEC_VER ($BINSEC_SHA256)"
echo "BITWUZLA: $BITWUZLA_VER ($BITWUZLA_SHA256)"

hex_add4() {
  printf "0x%x" $(( $1 + 4 ))
}

# Build architecture-specific BINSEC scripts
CT_INI="${OUT_DIR}/ini/ct.ini"
ERASURE_INI="${OUT_DIR}/ini/erasure.ini"
CALLEE_INI="${OUT_DIR}/ini/callee_reg.ini"
CLEAN_ALL_INI="${OUT_DIR}/ini/clean_all.ini"

if [ "$ARCH" = "aarch64" ]; then
  cat > "$CT_INI" <<'EOF'
starting from <stage0_target>
with concrete stack pointer
x0 := secret as secret_in
x1 := nondet as pub_in
x2 := 0x0000000000600000<64>
x19 := 0x0000000011223344<64>
x30 := 0x000000000000dead<64>
halt at 0x000000000000dead
explore all
EOF

  cat > "$ERASURE_INI" <<'EOF'
starting from <stage0_target>
with concrete stack pointer
x0 := secret as secret_in
x1 := nondet as pub_in
x2 := 0x0000000000600000<64>
x19 := 0x0000000011223344<64>
x30 := 0x000000000000dead<64>
check secret erasure over <stage0_target>
halt at 0x000000000000dead
explore all
EOF

  cat > "$CALLEE_INI" <<'EOF'
starting from <stage0_target>
with concrete stack pointer
x0 := secret as secret_in
x1 := nondet as pub_in
x2 := 0x0000000000600000<64>
x19 := 0x0000000011223344<64>
x30 := 0x000000000000dead<64>
at 0x000000000000dead assert x19 = 0x0000000011223344<64>
halt at 0x000000000000dead
explore all
EOF

  cat > "$CLEAN_ALL_INI" <<'EOF'
starting from <stage0_target>
with concrete stack pointer
x0 := secret as secret_in
x1 := nondet as pub_in
x2 := 0x0000000000600000<64>
x19 := 0x0000000011223344<64>
x30 := 0x000000000000dead<64>
check secret erasure over <stage0_target>
at 0x000000000000dead assert x19 = 0x0000000011223344<64>
halt at 0x000000000000dead
explore all
EOF
else
  cat > "$CT_INI" <<'EOF'
starting from <stage0_target>
with concrete stack pointer
rdi := secret as secret_in
rsi := nondet as pub_in
rdx := 0x0000000000600000<64>
rbx := 0x0000000011223344<64>
@[rsp, 8] := 0x000000000000dead<64>
halt at 0x000000000000dead
explore all
EOF

  cat > "$ERASURE_INI" <<'EOF'
starting from <stage0_target>
with concrete stack pointer
rdi := secret as secret_in
rsi := nondet as pub_in
rdx := 0x0000000000600000<64>
rbx := 0x0000000011223344<64>
@[rsp, 8] := 0x000000000000dead<64>
check secret erasure over <stage0_target>
halt at 0x000000000000dead
explore all
EOF

  cat > "$CALLEE_INI" <<'EOF'
starting from <stage0_target>
with concrete stack pointer
rdi := secret as secret_in
rsi := nondet as pub_in
rdx := 0x0000000000600000<64>
rbx := 0x0000000011223344<64>
@[rsp, 8] := 0x000000000000dead<64>
at 0x000000000000dead assert rbx = 0x0000000011223344<64>
halt at 0x000000000000dead
explore all
EOF

  cat > "$CLEAN_ALL_INI" <<'EOF'
starting from <stage0_target>
with concrete stack pointer
rdi := secret as secret_in
rsi := nondet as pub_in
rdx := 0x0000000000600000<64>
rbx := 0x0000000011223344<64>
@[rsp, 8] := 0x000000000000dead<64>
check secret erasure over <stage0_target>
at 0x000000000000dead assert rbx = 0x0000000011223344<64>
halt at 0x000000000000dead
explore all
EOF
fi

CHECKS_NDJSON="${OUT_DIR:?}/checks.ndjson"
: > "$CHECKS_NDJSON"
PASS_COUNT=0
FAIL_COUNT=0

extract_metric() {
  local log_file="$1"
  local label="$2"
  local val
  val="$(awk -v pat="$label" '$0 ~ pat {print $NF; exit}' "$log_file" || true)"
  if [ -z "$val" ]; then
    echo "0"
  else
    echo "$val"
  fi
}

extract_status() {
  local log_file="$1"
  local st
  st="$(awk '/\[checkct:result\] Program status is :/ {print $6; exit}' "$log_file" || true)"
  if [ -z "$st" ]; then
    echo "error"
  else
    echo "$st"
  fi
}

run_binsec_case() {
  local check_id="$1"
  local fixture_id="$2"
  local ini_file="$3"
  local timeout_s="$4"
  local depth_lim="$5"
  local expected_kind="$6"
  local elf="${OUT_DIR}/bin/${fixture_id}.elf"
  local log_file="${OUT_DIR}/logs/${check_id}.log"

  "$BINSEC_BIN" -sse -checkct \
    -checkct-features control-flow,memory-access,dividend,divisor \
    -smt-solver bitwuzla:smtlib \
    -sse-timeout "$timeout_s" \
    -sse-depth "$depth_lim" \
    -sse-script "$ini_file" \
    "$elf" > "$log_file" 2>&1 || true

  local status discontinued pending failed_asserts total_paths log_sha detail
  status="$(extract_status "$log_file")"
  discontinued="$(extract_metric "$log_file" "discontinued paths")"
  pending="$(extract_metric "$log_file" "pending paths")"
  failed_asserts="$(extract_metric "$log_file" "failed assertions")"
  total_paths="$(extract_metric "$log_file" "total paths")"
  log_sha="$(sha256sum "$log_file" | awk '{print $1}')"
  detail=""

  local passed="false"
  case "$expected_kind" in
    leak_branch)
      if [ "$status" = "insecure" ] && [ "$discontinued" -eq 0 ] && grep -q "control flow leak" "$log_file"; then
        passed="true"
        detail="$(grep -m 1 "control flow leak" "$log_file")"
      fi
      ;;
    leak_load)
      if [ "$status" = "insecure" ] && [ "$discontinued" -eq 0 ] && grep -q "memory access leak" "$log_file"; then
        passed="true"
        detail="$(grep -m 1 "memory access leak" "$log_file")"
      fi
      ;;
    leak_div)
      if [ "$status" = "insecure" ] && [ "$discontinued" -eq 0 ] && grep -q "divisor leak" "$log_file"; then
        passed="true"
        detail="$(grep -m 1 "divisor leak" "$log_file")"
      fi
      ;;
    leak_erasure)
      if [ "$status" = "insecure" ] && [ "$discontinued" -eq 0 ] && grep -q "0 / 1 secret erasure checks pass" "$log_file"; then
        passed="true"
        detail="$(grep -m 1 "Secret-erasure check failure\|0 / 1 secret erasure" "$log_file")"
      fi
      ;;
    leak_assert)
      if [ "$discontinued" -eq 0 ] && [ "$pending" -eq 0 ] && [ "$failed_asserts" -ge 1 ]; then
        passed="true"
        detail="$(grep -m 1 "Assertion failed\|failed assertions" "$log_file")"
      fi
      ;;
    trap_uninterpreted)
      if [ "$status" = "unknown" ] && [ "$discontinued" -ge 1 ] && grep -q "uninterpreted" "$log_file"; then
        passed="true"
        detail="$(grep -m 1 "uninterpreted" "$log_file")"
      fi
      ;;
    trap_unknown_sysreg_arm64)
      if [ "$status" = "unknown" ] && [ "$discontinued" -ge 1 ] && grep -q "d5 3f ff e0" "$log_file"; then
        passed="true"
        detail="$(grep -m 1 "d5 3f ff e0" "$log_file")"
      fi
      ;;
    trap_timeout)
      if [ "$status" = "unknown" ] && [ "$pending" -ge 1 ] && grep -qi "timeout" "$log_file"; then
        passed="true"
        detail="$(grep -m 1 -i "timeout" "$log_file")"
      fi
      ;;
    clean_erasure_and_assert)
      if [ "$status" = "secure" ] && [ "$discontinued" -eq 0 ] && [ "$pending" -eq 0 ] && [ "$failed_asserts" -eq 0 ] && grep -q "1 / 1 secret erasure checks pass" "$log_file"; then
        passed="true"
        detail="secure; 1/1 secret erasure; 0 failed assertions; 0 discontinued; 0 pending"
      fi
      ;;
    clean_dit_assert)
      if [ "$status" = "secure" ] && [ "$discontinued" -eq 0 ] && [ "$pending" -eq 0 ] && [ "$failed_asserts" -eq 0 ]; then
        passed="true"
        detail="secure; 0 failed DIT restore assertions; 0 discontinued; 0 pending"
      fi
      ;;
    *)
      echo "Unknown expected_kind: $expected_kind" >&2
      exit 2
      ;;
  esac

  if [ "$passed" = "true" ]; then
    PASS_COUNT=$((PASS_COUNT + 1))
    echo "PASS|${check_id}|status=${status}|paths=${total_paths}|discont=${discontinued}|pending=${pending}|failed_assert=${failed_asserts}"
  else
    FAIL_COUNT=$((FAIL_COUNT + 1))
    detail="$(tail -n 8 "$log_file" | tr '\n' ' ')"
    echo "FAIL|${check_id}|status=${status}|paths=${total_paths}|discont=${discontinued}|pending=${pending}|failed_assert=${failed_asserts}|detail=${detail}"
  fi

  jq -nc \
    --arg check_id "$check_id" \
    --arg fixture_id "$fixture_id" \
    --arg expected "$expected_kind" \
    --arg binsec_status "$status" \
    --argjson total_paths "$total_paths" \
    --argjson discontinued_paths "$discontinued" \
    --argjson pending_paths "$pending" \
    --argjson failed_assertions "$failed_asserts" \
    --argjson passed "$passed" \
    --arg log_sha256 "$log_sha" \
    --arg detail "$detail" \
    '{
      check_id: $check_id,
      fixture_id: $fixture_id,
      expected: $expected,
      binsec_status: $binsec_status,
      total_paths: $total_paths,
      discontinued_paths: $discontinued_paths,
      pending_paths: $pending_paths,
      failed_assertions: $failed_assertions,
      passed: $passed,
      log_sha256: $log_sha256,
      detail: $detail
    }' >> "$CHECKS_NDJSON"
}

echo "=== Running Stage-0 BINSEC/Rel Qualification Checks ($ARCH / $CC_BIN) ==="
run_binsec_case "s0_leak_secret_branch" "leak_secret_branch" "$CT_INI" "$TIMEOUT_SEC" 10000 "leak_branch"
run_binsec_case "s0_leak_secret_load" "leak_secret_load" "$CT_INI" "$TIMEOUT_SEC" 10000 "leak_load"
run_binsec_case "s0_leak_secret_div" "leak_secret_div" "$CT_INI" "$TIMEOUT_SEC" 10000 "leak_div"
run_binsec_case "s0_leak_unwiped_spill" "leak_unwiped_spill" "$ERASURE_INI" "$TIMEOUT_SEC" 10000 "leak_erasure"
run_binsec_case "s0_leak_callee_saved_reg" "leak_callee_saved_reg" "$CALLEE_INI" "$TIMEOUT_SEC" 10000 "leak_assert"
run_binsec_case "s0_trap_forced_timeout" "trap_forced_timeout" "$CT_INI" "$FORCED_TIMEOUT_SEC" 100000 "trap_timeout"
run_binsec_case "s0_clean_control" "clean_control" "$CLEAN_ALL_INI" "$TIMEOUT_SEC" 10000 "clean_erasure_and_assert"

if [ "$ARCH" = "aarch64" ]; then
  # 1. Raw unmodeled DIT check: proves UNISIM 0.0.14 does NOT silently NOP/havoc mrs DIT
  run_binsec_case "s0_arm64_raw_dit_unmodeled_fail_closed" "leak_missing_dit_restore" "$CT_INI" "$TIMEOUT_SEC" 10000 "trap_uninterpreted"

  # 2. PC-bound architectural DIT + ISB model on leak_missing_dit_restore: catches missing restore on error path
  DIT_LEAK_ELF="${OUT_DIR}/bin/leak_missing_dit_restore.elf"
  DIT_LEAK_INI="${OUT_DIR}/ini/arm64_dit_leak_pc.ini"
  {
    cat <<'EOF'
starting from <stage0_target>
with concrete stack pointer
x0 := secret as secret_in
x1 := nondet as pub_in
x2 := 0x0000000000600000<64>
x30 := 0x000000000000dead<64>
dit_init<1> := nondet
pstate_dit<64> := (0<39> :: dit_init :: 0<24>)
dit_entry<64> := pstate_dit
EOF
    objdump -d "$DIT_LEAK_ELF" | awk '/<stage0_target>:/,/^$/' | while IFS= read -r line; do
      if echo "$line" | grep -qE 'mrs[[:space:]]+x[0-9]+,[[:space:]]*(dit|s3_3_c4_c2_5)'; then
        pc="0x$(echo "$line" | awk '{gsub(/:/,"",$1); print $1}')"
        reg="$(echo "$line" | awk '{gsub(/,/,"",$4); print $4}')"
        printf "replace %s by\n  %s := pstate_dit\n  jump at %s\nend\n" "$pc" "$reg" "$(hex_add4 "$pc")"
      elif echo "$line" | grep -qE 'msr[[:space:]]+(dit|s3_3_c4_c2_5),[[:space:]]*x[0-9]+'; then
        pc="0x$(echo "$line" | awk '{gsub(/:/,"",$1); print $1}')"
        reg="$(echo "$line" | awk '{print $5}')"
        printf "replace %s by\n  pstate_dit := %s & 0x0000000001000000<64>\n  jump at %s\nend\n" "$pc" "$reg" "$(hex_add4 "$pc")"
      elif echo "$line" | grep -qE '[[:space:]]isb($|[[:space:]])'; then
        pc="0x$(echo "$line" | awk '{gsub(/:/,"",$1); print $1}')"
        printf "replace %s by\n  jump at %s\nend\n" "$pc" "$(hex_add4 "$pc")"
      fi
    done
    cat <<'EOF'
at 0x000000000000dead assert pstate_dit = dit_entry
halt at 0x000000000000dead
explore all
EOF
  } > "$DIT_LEAK_INI"
  run_binsec_case "s0_arm64_leak_missing_dit_restore_pc_model" "leak_missing_dit_restore" "$DIT_LEAK_INI" "$TIMEOUT_SEC" 10000 "leak_assert"

  # 3. Positive ARM64 DIT control on stage0_dit_probe with PC-bound DIT + ISB model
  TRAP_ELF="${OUT_DIR}/bin/trap_unmodeled_sysreg.elf"
  DIT_CLEAN_INI="${OUT_DIR}/ini/arm64_dit_clean_probe.ini"
  {
    cat <<'EOF'
starting from <stage0_dit_probe>
with concrete stack pointer
x0 := secret as secret_in
x1 := nondet as pub_in
x2 := 0x0000000000600000<64>
x30 := 0x000000000000dead<64>
dit_init<1> := nondet
pstate_dit<64> := (0<39> :: dit_init :: 0<24>)
dit_entry<64> := pstate_dit
EOF
    objdump -d "$TRAP_ELF" | awk '/<stage0_dit_probe>:/,/^$/' | while IFS= read -r line; do
      if echo "$line" | grep -qE 'mrs[[:space:]]+x[0-9]+,[[:space:]]*(dit|s3_3_c4_c2_5)'; then
        pc="0x$(echo "$line" | awk '{gsub(/:/,"",$1); print $1}')"
        reg="$(echo "$line" | awk '{gsub(/,/,"",$4); print $4}')"
        printf "replace %s by\n  %s := pstate_dit\n  jump at %s\nend\n" "$pc" "$reg" "$(hex_add4 "$pc")"
      elif echo "$line" | grep -qE 'msr[[:space:]]+(dit|s3_3_c4_c2_5),[[:space:]]*x[0-9]+'; then
        pc="0x$(echo "$line" | awk '{gsub(/:/,"",$1); print $1}')"
        reg="$(echo "$line" | awk '{print $5}')"
        printf "replace %s by\n  pstate_dit := %s & 0x0000000001000000<64>\n  jump at %s\nend\n" "$pc" "$reg" "$(hex_add4 "$pc")"
      elif echo "$line" | grep -qE '[[:space:]]isb($|[[:space:]])'; then
        pc="0x$(echo "$line" | awk '{gsub(/:/,"",$1); print $1}')"
        printf "replace %s by\n  jump at %s\nend\n" "$pc" "$(hex_add4 "$pc")"
      fi
    done
    cat <<'EOF'
at 0x000000000000dead assert pstate_dit = dit_entry
halt at 0x000000000000dead
explore all
EOF
  } > "$DIT_CLEAN_INI"
  run_binsec_case "s0_arm64_clean_dit_roundtrip_pc_model" "trap_unmodeled_sysreg" "$DIT_CLEAN_INI" "$TIMEOUT_SEC" 10000 "clean_dit_assert"

  # 4. Unknown ARM64 system register trap (s3_7_c15_c15_7 = 0xd53fffe0) WITH DIT+ISB PCs modeled
  UNKNOWN_SYSREG_INI="${OUT_DIR}/ini/arm64_unknown_sysreg_trap.ini"
  {
    cat <<'EOF'
starting from <stage0_target>
with concrete stack pointer
x0 := secret as secret_in
x1 := nondet as pub_in
x2 := 0x0000000000600000<64>
x30 := 0x000000000000dead<64>
pstate_dit<64> := 0x0000000001000000<64>
EOF
    objdump -d "$TRAP_ELF" | awk '/<stage0_trap_unknown_sysreg>:/,/^$/' | while IFS= read -r line; do
      if echo "$line" | grep -qE 'mrs[[:space:]]+x[0-9]+,[[:space:]]*(dit|s3_3_c4_c2_5)'; then
        pc="0x$(echo "$line" | awk '{gsub(/:/,"",$1); print $1}')"
        reg="$(echo "$line" | awk '{gsub(/,/,"",$4); print $4}')"
        printf "replace %s by\n  %s := pstate_dit\n  jump at %s\nend\n" "$pc" "$reg" "$(hex_add4 "$pc")"
      elif echo "$line" | grep -qE 'msr[[:space:]]+(dit|s3_3_c4_c2_5),[[:space:]]*x[0-9]+'; then
        pc="0x$(echo "$line" | awk '{gsub(/:/,"",$1); print $1}')"
        reg="$(echo "$line" | awk '{print $5}')"
        printf "replace %s by\n  pstate_dit := %s & 0x0000000001000000<64>\n  jump at %s\nend\n" "$pc" "$reg" "$(hex_add4 "$pc")"
      elif echo "$line" | grep -qE '[[:space:]]isb($|[[:space:]])'; then
        pc="0x$(echo "$line" | awk '{gsub(/:/,"",$1); print $1}')"
        printf "replace %s by\n  jump at %s\nend\n" "$pc" "$(hex_add4 "$pc")"
      fi
    done
    cat <<'EOF'
halt at 0x000000000000dead
explore all
EOF
  } > "$UNKNOWN_SYSREG_INI"
  run_binsec_case "s0_arm64_trap_unknown_sysreg_s3_7_c15_c15_7" "trap_unmodeled_sysreg" "$UNKNOWN_SYSREG_INI" "$TIMEOUT_SEC" 10000 "trap_unknown_sysreg_arm64"
else
  # x86_64 unmodeled system instruction trap (rdmsr/wrmsr/ud2)
  run_binsec_case "s0_x86_64_trap_unmodeled_sysreg_rdmsr" "trap_unmodeled_sysreg" "$CT_INI" "$TIMEOUT_SEC" 10000 "trap_uninterpreted"
fi

STAGE0_QUALIFIED="false"
OVERALL_STATUS="failed"
if [ "$FAIL_COUNT" -eq 0 ] && [ "$PASS_COUNT" -gt 0 ]; then
  STAGE0_QUALIFIED="true"
  OVERALL_STATUS="qualified"
fi

echo "=== Stage-0 Summary ($HOST_NAME / $ARCH / $CC_BIN): pass=$PASS_COUNT fail=$FAIL_COUNT status=$OVERALL_STATUS ==="

if [ -n "$JSON_OUT" ]; then
  jq -n \
    --arg host "$HOST_NAME" \
    --arg arch "$ARCH" \
    --arg measured_at_utc "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    --arg compiler "$CC_BIN" \
    --arg compiler_version "$CC_VER" \
    --arg compiler_sha256 "$CC_SHA256" \
    --arg binsec_version "$BINSEC_VER" \
    --arg binsec_sha256 "$BINSEC_SHA256" \
    --arg bitwuzla_version "$BITWUZLA_VER" \
    --arg bitwuzla_sha256 "$BITWUZLA_SHA256" \
    --arg status "$OVERALL_STATUS" \
    --argjson stage0_qualified "$STAGE0_QUALIFIED" \
    --argjson pass_count "$PASS_COUNT" \
    --argjson fail_count "$FAIL_COUNT" \
    --slurpfile fixtures "$FIXTURE_META_NDJSON" \
    --slurpfile checks "$CHECKS_NDJSON" \
    '{
      schema: "silverfire.binsec.stage0-run.v1",
      requirement: "SFC-024",
      host: $host,
      arch: $arch,
      measured_at_utc: $measured_at_utc,
      compiler: {name: $compiler, version: $compiler_version, sha256: $compiler_sha256},
      analyzer: {
        binsec_version: $binsec_version,
        binsec_sha256: $binsec_sha256,
        bitwuzla_version: $bitwuzla_version,
        bitwuzla_sha256: $bitwuzla_sha256,
        smt_solver_flag: "bitwuzla:smtlib"
      },
      status: $status,
      stage0_qualified: $stage0_qualified,
      pass_count: $pass_count,
      fail_count: $fail_count,
      fixtures: $fixtures,
      checks: $checks
    }' > "$JSON_OUT"
fi

[ "$FAIL_COUNT" -eq 0 ]
