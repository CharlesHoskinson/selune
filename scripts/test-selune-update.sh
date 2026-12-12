#!/usr/bin/env bash
# Fixture suite for selune update candidate|vet|pin|hold|freshness
# (UPD-003..UPD-010) plus scan bindings (UPD-001, UPD-002). One case per
# scenario in openspec/changes/selune-update-program/specs/update-program/spec.md,
# including every refusal. All offline: upstream data comes from fixture JSON,
# the network is never used.
#
# Usage: scripts/test-selune-update.sh [--case upd-001|upd-002|...]
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
UPDATE_SRC="${UPDATE_SRC:-$REPO_ROOT/scripts/selune-update.sh}"
FIXDIR="$REPO_ROOT/scripts/fixtures/selune-update"
command -v jq >/dev/null 2>&1 || { echo "SKIP: jq not found" >&2; exit 0; }
CASE_FILTER="${2:-}"
[ "${1:-}" = "--case" ] || CASE_FILTER=""

T="$(mktemp -d "${TMPDIR:-/tmp}/selune-update.XXXXXX")"
trap 'rm -rf "${T:?}"' EXIT
FAILS=0
check() { # name expected actual
  if [ "$2" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: expected '$2', got '$3'"; FAILS=$((FAILS+1)); fi
}
want_case() { [ -z "$CASE_FILTER" ] || [ "$CASE_FILTER" = "$1" ]; }
rc_of() { local rc=0; "$@" >/dev/null 2>&1 || rc=$?; printf '%s' "$rc"; }

# --- fixture repo (clean git tree) -------------------------------------------
FIX="$T/repo"; mkdir -p "$FIX/scripts" "$FIX/spec"
cp "$UPDATE_SRC" "$FIX/scripts/selune-update.sh"; chmod +x "$FIX/scripts/selune-update.sh"
cp "$FIXDIR/toolchain.lock.fixture" "$FIX/toolchain.lock"
cp "$FIXDIR/upstream-fixture.json" "$T/upstream.json"
cp "$FIXDIR/evidence.txt" "$T/evidence.txt"
printf '{"packages":[]}\n' > "$FIX/spec/lake-manifest.json"
git -C "$FIX" init -q; git -C "$FIX" config user.email test@example.invalid; git -C "$FIX" config user.name test
git -C "$FIX" add -A; git -C "$FIX" commit -qm fixture
UP="$FIX/scripts/selune-update.sh"
CACHE="$T/cache"; mkdir -p "$CACHE"
NOW="2026-12-20"
ARCH_KEY="binary_sha256_$(uname -s | tr '[:upper:]' '[:lower:]')_$(uname -m | sed 's/arm64/aarch64/')"
CAND_SHA="$(sha256sum "$FIXDIR/candidate-src/bin/z3" | awk '{print $1}')"
sed 's/"z3 5.3.3"/"z3 5.5.0"/' "$FIX/toolchain.lock" > "$T/overlay.lock"
printf '\n[z3]\n%s = "%s"\n' "$ARCH_KEY" "$CAND_SHA" >> "$T/overlay.lock"

# Stub PATH tool z3 5.3.3 (the installed tool that must never be replaced).
STUBBIN="$T/stubbin"; mkdir -p "$STUBBIN"
printf '#!/usr/bin/env bash\necho "Z3 version 5.3.3 - 64 bit"\n' > "$STUBBIN/z3"; chmod +x "$STUBBIN/z3"

verdict_of() { jq -r --arg t "$2" '[.tools[]|select(.tool==$t)|.verdict][0] // "absent"' <<<"$1"; }
state_of() { jq -r --arg t "$2" '[.tools[]|select(.tool==$t)|.state][0] // "absent"' <<<"$1"; }

# === UPD-001 / UPD-002 actual scan output (offline stubs) ====================
SCANSTUB="$T/scanstub"; mkdir -p "$SCANSTUB"
cat > "$SCANSTUB/gh" <<'EOS'
#!/usr/bin/env bash
[ "${1:-}" = "auth" ] && exit 0
case "$*" in
  *leanprover/lean4/releases/latest*) echo '{"tag_name":"v4.36.0","published_at":"2026-11-16T00:00:00Z"}' ;;
  *Z3Prover/z3/releases/latest*) echo '{"tag_name":"z3-5.5.0","published_at":"2026-12-05T00:00:00Z"}' ;;
  *cvc5/cvc5/releases/latest*) echo '{"tag_name":"cvc5-1.5.0","published_at":"2026-12-09T00:00:00Z"}' ;;
  *) exit 1 ;;
esac
EOS
cat > "$SCANSTUB/curl" <<'EOS'
#!/usr/bin/env bash
case "$*" in
  *cli.moonbitlang.com/version.json*) echo '{"items":[{"name":"moon","version":"0.1.20261207 (454d7df 2026-12-07)"},{"name":"moonc","version":"v1.0.0-rc2+ca74ebe6d (2026-12-04)"},{"name":"moonrun","version":"moonrun 0.1.20261207 (454d7df 2026-12-07)"}]}' ;;
  *registry.npmjs.org/*quint*) echo '{"dist-tags":{"latest":"0.35.0"},"time":{"created":"2020-01-01T00:00:00Z","modified":"2026-01-01T00:00:00Z","0.35.0":"2025-06-15T00:00:00Z"}}' ;;
  *pypi.org/pypi/graphifyy/json*) echo '{"info":{"version":"0.9.129"},"releases":{"0.9.129":[{"upload_time":"2026-12-10T00:00:00"}]}}' ;;
  *) exit 1 ;;
esac
EOS
chmod +x "$SCANSTUB/gh" "$SCANSTUB/curl"
mkdir -p "$FIX/tools/jenevelle-v5-qa" "$FIX/tools/jenevelle-v4-blender/export"
printf '{"packages":[]}\n' > "$FIX/tools/jenevelle-v5-qa/package-lock.json"
printf '{"packages":[]}\n' > "$FIX/tools/jenevelle-v4-blender/export/package-lock.json"
git -C "$FIX" add -A >/dev/null 2>&1; git -C "$FIX" commit -qm scan-fixtures >/dev/null 2>&1 || true
scan_actual() { PATH="$SCANSTUB:/usr/bin:/bin" bash "$UP" scan --lock "${1:-$FIX/toolchain.lock}" --json --include-unpinned 2>/dev/null; }
if want_case upd-001; then
  before="$(sha256sum "$FIX/toolchain.lock" | awk '{print $1}')"
  JSCAN="$(scan_actual)"; rc_scan=$?
  check "upd-001 actual scan exits 0 offline" 0 "$rc_scan"
  check "upd-001 scan leaves toolchain.lock digest unchanged" "$before" "$(sha256sum "$FIX/toolchain.lock" | awk '{print $1}')"
  check "upd-001 actual scan reports fixture z3 pin" "5.3.3" "$(jq -r '[.tools[]|select(.tool=="z3")|.pinned][0]' <<<"$JSCAN")"
  check "upd-001 actual scan reports z3 behind upstream 5.5.0" behind "$(state_of "$JSCAN" z3)"
  # Sensitivity: a changed lock changes the actual scan state.
  sed 's/"z3 5.3.3"/"z3 5.5.0"/' "$FIX/toolchain.lock" > "$T/lock-changed.lock"
  JCHG="$(scan_actual "$T/lock-changed.lock")"
  check "upd-001 changed lock is detected (z3 becomes current)" current "$(state_of "$JCHG" z3)"
  check "upd-001 scan error (bad argument) is non-zero" 1 "$([ "$(rc_of env PATH="$SCANSTUB:/usr/bin:/bin" bash "$UP" scan --bogus-arg)" -ne 0 ] && echo 1 || echo 0)"
  # R2-03: modification of the installed tool after a scan is detected.
  JINST="$(PATH="$SCANSTUB:$STUBBIN:/usr/bin:/bin" bash "$UP" scan --lock "$FIX/toolchain.lock" --json --include-unpinned 2>/dev/null)"
  check "upd-001 installed tool before modification reports 5.3.3" "5.3.3" "$(jq -r '[.tools[]|select(.tool=="z3")|.installed][0]' <<<"$JINST")"
  printf '#!/usr/bin/env bash\necho "Z3 version 9.9.9 - 64 bit"\n' > "$STUBBIN/z3"; chmod +x "$STUBBIN/z3"
  JINST2="$(PATH="$SCANSTUB:$STUBBIN:/usr/bin:/bin" bash "$UP" scan --lock "$FIX/toolchain.lock" --json --include-unpinned 2>/dev/null)"
  check "upd-001 modified installed tool is detected by rescan" "9.9.9" "$(jq -r '[.tools[]|select(.tool=="z3")|.installed][0]' <<<"$JINST2")"
  check "upd-001 check on modified installed tool fails (installed differs from pinned)" 1 "$([ "$(jq -r '[.tools[]|select(.tool=="z3")|.installed][0]' <<<"$JINST2")" != "$(jq -r '[.tools[]|select(.tool=="z3")|.pinned][0]' <<<"$JINST2")" ] && echo 1 || echo 0)"
  printf '#!/usr/bin/env bash\necho "Z3 version 5.3.3 - 64 bit"\n' > "$STUBBIN/z3"; chmod +x "$STUBBIN/z3"
fi

# === UPD-002 acceptance + negative control ====================================
if want_case upd-002; then
  JSCAN="${JSCAN:-$(scan_actual)}"
  check "upd-002 actual output has no unpinned row labelled current" 0 "$(jq '[.tools[]|select(.pinned=="-" and .state=="current")]|length' <<<"$JSCAN")"
  check "upd-002 actual unpinned lockfile rows carry a source" 0 "$(jq '[.tools[]|select((.tool|startswith("lockfile:")) and .state=="unpinned" and ((.source // "")==""))]|length' <<<"$JSCAN")"
  check "upd-002 tracked tools package-lock (v5-qa) is reported unpinned" unpinned "$(jq -r '[.tools[]|select(.source=="tools/jenevelle-v5-qa/package-lock.json")|.state][0] // "absent"' <<<"$JSCAN")"
  check "upd-002 tracked tools package-lock (v4-blender) is reported unpinned" unpinned "$(jq -r '[.tools[]|select(.source=="tools/jenevelle-v4-blender/export/package-lock.json")|.state][0] // "absent"' <<<"$JSCAN")"
  # Mislabel sensitivity: injecting a mislabel into the actual output is detected.
  JMIS="$(jq '.tools += [{"tool":"cbmc","pinned":"-","state":"current"}]' <<<"$JSCAN")"
  check "upd-002 mislabelled actual output is detected" 1 "$(jq '[.tools[]|select(.pinned=="-" and .state=="current")]|length' <<<"$JMIS")"
fi

# === UPD-003 candidate side-by-side + over-PATH refusal =======================
if want_case upd-003; then
  out="$(PATH="$STUBBIN:/usr/bin:/bin" bash "$UP" candidate --tool z3 --version 5.5.0 --source "$FIXDIR/candidate-src" --candidate-cache "$CACHE" --now "$NOW" 2>&1)"
  check "upd-003 candidate installed side by side" 1 "$([ -x "$CACHE/z3-5.5.0/bin/z3" ] && echo 1 || echo 0)"
  check "upd-003 PATH tool still reports 5.3.3" "Z3 version 5.3.3 - 64 bit" "$(PATH="$STUBBIN:/usr/bin:/bin" z3 --version)"
  check "upd-003 candidate reports 5.5.0" "Z3 version 5.5.0 - 64 bit" "$("$CACHE/z3-5.5.0/bin/z3" --version)"
  # Over-PATH refusal: destination symlinked onto the PATH tool's directory.
  mkdir -p "$T/overcache"; ln -s "$STUBBIN" "$T/overcache/z3-5.5.0"
  rc="$(rc_of env PATH="$STUBBIN:/usr/bin:/bin" bash "$UP" candidate --tool z3 --version 5.5.0 --source "$FIXDIR/candidate-src" --candidate-cache "$T/overcache" --now "$NOW")"
  check "upd-003 negative control: install over PATH refused (non-zero)" 1 "$([ "$rc" -ne 0 ] && echo 1 || echo 0)"
  check "upd-003 negative control: PATH tool unchanged after refusal" "Z3 version 5.3.3 - 64 bit" "$(PATH="$STUBBIN:/usr/bin:/bin" z3 --version)"
fi

# === UPD-004 minimum release age ==============================================
if want_case upd-004; then
  rc="$(rc_of bash "$UP" candidate --tool youngtool --version 9.9.9 --source "$FIXDIR/candidate-src" --candidate-cache "$CACHE" --upstream-file "$T/upstream.json" --now "$NOW" --check-release-age --minimum-release-age-days 7)"
  # youngtool 9.9.9 released 2026-12-10, now 2026-12-20 is 10 days: use a younger now.
  rc_young="$(rc_of bash "$UP" candidate --tool youngtool --version 9.9.9 --source "$FIXDIR/candidate-src" --candidate-cache "$T/cache-young" --upstream-file "$T/upstream.json" --now 2026-12-12 --check-release-age --minimum-release-age-days 7)"
  check "upd-004 acceptance: release younger than 7 days refused" 1 "$([ "$rc_young" -ne 0 ] && echo 1 || echo 0)"
  err_young="$(bash "$UP" candidate --tool youngtool --version 9.9.9 --candidate-cache "$T/cache-young2" --upstream-file "$T/upstream.json" --now 2026-12-12 --check-release-age 2>&1 >/dev/null || true)"
  check "upd-004 refusal names release date and age" 1 "$(grep -c '2026-12-10.*2 day' <<<"$err_young" || true)"
  rc_old="$(rc_of bash "$UP" candidate --tool z3 --version 5.5.0 --candidate-cache "$T/cache-old" --source "$FIXDIR/candidate-src" --upstream-file "$T/upstream.json" --now "$NOW" --check-release-age --minimum-release-age-days 7)"
  check "upd-004 negative control: release 7+ days old may proceed" 0 "$rc_old"
fi

# === UPD-005 / UPD-006 vet, receipt, dirty tree, defective control ============
RECEIPT="$T/receipts/vet-z3.json"; mkdir -p "$T/receipts"
# Ensure candidate exists regardless of case filter.
[ -x "$CACHE/z3-5.5.0/bin/z3" ] || PATH="$STUBBIN:/usr/bin:/bin" bash "$UP" candidate --tool z3 --version 5.5.0 --source "$FIXDIR/candidate-src" --candidate-cache "$CACHE" --now "$NOW" >/dev/null
GATE_OK='"$SELUNE_CANDIDATE_DIR/bin/z3" --version | grep -q "5.5.0"'
CONTROL_REJECT='"'"$FIXDIR"'/defective-src/bin/z3" --version'
# shellcheck disable=SC2016
CONTROL_REJECT="\"$FIXDIR/defective-src/bin/z3\" --version"
if want_case upd-005; then
  rc_no_overlay="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --upstream-file "$T/upstream.json" --now "$NOW")"
  check "upd-005 negative control: vet without overlay lock refused" 1 "$([ "$rc_no_overlay" -ne 0 ] && echo 1 || echo 0)"
  lock_before="$(sha256sum "$FIX/toolchain.lock" | awk '{print $1}')"
  rc_vet="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$RECEIPT" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_OK" --negative-control-cmd "$CONTROL_REJECT")"
  check "upd-005 acceptance: vet through overlay lock passes" 0 "$rc_vet"
  check "upd-005 vet leaves toolchain.lock unchanged" "$lock_before" "$(sha256sum "$FIX/toolchain.lock" | awk '{print $1}')"
  # A negative control that its gate accepts fails vet.
  rc_accept="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-accept.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_OK" --negative-control-cmd "true")"
  check "upd-005 negative control: gate accepting a defect fails vet" 1 "$([ "$rc_accept" -ne 0 ] && echo 1 || echo 0)"
  check "upd-005 accepted-defect receipt result is failed" failed "$(jq -r .result "$T/receipts/vet-accept.json")"
  # Timeout never passes.
  rc_timeout="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-timeout.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-timeout 1 --gate-cmd "sleep 5" --negative-control-cmd "$CONTROL_REJECT")"
  check "upd-005 gate timeout never passes vet" 1 "$([ "$rc_timeout" -ne 0 ] && echo 1 || echo 0)"
  check "upd-005 timeout result word recorded" timeout "$(jq -r '.gates[]|select(.name=="gate-1")|.result' "$T/receipts/vet-timeout.json")"
  # Dirty tree: no passing receipt, dirty state recorded, lock unchanged.
  echo dirty >> "$FIX/toolchain.lock"
  rc_dirty="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-dirty.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_OK")"
  git -C "$FIX" checkout -- toolchain.lock
  check "upd-005 dirty tree: vet refuses a passing receipt" 1 "$([ "$rc_dirty" -ne 0 ] && echo 1 || echo 0)"
  check "upd-005 dirty tree: receipt records clean_tree false" false "$(jq -r .clean_tree "$T/receipts/vet-dirty.json")"
  check "upd-005 dirty tree: receipt result failed" failed "$(jq -r .result "$T/receipts/vet-dirty.json")"
  # R2-01: empty gate/control inventory never passes, and pin refuses it.
  rc_nogate="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-nocontrol.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_OK")"
  check "upd-005 empty negative-control set fails vet" 1 "$([ "$rc_nogate" -ne 0 ] && echo 1 || echo 0)"
  check "upd-005 empty-control receipt result is failed" failed "$(jq -r .result "$T/receipts/vet-nocontrol.json")"
  rc_pin_nocontrol="$(rc_of bash "$UP" pin --receipt "$T/receipts/vet-nocontrol.json" --lock "$FIX/toolchain.lock" --overlay-lock "$T/overlay.lock" --candidate-cache "$CACHE" --now "$NOW")"
  check "upd-005 pin refuses receipt with empty control set" 1 "$([ "$rc_pin_nocontrol" -ne 0 ] && echo 1 || echo 0)"
  rc_nocontrol2="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-nogate.json" --upstream-file "$T/upstream.json" --now "$NOW" --negative-control-cmd "$CONTROL_REJECT")"
  check "upd-005 empty gate set fails vet" 1 "$([ "$rc_nocontrol2" -ne 0 ] && echo 1 || echo 0)"
  # Missing control command is a tool-error, never a rejected defect.
  rc_missingctl="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-missingctl.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_OK" --negative-control-cmd "nonexistent-control-cmd-xyz --check")"
  check "upd-005 missing control command fails vet" 1 "$([ "$rc_missingctl" -ne 0 ] && echo 1 || echo 0)"
  check "upd-005 missing control is recorded tool-error" tool-error "$(jq -r '.negative_controls[0].result' "$T/receipts/vet-missingctl.json")"
  # Overlay consumption is recorded as a gate and gates receive the overlay lock.
  check "upd-005 overlay-consumption gate recorded passed" passed "$(jq -r '.gates[]|select(.name=="overlay-lock-consumed")|.result' "$RECEIPT")"
  GATE_OVERLAY='test -n "$SELUNE_OVERLAY_LOCK" && grep -q "z3 5.5.0" "$SELUNE_OVERLAY_LOCK" && "$SELUNE_CANDIDATE_DIR/bin/z3" --version | grep -q "5.5.0"'
  rc_ovgate="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-ovgate.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_OVERLAY" --negative-control-cmd "$CONTROL_REJECT")"
  check "upd-005 gate consuming overlay lock via env passes" 0 "$rc_ovgate"
  # R2-01 named fix: exact overlay binding. Auditor case: overlay z3 15.5.0, candidate 5.5.0 must fail.
  sed 's/"z3 5.3.3"/"z3 15.5.0"/' "$FIX/toolchain.lock" > "$T/overlay-auditor.lock"
  printf '\n[z3]\n%s = "%s"\n' "$ARCH_KEY" "$CAND_SHA" >> "$T/overlay-auditor.lock"
  lock_audit_before="$(sha256sum "$FIX/toolchain.lock" | awk '{print $1}')"
  rc_audit_vet="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay-auditor.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-auditor.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_OK" --negative-control-cmd "$CONTROL_REJECT")"
  check "upd-005 R2-01 auditor overlay 15.5.0 with candidate 5.5.0 fails vet" 1 "$([ "$rc_audit_vet" -ne 0 ] && echo 1 || echo 0)"
  check "upd-005 R2-01 auditor receipt result is failed" failed "$(jq -r .result "$T/receipts/vet-auditor.json")"
  rc_audit_pin="$(rc_of bash "$UP" pin --receipt "$T/receipts/vet-auditor.json" --lock "$FIX/toolchain.lock" --overlay-lock "$T/overlay-auditor.lock" --candidate-cache "$CACHE" --now "$NOW")"
  check "upd-005 R2-01 pin with auditor overlay refused" 1 "$([ "$rc_audit_pin" -ne 0 ] && echo 1 || echo 0)"
  rc_audit_pin2="$(rc_of bash "$UP" pin --receipt "$RECEIPT" --lock "$FIX/toolchain.lock" --overlay-lock "$T/overlay-auditor.lock" --candidate-cache "$CACHE" --now "$NOW")"
  check "upd-005 R2-01 pin of good receipt with auditor overlay refused" 1 "$([ "$rc_audit_pin2" -ne 0 ] && echo 1 || echo 0)"
  check "upd-005 R2-01 auditor refusals leave toolchain.lock unchanged" "$lock_audit_before" "$(sha256sum "$FIX/toolchain.lock" | awk '{print $1}')"
  check "upd-005 receipt records resolved gate binary path" 1 "$([ -n "$(jq -r '.gate_binary_path // empty' "$RECEIPT")" ] && echo 1 || echo 0)"
  check "upd-005 receipt records gate binary sha256 matching binary on disk" "sha256:$(sha256sum "$(jq -r '.gate_binary_path' "$RECEIPT")" | awk '{print $1}')" "$(jq -r '.gate_binary_sha256' "$RECEIPT")"
  check "upd-005 receipt records overlay version exactly" "5.5.0" "$(jq -r '.overlay_version' "$RECEIPT")"
  # R2-01 sha256 binding: wrong declared sha fails, correct declared sha passes.
  sed "s/$CAND_SHA/0000000000000000000000000000000000000000000000000000000000000000/" "$T/overlay.lock" > "$T/overlay-badsha.lock"
  rc_badsha="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay-badsha.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-badsha.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_OK" --negative-control-cmd "$CONTROL_REJECT")"
  check "upd-005 R2-01 auditor arch sha256 zeroes fails vet" 1 "$([ "$rc_badsha" -ne 0 ] && echo 1 || echo 0)"
  check "upd-005 R2-01 arch-zero receipt records the executed overlay sha" "sha256:0000000000000000000000000000000000000000000000000000000000000000" "$(jq -r .overlay_sha256 "$T/receipts/vet-badsha.json")"
  cp "$T/overlay.lock" "$T/overlay-goodsha.lock"
  rc_goodsha="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay-goodsha.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-goodsha.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_OK" --negative-control-cmd "$CONTROL_REJECT")"
  check "upd-005 R2-01 overlay arch sha256 matching candidate passes vet" 0 "$rc_goodsha"
  # Missing, empty and NEEDS-RUN arch hashes are refusals.
  sed 's/"z3 5.3.3"/"z3 5.5.0"/' "$FIX/toolchain.lock" > "$T/overlay-nosha.lock"
  rc_nosha="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay-nosha.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-nosha.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_OK" --negative-control-cmd "$CONTROL_REJECT")"
  check "upd-005 R2-01 overlay missing arch sha256 fails vet" 1 "$([ "$rc_nosha" -ne 0 ] && echo 1 || echo 0)"
  sed "s/$CAND_SHA//" "$T/overlay.lock" > "$T/overlay-emptysha.lock"
  rc_emptysha="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay-emptysha.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-emptysha.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_OK" --negative-control-cmd "$CONTROL_REJECT")"
  check "upd-005 R2-01 overlay empty arch sha256 fails vet" 1 "$([ "$rc_emptysha" -ne 0 ] && echo 1 || echo 0)"
  sed "s/$CAND_SHA/NEEDS-RUN/" "$T/overlay.lock" > "$T/overlay-needsrun.lock"
  rc_needsrun="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay-needsrun.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-needsrun.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_OK" --negative-control-cmd "$CONTROL_REJECT")"
  check "upd-005 R2-01 overlay NEEDS-RUN arch sha256 fails vet" 1 "$([ "$rc_needsrun" -ne 0 ] && echo 1 || echo 0)"
  # Receipt is built from what the gate actually executed (auditor absolute-path case and every no-candidate route).
  GATE_INST="\"$STUBBIN/z3\" --version"
  rc_inst="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-installed.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_INST" --negative-control-cmd "$CONTROL_REJECT")"
  check "upd-005 R2-01 gate running installed binary by absolute path fails vet" 1 "$([ "$rc_inst" -ne 0 ] && echo 1 || echo 0)"
  check "upd-005 R2-01 installed-gate receipt records executed version 5.3.3" "5.3.3" "$(jq -r .executed_version "$T/receipts/vet-installed.json")"
  check "upd-005 R2-01 installed-gate receipt records installed path, not candidate" "$STUBBIN/z3" "$(jq -r .executed_binary_path "$T/receipts/vet-installed.json")"
  for noexec_name in true empty ls path-override symlink interpreter; do
    case "$noexec_name" in
      true) noexec_gate="true" ;;
      empty) noexec_gate="" ;;
      ls) noexec_gate='ls "$SELUNE_CANDIDATE_DIR/bin/z3"' ;;
      path-override) noexec_gate="PATH=$STUBBIN:/usr/bin:/bin z3 --version" ;;
      symlink) mkdir -p "$T/linkbin"; ln -sf "$STUBBIN/z3" "$T/linkbin/z3"; noexec_gate="\"$T/linkbin/z3\" --version" ;;
      interpreter) noexec_gate="bash \"$STUBBIN/z3\" --version" ;;
    esac
    rc_noexec="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-noexec-$noexec_name.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$noexec_gate" --negative-control-cmd "$CONTROL_REJECT")"
    check "upd-005 R2-01 gate without candidate execution ($noexec_name) fails vet" 1 "$([ "$rc_noexec" -ne 0 ] && echo 1 || echo 0)"
  done
  # Candidate binary reporting the wrong version fails even when its gate exits 0.
  CACHEWV="$T/cache-wrongver"; mkdir -p "$CACHEWV/z3-5.5.0/bin"; cp "$STUBBIN/z3" "$CACHEWV/z3-5.5.0/bin/z3"; chmod +x "$CACHEWV/z3-5.5.0/bin/z3"
  sed "s/$CAND_SHA/$(sha256sum "$STUBBIN/z3" | awk '{print $1}')/" "$T/overlay.lock" > "$T/overlay-wrongver.lock"
  rc_wrongver="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay-wrongver.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHEWV" --receipt-out "$T/receipts/vet-wrongver.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd '"$SELUNE_CANDIDATE_DIR/bin/z3" --version' --negative-control-cmd "$CONTROL_REJECT")"
  check "upd-005 R2-01 candidate reporting 5.3.3 for 5.5.0 fails vet" 1 "$([ "$rc_wrongver" -ne 0 ] && echo 1 || echo 0)"
  # Candidate binary that is a symlink to the installed binary fails (resolved path outside the candidate tree).
  CACHESL="$T/cache-symlink"; mkdir -p "$CACHESL/z3-5.5.0/bin"; ln -s "$STUBBIN/z3" "$CACHESL/z3-5.5.0/bin/z3"
  rc_symlinkcand="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay-wrongver.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHESL" --receipt-out "$T/receipts/vet-symlinkcand.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd '"$SELUNE_CANDIDATE_DIR/bin/z3" --version' --negative-control-cmd "$CONTROL_REJECT")"
  check "upd-005 R2-01 candidate symlinked to installed binary fails vet" 1 "$([ "$rc_symlinkcand" -ne 0 ] && echo 1 || echo 0)"
  # Gate swapping the candidate binary for the installed one before running it fails, and vet restores the candidate.
  GATE_SWAP="cp $STUBBIN/z3 \"\$SELUNE_CANDIDATE_DIR/bin/z3\"; \"\$SELUNE_CANDIDATE_DIR/bin/z3\" --version"
  rc_swap="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-swap.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_SWAP" --negative-control-cmd "$CONTROL_REJECT")"
  check "upd-005 R2-01 gate swapping candidate for installed binary fails vet" 1 "$([ "$rc_swap" -ne 0 ] && echo 1 || echo 0)"
  check "upd-005 R2-01 candidate restored after swapping gate" "$CAND_SHA" "$(sha256sum "$CACHE/z3-5.5.0/bin/z3" | awk '{print $1}')"
  # Controls that never execute a defect cannot pass vet.
  rc_falsectl="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-falsectl.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_OK" --negative-control-cmd "false")"
  check "upd-005 R2-01 control 'false' with no defect execution fails vet" 1 "$([ "$rc_falsectl" -ne 0 ] && echo 1 || echo 0)"
  rc_candctl="$(rc_of bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$T/receipts/vet-candctl.json" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_OK" --negative-control-cmd '"$SELUNE_CANDIDATE_DIR/bin/z3" --version | grep -q 9.9.9')"
  check "upd-005 R2-01 control running candidate (not a defect) fails vet" 1 "$([ "$rc_candctl" -ne 0 ] && echo 1 || echo 0)"
fi
# Produce the good receipt when upd-005 was filtered out.
if [ ! -f "$RECEIPT" ]; then
  bash "$UP" vet --tool z3 --version 5.5.0 --overlay-lock "$T/overlay.lock" --lock "$FIX/toolchain.lock" --candidate-cache "$CACHE" --receipt-out "$RECEIPT" --upstream-file "$T/upstream.json" --now "$NOW" --gate-cmd "$GATE_OK" --negative-control-cmd "$CONTROL_REJECT" >/dev/null 2>&1 || true
fi

if want_case upd-006; then
  check "upd-006 receipt schema" "selune-update-vet/1" "$(jq -r .schema "$RECEIPT")"
  check "upd-006 receipt binds clean tree" true "$(jq -r .clean_tree "$RECEIPT")"
  check "upd-006 receipt binds baseline lock digest" true "$(jq -r '.baseline_lock_digest | startswith("tc:sha256:")' "$RECEIPT")"
  check "upd-006 receipt binds overlay digest" true "$(jq -r '.overlay_lock_digest | startswith("tc:sha256:")' "$RECEIPT")"
  check "upd-006 receipt binds candidate digest" true "$(jq -r '.candidate_digest | startswith("sha256:")' "$RECEIPT")"
  check "upd-006 receipt has one result per gate (overlay + supplied)" 2 "$(jq '[.gates[]|select(.result=="passed")]|length' "$RECEIPT")"
  jq '.negative_controls=[]' "$RECEIPT" > "$T/receipts/vet-no-controls.json"
  rc_noctl="$(rc_of bash "$UP" validate-receipt --receipt "$T/receipts/vet-no-controls.json" --overlay-lock "$T/overlay.lock")"
  check "upd-006 negative control: receipt with empty control set fails validation" 1 "$([ "$rc_noctl" -ne 0 ] && echo 1 || echo 0)"
  rc_pin_noctl="$(rc_of bash "$UP" pin --receipt "$T/receipts/vet-no-controls.json" --lock "$FIX/toolchain.lock" --overlay-lock "$T/overlay.lock" --candidate-cache "$CACHE" --now "$NOW")"
  check "upd-006 pin refuses receipt with empty control set" 1 "$([ "$rc_pin_noctl" -ne 0 ] && echo 1 || echo 0)"
  check "upd-006 receipt has one result per negative control" 1 "$(jq '[.negative_controls[]|select(.result=="passed" and .rejected==true)]|length' "$RECEIPT")"
  rc_valid="$(rc_of bash "$UP" validate-receipt --receipt "$RECEIPT" --overlay-lock "$T/overlay.lock")"
  check "upd-006 acceptance: bound receipt validates" 0 "$rc_valid"
  check "upd-006 receipt records executed candidate version" "5.5.0" "$(jq -r .executed_version "$RECEIPT")"
  check "upd-006 receipt gate executed path is the candidate binary" "$(jq -r .candidate_binary_path "$RECEIPT")" "$(jq -r .executed_binary_path "$RECEIPT")"
  jq '.executed_version="5.3.3" | .gate_binary_version="5.3.3" | .reported_version="5.3.3"' "$RECEIPT" > "$T/receipts/vet-wrong-executed.json"
  rc_wrongexec="$(rc_of bash "$UP" validate-receipt --receipt "$T/receipts/vet-wrong-executed.json" --overlay-lock "$T/overlay.lock")"
  check "upd-006 negative control: receipt with non-candidate executed version fails validation" 1 "$([ "$rc_wrongexec" -ne 0 ] && echo 1 || echo 0)"
  jq --arg p "$STUBBIN/z3" --arg s "sha256:$(sha256sum "$STUBBIN/z3" | awk '{print $1}')" '.gate_binary_path=$p | .executed_binary_path=$p | .resolved_binary_path=$p | .gate_binary_sha256=$s | .executed_binary_sha256=$s' "$RECEIPT" > "$T/receipts/vet-installed-receipt.json"
  rc_instrec="$(rc_of bash "$UP" validate-receipt --receipt "$T/receipts/vet-installed-receipt.json" --overlay-lock "$T/overlay.lock")"
  check "upd-006 negative control: receipt naming installed binary fails validation" 1 "$([ "$rc_instrec" -ne 0 ] && echo 1 || echo 0)"
  jq '.gates=[]' "$RECEIPT" > "$T/receipts/vet-missing-gate.json"
  rc_missing="$(rc_of bash "$UP" validate-receipt --receipt "$T/receipts/vet-missing-gate.json" --overlay-lock "$T/overlay.lock")"
  check "upd-006 negative control: missing gate result fails validation" 1 "$([ "$rc_missing" -ne 0 ] && echo 1 || echo 0)"
  jq '.candidate_digest="sha256:deadbeef"' "$RECEIPT" > "$T/receipts/vet-wrong-candidate.json"
  rc_wrongcand="$(rc_of bash "$UP" pin --receipt "$T/receipts/vet-wrong-candidate.json" --lock "$FIX/toolchain.lock" --overlay-lock "$T/overlay.lock" --candidate-cache "$CACHE" --now "$NOW")"
  check "upd-006 negative control: differing candidate digest cannot pin" 1 "$([ "$rc_wrongcand" -ne 0 ] && echo 1 || echo 0)"
  jq 'del(.baseline_lock_digest, .pre_vet_toolchain_digest)' "$RECEIPT" > "$T/receipts/vet-no-baseline.json"
  rc_nobase="$(rc_of bash "$UP" validate-receipt --receipt "$T/receipts/vet-no-baseline.json" --overlay-lock "$T/overlay.lock")"
  check "upd-006 unclean/unbound: receipt without baseline digest fails" 1 "$([ "$rc_nobase" -ne 0 ] && echo 1 || echo 0)"
  jq 'del(.overlay_lock_digest)' "$RECEIPT" > "$T/receipts/vet-no-overlay.json"
  rc_noov="$(rc_of bash "$UP" validate-receipt --receipt "$T/receipts/vet-no-overlay.json" --overlay-lock "$T/overlay.lock")"
  check "upd-006 unclean/unbound: receipt without overlay digest fails" 1 "$([ "$rc_noov" -ne 0 ] && echo 1 || echo 0)"
  jq '.clean_tree=false | .result="failed"' "$RECEIPT" > "$T/receipts/vet-unclean.json"
  rc_unclean="$(rc_of bash "$UP" validate-receipt --receipt "$T/receipts/vet-unclean.json")"
  check "upd-006 unclean/unbound: dirty-tree receipt fails validation" 1 "$([ "$rc_unclean" -ne 0 ] && echo 1 || echo 0)"
fi

# === UPD-007 / UPD-008 pin =====================================================
if want_case upd-007; then
  lock_before="$(sha256sum "$FIX/toolchain.lock" | awk '{print $1}')"
  # Dirty at pin time.
  echo dirty >> "$FIX/README-dirty"; git -C "$FIX" add README-dirty >/dev/null 2>&1 || true
  rc_dirty_pin="$(rc_of bash "$UP" pin --receipt "$RECEIPT" --lock "$FIX/toolchain.lock" --overlay-lock "$T/overlay.lock" --candidate-cache "$CACHE" --now "$NOW")"
  git -C "$FIX" reset -q HEAD README-dirty >/dev/null 2>&1 || true; rm -f "${FIX:?}/README-dirty"
  check "upd-007 changed tree: dirty checkout pin refused" 1 "$([ "$rc_dirty_pin" -ne 0 ] && echo 1 || echo 0)"
  # Changed tree (committed change changes HEAD^{tree}).
  echo change > "$FIX/tree-change.txt"; git -C "$FIX" add tree-change.txt; git -C "$FIX" commit -qm change
  rc_tree_pin="$(rc_of bash "$UP" pin --receipt "$RECEIPT" --lock "$FIX/toolchain.lock" --overlay-lock "$T/overlay.lock" --candidate-cache "$CACHE" --now "$NOW")"
  git -C "$FIX" reset -q --hard HEAD~1
  check "upd-007 changed tree: committed change pin refused" 1 "$([ "$rc_tree_pin" -ne 0 ] && echo 1 || echo 0)"
  # Changed baseline lock (tampered receipt binding, tree untouched).
  jq '.baseline_lock_digest="tc:sha256:deadbeef" | .pre_vet_toolchain_digest="tc:sha256:deadbeef"' "$RECEIPT" > "$T/receipts/vet-wrong-baseline.json"
  rc_base_pin="$(rc_of bash "$UP" pin --receipt "$T/receipts/vet-wrong-baseline.json" --lock "$FIX/toolchain.lock" --overlay-lock "$T/overlay.lock" --candidate-cache "$CACHE" --now "$NOW")"
  check "upd-007 changed baseline: pin refused" 1 "$([ "$rc_base_pin" -ne 0 ] && echo 1 || echo 0)"
  # Changed / missing overlay lock.
  sed 's/"z3 5.5.0"/"z3 9.9.9"/' "$T/overlay.lock" > "$T/overlay-other.lock"
  rc_ov_pin="$(rc_of bash "$UP" pin --receipt "$RECEIPT" --lock "$FIX/toolchain.lock" --overlay-lock "$T/overlay-other.lock" --candidate-cache "$CACHE" --now "$NOW")"
  check "upd-007 changed overlay: pin refused" 1 "$([ "$rc_ov_pin" -ne 0 ] && echo 1 || echo 0)"
  rc_noov_pin="$(rc_of bash "$UP" pin --receipt "$RECEIPT" --lock "$FIX/toolchain.lock" --overlay-lock "$T/does-not-exist.lock" --candidate-cache "$CACHE" --now "$NOW")"
  check "upd-007 missing overlay: pin refused" 1 "$([ "$rc_noov_pin" -ne 0 ] && echo 1 || echo 0)"
  # Changed candidate on disk.
  echo mutated >> "$CACHE/z3-5.5.0/bin/z3"
  rc_cand_pin="$(rc_of bash "$UP" pin --receipt "$RECEIPT" --lock "$FIX/toolchain.lock" --overlay-lock "$T/overlay.lock" --candidate-cache "$CACHE" --now "$NOW")"
  cp "$FIXDIR/candidate-src/bin/z3" "$CACHE/z3-5.5.0/bin/z3"; chmod +x "$CACHE/z3-5.5.0/bin/z3"
  check "upd-007 changed candidate: pin refused" 1 "$([ "$rc_cand_pin" -ne 0 ] && echo 1 || echo 0)"
  check "upd-007 refusals leave toolchain.lock unchanged" "$lock_before" "$(sha256sum "$FIX/toolchain.lock" | awk '{print $1}')"
fi

if want_case upd-008; then
  prev_digest="tc:sha256:$(sha256sum "$FIX/toolchain.lock" | awk '{print $1}')"
  mkdir -p "$T/old-receipts"
  printf '{"ToolchainDigest":"%s","kind":"old-prove"}\n' "$prev_digest" > "$T/old-receipts/prove-old.json"
  printf '{"ToolchainDigest":"%s","kind":"old-vet"}\n' "$prev_digest" > "$T/old-receipts/vet-old.json"
  printf '{"ToolchainDigest":"%s","kind":"old-hold"}\n' "$prev_digest" > "$T/old-receipts/hold-old.json"
  printf '{"ToolchainDigest":"tc:sha256:unrelated","kind":"other"}\n' > "$T/old-receipts/prove-other.json"
  pin_out="$(bash "$UP" pin --receipt "$RECEIPT" --lock "$FIX/toolchain.lock" --overlay-lock "$T/overlay.lock" --candidate-cache "$CACHE" --receipts-dir "$T/old-receipts" --list-historical --now "$NOW" 2>&1)"
  check "upd-008 acceptance: lock now pins vetted candidate" "z3 5.5.0" "$(grep -o '\"z3 [0-9.]*\"' "$FIX/toolchain.lock" | tr -d '\"')"
  check "upd-008 historical list excludes unrelated receipt" 0 "$(grep -c 'prove-other.json' <<<"$pin_out" || true)"
  # Completeness: every carrier among several is listed, exactly; an omitted one fails this count.
  expected="$(( $(grep -lF "$prev_digest" "$T"/old-receipts/*.json "$T"/receipts/*.json | wc -l) - 1 ))"
  pin_json="$(printf '%s\n' "$pin_out" | sed -n '/^{/,$p')"
  listed="$(jq -r '.historical_receipts | length' <<<"$pin_json")"
  check "upd-008 all previous-digest receipts among several are listed" "$expected" "$listed"
  for f in prove-old.json vet-old.json hold-old.json; do
    check "upd-008 historical list includes $f" 1 "$(jq -r --arg f "$f" '[.historical_receipts[]|select(endswith($f))]|length' <<<"$pin_json")"
  done
  git -C "$FIX" checkout -- toolchain.lock
fi

# === UPD-009 hold ===============================================================
if want_case upd-009; then
  HOLDS="$T/holds/toolchain.holds.json"; mkdir -p "$T/holds"
  bash "$UP" hold --tool lean --reason quint-lean-not-ready --evidence "$T/evidence.txt" --recheck-date 2027-01-11 --holds-file "$HOLDS" --lock "$FIX/toolchain.lock" --upstream-file "$T/upstream.json" --now "$NOW" >/dev/null
  check "upd-009 hold records tool" lean "$(jq -r '.holds[0].tool' "$HOLDS")"
  check "upd-009 hold records pinned version" 4.35.0 "$(jq -r '.holds[0].pinned_version' "$HOLDS")"
  check "upd-009 hold records covered upstream" 4.36.0 "$(jq -r '.holds[0].upstream_version' "$HOLDS")"
  check "upd-009 hold records evidence digest" true "$(jq -r '.holds[0].evidence_digest | startswith("sha256:")' "$HOLDS")"
  check "upd-009 hold records record and recheck dates" "2026-12-20/2027-01-11" "$(jq -r '.holds[0] | .record_date + "/" + .recheck_date' "$HOLDS")"
  for missing in pinned upstream reason evidence recheck; do
    case "$missing" in
      pinned) args=(--tool ghosttool --reason r --evidence "$T/evidence.txt" --recheck-date 2027-01-11) ;;
      upstream) args=(--tool ghosttool --pinned-version 1.0.0 --reason r --evidence "$T/evidence.txt" --recheck-date 2027-01-11) ;;
      reason) args=(--tool lean --evidence "$T/evidence.txt" --recheck-date 2027-01-11) ;;
      evidence) args=(--tool lean --reason r --recheck-date 2027-01-11) ;;
      recheck) args=(--tool lean --reason r --evidence "$T/evidence.txt") ;;
    esac
    rc_m="$(rc_of bash "$UP" hold "${args[@]}" --holds-file "$T/holds/refused.json" --lock "$FIX/toolchain.lock" --now "$NOW")"
    check "upd-009 negative control: hold without $missing refused" 1 "$([ "$rc_m" -ne 0 ] && echo 1 || echo 0)"
  done
fi

# === UPD-010 freshness ==========================================================
if want_case upd-010; then
  FHOLDS="$T/fresh-holds.json"; cp "$T/evidence.txt" "$T/evidence-fresh.txt"
  fresh() { bash "$UP" freshness --lock "$FIX/toolchain.lock" --holds-file "$1" --upstream-file "${2:-$T/upstream.json}" --now "$NOW" --json 2>/dev/null; }
  J="$(fresh "$T/no-holds.json")"; rc_fresh=$?
  check "upd-010 acceptance: overdue tool without hold fails gate" failed "$(verdict_of "$J" lean)"
  check "upd-010 acceptance: gate names release date and lag" "2026-11-16/34" "$(jq -r '[.tools[]|select(.tool=="lean")|.upstream_release_date + "/" + (.lag_days|tostring)][0]' <<<"$J")"
  check "upd-010 acceptance: gate exit non-zero" 1 "$([ "$rc_fresh" -ne 0 ] && echo 1 || echo 0)"
  bash "$UP" hold --tool lean --reason quint-lean-not-ready --evidence "$T/evidence-fresh.txt" --recheck-date 2027-01-11 --holds-file "$FHOLDS" --lock "$FIX/toolchain.lock" --upstream-file "$T/upstream.json" --now "$NOW" >/dev/null
  J2="$(fresh "$FHOLDS")"; rc_live=$?
  check "upd-010 negative control: live hold keeps gate from failing" held "$(verdict_of "$J2" lean)"
  check "upd-010 negative control: live hold gate exits 0" 0 "$rc_live"
  bash "$UP" hold --tool lean --reason quint-lean-not-ready --evidence "$T/evidence-fresh.txt" --recheck-date 2026-12-01 --holds-file "$T/expired-holds.json" --lock "$FIX/toolchain.lock" --upstream-file "$T/upstream.json" --now "$NOW" >/dev/null
  J3="$(fresh "$T/expired-holds.json")"
  check "upd-010 negative control: expired hold does not suppress failure" failed "$(verdict_of "$J3" lean)"
  bash "$UP" hold --tool lean --pinned-version 9.9.9 --upstream-version 4.36.0 --reason r --evidence "$T/evidence-fresh.txt" --recheck-date 2027-01-11 --holds-file "$T/pinchange-holds.json" --lock "$FIX/toolchain.lock" --now "$NOW" >/dev/null
  J4="$(fresh "$T/pinchange-holds.json")"
  check "upd-010 hold lapses on pin change" failed "$(verdict_of "$J4" lean)"
  jq '.tools.lean.version="4.37.0" | .tools.lean.release_date="2026-11-01"' "$T/upstream.json" > "$T/upstream-newer.json"
  J5="$(fresh "$FHOLDS" "$T/upstream-newer.json")"
  check "upd-010 hold lapses on upstream change" failed "$(verdict_of "$J5" lean)"
  echo changed >> "$T/evidence-fresh.txt"
  J6="$(fresh "$FHOLDS")"
  check "upd-010 hold lapses on evidence change" failed "$(verdict_of "$J6" lean)"
  # Lead 2026-12-11 14:33: unknown reported, fails only --strict, not hygiene (non-strict).
  jq 'del(.tools.lean)' "$T/upstream.json" > "$T/upstream-unknown.json"
  J7="$(bash "$UP" freshness --lock "$FIX/toolchain.lock" --holds-file "$T/no-holds.json" --upstream-file "$T/upstream-unknown.json" --now "$NOW" --json 2>/dev/null)"; rc_unknown=$?
  check "upd-010 unknown upstream is reported unknown" unknown "$(jq -r '.result' <<<"$J7")"
  check "upd-010 unknown does not fail non-strict (hygiene) gate" 0 "$rc_unknown"
  bash "$UP" freshness --lock "$FIX/toolchain.lock" --holds-file "$T/no-holds.json" --upstream-file "$T/upstream-unknown.json" --now "$NOW" --json --strict >/dev/null 2>&1; rc_strict=$?
  check "upd-010 unknown fails freshness --strict" 1 "$([ "$rc_strict" -ne 0 ] && echo 1 || echo 0)"
  # R2-02: section-pinned tools (bitwuzla, drwatt, cbmc) read their actual pins, not hardcoded unpinned.
  FLOCK="$T/fresh-lock.lock"; cp "$FIX/toolchain.lock" "$FLOCK"
  printf '\n[bitwuzla]\nversion = "0.11.1"\n\n[drwatt]\nversion_string = "0.3.0"\n\n[cbmc]\nversion = "6.11.0"\n' >> "$FLOCK"
  jq '.tools.bitwuzla={version:"0.12.0",release_date:"2026-11-01"} | .tools.drwatt={version:"0.4.0",release_date:"2026-11-01"} | .tools.cbmc={version:"6.12.0",release_date:"2026-11-01"}' "$T/upstream.json" > "$T/upstream-section.json"
  JB="$(bash "$UP" freshness --lock "$FLOCK" --holds-file "$T/no-holds.json" --upstream-file "$T/upstream-section.json" --now "$NOW" --json 2>/dev/null)"
  check "upd-010 bitwuzla reads actual pin (not unpinned)" "0.11.1" "$(jq -r '[.tools[]|select(.tool=="bitwuzla")|.pinned][0]' <<<"$JB")"
  check "upd-010 bitwuzla overdue without hold fails" failed "$(verdict_of "$JB" bitwuzla)"
  check "upd-010 drwatt reads actual pin (not unpinned)" "0.3.0" "$(jq -r '[.tools[]|select(.tool=="drwatt")|.pinned][0]' <<<"$JB")"
  check "upd-010 drwatt overdue without hold fails" failed "$(verdict_of "$JB" drwatt)"
  check "upd-010 cbmc reads actual pin (not unpinned)" "6.11.0" "$(jq -r '[.tools[]|select(.tool=="cbmc")|.pinned][0]' <<<"$JB")"
  bash "$UP" hold --tool bitwuzla --pinned-version 0.11.1 --upstream-version 0.12.0 --reason r --evidence "$T/evidence.txt" --recheck-date 2027-01-11 --holds-file "$T/section-holds.json" --lock "$FLOCK" --now "$NOW" >/dev/null
  JB2="$(bash "$UP" freshness --lock "$FLOCK" --holds-file "$T/section-holds.json" --upstream-file "$T/upstream-section.json" --now "$NOW" --json 2>/dev/null)"
  check "upd-010 bitwuzla live hold suppresses overdue failure" held "$(verdict_of "$JB2" bitwuzla)"
fi

echo "selune-update suite: $FAILS failure(s)"
[ "$FAILS" -eq 0 ]
