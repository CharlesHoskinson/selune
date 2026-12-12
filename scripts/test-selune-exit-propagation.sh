#!/usr/bin/env bash
# Selûne CLI Exit-Status Propagation Regression Suite (Zero Python)
# Verifies that `bin/selune test` (single-lib, aggregate, --all-targets, --fail-fast)
# and `bin/selune prove` (single, multi-target, --jobs/--timeout) strictly propagate
# nonzero child exit statuses and never silently mask failures.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
SELUNE_SRC="${1:-${REPO_ROOT}/bin/selune}"

if [ ! -f "$SELUNE_SRC" ]; then
  echo "ERROR: bin/selune not found at $SELUNE_SRC" >&2
  exit 1
fi

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/selune-exit-prop.XXXXXX")"
trap 'rm -rf "${TMP_ROOT:?}"' EXIT

# Create an isolated minimal repository fixture containing a verbatim copy of bin/selune.
FIXTURE_REPO="${TMP_ROOT}/repo"
FAKE_MOON_HOME="${TMP_ROOT}/moon-home"
# Isolated HOME: bin/selune prepends $HOME/.local/bin and $HOME/.elan/bin to
# PATH, which would shadow the stub moon below with the host's real moon.
FAKE_HOME="${TMP_ROOT}/fake-home"
mkdir -p \
  "${FAKE_HOME}" \
  "${FIXTURE_REPO}/bin" \
  "${FIXTURE_REPO}/libs/lib_a" \
  "${FIXTURE_REPO}/libs/lib_b" \
  "${FIXTURE_REPO}/proofs/p1" \
  "${FIXTURE_REPO}/proofs/p2" \
  "${FAKE_MOON_HOME}/bin" \
  "${FAKE_MOON_HOME}/share/why3" \
  "${FAKE_MOON_HOME}/lib/why3"

cp "$SELUNE_SRC" "${FIXTURE_REPO}/bin/selune"
chmod +x "${FIXTURE_REPO}/bin/selune"

printf 'name = "fixture/lib_a"\nversion = "0.1.0"\n' >"${FIXTURE_REPO}/libs/lib_a/moon.mod"
printf 'pkgtype(kind: "library")\n' >"${FIXTURE_REPO}/libs/lib_a/moon.pkg"
printf 'name = "fixture/lib_b"\nversion = "0.1.0"\n' >"${FIXTURE_REPO}/libs/lib_b/moon.mod"
printf 'pkgtype(kind: "library")\n' >"${FIXTURE_REPO}/libs/lib_b/moon.pkg"
printf 'name = "fixture/p1"\nversion = "0.1.0"\n' >"${FIXTURE_REPO}/proofs/p1/moon.mod"
printf 'proof_enabled = true\n' >"${FIXTURE_REPO}/proofs/p1/moon.pkg"
printf 'name = "fixture/p2"\nversion = "0.1.0"\n' >"${FIXTURE_REPO}/proofs/p2/moon.mod"
printf 'proof_enabled = true\n' >"${FIXTURE_REPO}/proofs/p2/moon.pkg"

# Stub z3 so prove tests work even on hosts without real solvers installed.
cat >"${FAKE_MOON_HOME}/bin/z3" <<'EOF'
#!/usr/bin/env bash
echo "Z3 version 5.3.3 - 64 bit"
EOF
chmod +x "${FAKE_MOON_HOME}/bin/z3"

# Stub moon binary controlled via environment variables:
#   STUB_FAIL_LIB     (basename of cwd to fail, or "ALL")
#   STUB_FAIL_TARGET  (target name to fail: native|wasm-gc|js|ANY)
#   STUB_FAIL_RC      (exit code on failure, default 23)
#   STUB_LOG_FILE     (optional path to record argv and why3.conf snapshot)
cat >"${FAKE_MOON_HOME}/bin/moon" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
sub="${1:-}"
shift || true
if [ "$sub" = "version" ]; then
  echo "moon 0.1.20261126 (stub)"
  exit 0
fi

cwd_name="$(basename "$PWD")"
target="native"
why3_cfg=""
args_copy=("$@")
i=0
while [ "$i" -lt "${#args_copy[@]}" ]; do
  case "${args_copy[$i]}" in
    --target)
      if [ $((i + 1)) -lt "${#args_copy[@]}" ]; then
        target="${args_copy[$((i + 1))]}"
      fi
      ;;
    --target=*)
      target="${args_copy[$i]#--target=}"
      ;;
    --why3-config)
      if [ $((i + 1)) -lt "${#args_copy[@]}" ]; then
        why3_cfg="${args_copy[$((i + 1))]}"
      fi
      ;;
  esac
  i=$((i + 1))
done

if [ -n "${STUB_LOG_FILE:-}" ]; then
  printf 'CALL sub=%s cwd=%s args=%s\n' "$sub" "$cwd_name" "$*" >>"$STUB_LOG_FILE"
  if [ -n "$why3_cfg" ] && [ -f "$why3_cfg" ]; then
    grep -E '^(running_provers_max|timelimit|memlimit) =' "$why3_cfg" >>"$STUB_LOG_FILE" || true
  fi
fi

fail_lib="${STUB_FAIL_LIB:-}"
fail_target="${STUB_FAIL_TARGET:-ANY}"
fail_rc="${STUB_FAIL_RC:-23}"

lib_match=0
if [ "$fail_lib" = "ALL" ] || [ "$fail_lib" = "$cwd_name" ]; then
  lib_match=1
fi

target_match=0
if [ "$fail_target" = "ANY" ] || [ "$fail_target" = "$target" ]; then
  target_match=1
fi

if [ "$lib_match" -eq 1 ] && [ "$target_match" -eq 1 ]; then
  echo "stub moon ${sub} failed in ${cwd_name} (target=${target}, rc=${fail_rc})" >&2
  exit "$fail_rc"
fi
echo "stub moon ${sub} passed in ${cwd_name} (target=${target})"
exit 0
EOF
chmod +x "${FAKE_MOON_HOME}/bin/moon"

PASS=0
FAIL=0

run_case() {
  local id="$1"
  local desc="$2"
  local want_mode="$3"   # exact:<N> or nonzero
  local want_substr="$4"
  local env_fail_lib="$5"
  local env_fail_target="$6"
  local env_fail_rc="$7"
  shift 7

  local out="" rc=0
  set +e
  out="$(
    HOME="$FAKE_HOME" \
    MOON_HOME="$FAKE_MOON_HOME" \
    SELUNE_NO_SCOPE=1 \
    STUB_FAIL_LIB="$env_fail_lib" \
    STUB_FAIL_TARGET="$env_fail_target" \
    STUB_FAIL_RC="$env_fail_rc" \
    PATH="${FAKE_MOON_HOME}/bin:/usr/bin:/bin" \
    bash "${FIXTURE_REPO}/bin/selune" "$@" 2>&1
  )"
  rc=$?
  set -e

  local ok=1
  case "$want_mode" in
    exact:*)
      local want_rc="${want_mode#exact:}"
      [ "$rc" -eq "$want_rc" ] || ok=0
      ;;
    nonzero)
      [ "$rc" -ne 0 ] || ok=0
      ;;
    *)
      ok=0
      ;;
  esac
  if [ -n "$want_substr" ]; then
    case "$out" in
      *"$want_substr"*) ;;
      *) ok=0 ;;
    esac
  fi

  if [ "$ok" -eq 1 ]; then
    PASS=$((PASS + 1))
    printf '[PASS] case %02d: %s (rc=%d)\n' "$id" "$desc" "$rc"
  else
    FAIL=$((FAIL + 1))
    printf '[FAIL] case %02d: %s (rc=%d, want=%s, want_substr=%q)\n%s\n' \
      "$id" "$desc" "$rc" "$want_mode" "$want_substr" "$out" >&2
  fi
}

# 1. Single-lib failing child propagates exact exit code 23
run_case 1 "Single-lib selune test propagates exit 23" "exact:23" "native(rc=23)" \
  "lib_a" "native" 23 test lib_a

# 2. Aggregate selune test catches single failing lib alongside passing lib
run_case 2 "Aggregate selune test catches lib_a failure (no silent masking)" "nonzero" "1 passed, 1 failed" \
  "lib_a" "native" 23 test

# 3. Aggregate selune test catches all failing libs
run_case 3 "Aggregate selune test catches all libs failing with rc=23" "nonzero" "0 passed, 2 failed" \
  "ALL" "native" 23 test

# 4. Aggregate --all-targets: native fails (23) while wasm-gc & js pass -> MUST FAIL
run_case 4 "Aggregate --all-targets catches native failure even when wasm-gc/js pass" "nonzero" "native(rc=23)" \
  "lib_a" "native" 23 test --all-targets

# 5. Aggregate --all-targets: wasm-gc fails (23) while native & js pass -> MUST FAIL
run_case 5 "Aggregate --all-targets catches wasm-gc failure even when js passes" "nonzero" "wasm-gc(rc=23)" \
  "lib_a" "wasm-gc" 23 test --all-targets

# 6. Aggregate --all-targets: js fails (23) while native & wasm-gc pass -> MUST FAIL
run_case 6 "Aggregate --all-targets catches js failure" "nonzero" "js(rc=23)" \
  "lib_a" "js" 23 test --all-targets

# 7. Aggregate --fail-fast stops after first failing lib
run_case 7 "Aggregate --fail-fast stops after first failing lib" "nonzero" "0 passed, 1 failed" \
  "ALL" "native" 23 test --fail-fast

# 8. Aggregate selune test passes cleanly when all libs pass
run_case 8 "Aggregate selune test exits 0 when all libs pass" "exact:0" "2 passed, 0 failed" \
  "" "ANY" 23 test

# 9. Multi-target selune prove propagates exit 23 and names failed target
run_case 9 "Multi-target selune prove propagates exit 23 without masking" "exact:23" "proofs/p1(rc=23)" \
  "p1" "ANY" 23 prove proofs/p1 proofs/p2

# 10. selune prove --jobs 4 --timeout 12 forwards -j 4 and custom why3.conf settings
PROVE_LOG="${TMP_ROOT}/prove-argv.log"
set +e
PROVE_OUT="$(
  HOME="$FAKE_HOME" \
  MOON_HOME="$FAKE_MOON_HOME" \
  SELUNE_NO_SCOPE=1 \
  STUB_FAIL_LIB="" \
  STUB_LOG_FILE="$PROVE_LOG" \
  PATH="${FAKE_MOON_HOME}/bin:/usr/bin:/bin" \
  bash "${FIXTURE_REPO}/bin/selune" prove --jobs 4 --timeout 12 --memlimit 2000 proofs/p1 2>&1
)"
PROVE_RC=$?
set -e
if [ "$PROVE_RC" -eq 0 ] \
  && grep -q -- '-j 4' "$PROVE_LOG" \
  && grep -q -- '--why3-config' "$PROVE_LOG" \
  && grep -q '^running_provers_max = 4$' "$PROVE_LOG" \
  && grep -q '^timelimit = 12\.000000$' "$PROVE_LOG" \
  && grep -q '^memlimit = 2000$' "$PROVE_LOG"; then
  PASS=$((PASS + 1))
  printf '[PASS] case 10: selune prove forwards -j 4 and generated why3.conf (timeout=12s, memlimit=2000MiB) (rc=0)\n'
else
  FAIL=$((FAIL + 1))
  printf '[FAIL] case 10: selune prove --jobs/--timeout/--memlimit check failed (rc=%d)\nOUT:\n%s\nLOG:\n%s\n' \
    "$PROVE_RC" "$PROVE_OUT" "$(cat "$PROVE_LOG" 2>/dev/null || true)" >&2
fi

TOTAL=$((PASS + FAIL))
printf 'EXIT_PROPAGATION_SUITE_SUMMARY: passed=%d failed=%d total=%d\n' "$PASS" "$FAIL" "$TOTAL"
if [ "$FAIL" -ne 0 ] || [ "$TOTAL" -ne 10 ]; then
  exit 1
fi
