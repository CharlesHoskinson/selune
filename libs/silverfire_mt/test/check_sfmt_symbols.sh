#!/usr/bin/env bash
# Automated SFC-031 symbol-scan gate for libs/silverfire_mt/csrc/sfmt_pool.c.
# Compiles sfmt_pool.c to an object file and verifies via BOTH `nm -u` and
# `objdump -dr` that ZERO references to numeric-PID `kill`, `killpg`, `waitpid`,
# `posix_spawn*`, `pidfd_spawn`, `fork`, `vfork`, or `pthread_create` exist,
# while positively confirming required `syscall`, `waitid`, and `ioctl` symbols.
#
# Pass `--neg-control` to additionally verify that a seeded C snippet calling
# `kill()` / `waitpid()` is reliably caught and rejected by the exact same scanner.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
POOL_C="${SCRIPT_DIR}/../csrc/sfmt_pool.c"
CC_BIN="${CC:-gcc}"
RUN_NEG_CONTROL=0

for arg in "$@"; do
  case "${arg}" in
    --neg-control) RUN_NEG_CONTROL=1 ;;
    *)
      echo "[sfmt-sym-scan] unknown argument: ${arg}" >&2
      exit 2
      ;;
  esac
done

FORBIDDEN_RE='(^|[^[:alnum:]_])(kill|killpg|waitpid|posix_spawn|posix_spawnp|posix_spawn_file_actions_init|posix_spawnattr_init|pidfd_spawn|pidfd_spawnp|fork|vfork|pthread_create)([^[:alnum:]_]|$)'

WORK_DIR="/mnt/ai-scratch/sfmt-sym-scan-$$"
if [[ ! -d /mnt/ai-scratch ]]; then
  WORK_DIR="/tmp/sfmt-sym-scan-$$"
fi
mkdir -p "${WORK_DIR}"
cleanup() {
  rm -rf "${WORK_DIR:?}"
}
trap cleanup EXIT

scan_object() {
  local obj_path="$1"
  local label="$2"
  local nm_out obj_out
  nm_out="$(nm -u "${obj_path}")"
  obj_out="$(objdump -dr "${obj_path}")"

  local nm_hits obj_hits
  nm_hits="$(printf '%s\n' "${nm_out}" | grep -E "${FORBIDDEN_RE}" || true)"
  obj_hits="$(printf '%s\n' "${obj_out}" | grep -E 'R_.*' | grep -E "${FORBIDDEN_RE}" || true)"

  if [[ -n "${nm_hits}" || -n "${obj_hits}" ]]; then
    echo "[sfmt-sym-scan] REJECT ${label}: forbidden numeric-PID/spawn symbols found:" >&2
    [[ -n "${nm_hits}" ]] && printf '  [nm -u]\n%s\n' "${nm_hits}" >&2
    [[ -n "${obj_hits}" ]] && printf '  [objdump -dr]\n%s\n' "${obj_hits}" >&2
    return 1
  fi
  return 0
}

OBJ_POOL="${WORK_DIR}/sfmt_pool.o"
"${CC_BIN}" -std=c11 -O2 -Wall -Wextra -Werror -c "${POOL_C}" -o "${OBJ_POOL}"

# Positive anti-vacuity check: ensure sfmt_pool.o actually links expected pidfd/waitid/ioctl syscalls.
NM_UNDEF="$(nm -u "${OBJ_POOL}")"
for req_sym in syscall waitid ioctl; do
  if ! printf '%s\n' "${NM_UNDEF}" | grep -Eq "(^|[^[:alnum:]_])${req_sym}([^[:alnum:]_]|$)"; then
    echo "[sfmt-sym-scan] FAIL: expected symbol '${req_sym}' missing from sfmt_pool.o" >&2
    exit 1
  fi
done

scan_object "${OBJ_POOL}" "sfmt_pool.o"
UNDEF_COUNT="$(printf '%s\n' "${NM_UNDEF}" | grep -c ' U ' || true)"
echo "[sfmt-sym-scan] PASS sfmt_pool.o (${CC_BIN}, undef_syms=${UNDEF_COUNT}, forbidden=0, required={syscall,waitid,ioctl} present)"

if [[ "${RUN_NEG_CONTROL}" -eq 1 ]]; then
  NEG_C="${WORK_DIR}/neg_kill_waitpid.c"
  NEG_O="${WORK_DIR}/neg_kill_waitpid.o"
  cat <<'EOF' > "${NEG_C}"
#define _POSIX_C_SOURCE 200809L
#include <signal.h>
#include <sys/wait.h>
int neg_probe(pid_t p) {
  int st = 0;
  (void)kill(p, SIGKILL);
  return (int)waitpid(p, &st, 0);
}
EOF
  "${CC_BIN}" -std=c11 -O2 -c "${NEG_C}" -o "${NEG_O}"
  if scan_object "${NEG_O}" "neg_kill_waitpid.o" 2>/dev/null; then
    echo "[sfmt-sym-scan] FAIL: negative control with kill()+waitpid() was NOT caught!" >&2
    exit 1
  fi
  echo "[sfmt-sym-scan] NEGATIVE_CONTROL_PASS (seeded kill()+waitpid() object reliably rejected)"
fi
