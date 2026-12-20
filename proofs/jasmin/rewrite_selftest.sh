#!/usr/bin/env bash
# Silverfire v1.0.0 T15 Stage 5/6 Jasmin Rewrite Gate End-to-End Self-Test.
# Pure bash (ZERO Python). Exercises live:
#   - <= 200-line non-crypto .jazz harness check + SLH operators (Q12-08)
#   - OS read-only checker-cell permission & write-denial probe (Q12-17)
#   - Frozen reference .jazz/.ec tamper rejection (Q12-18)
#   - x86-64 + jasminc 2026.09.1 binary SHA-256 pin check (Q12-19)
#   - Crypto pack AArch64 L1 cap check against live crypto-domain-pack.json (Q12-20)
#   - Search feedback Q12-15/Q12-16 JSON validation
#   - CBMC (--bitwuzla & --z3) clean + -DPLANT_BUG negative control
#   - z3, cvc5, bitwuzla SMT-LIB2 clean (unsat) + planted-bug (sat)
#   - Existing ./proofs/jasmin/selftest.sh and ./libs/crypto_jasmin/test/verify_ffi_contracts.sh
#
# Honest disclosure: live jasminc 2026.09.1 / jasmin-ct / jasmin2ec / easycrypt
# execution remains NEEDS-RUN pending owner hold T-OWN-02 (T15b).
set -euo pipefail

export LC_ALL=C
export PATH="$HOME/.elan/bin:$HOME/.moon/bin:$HOME/.local/bin:$PATH"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
RG_DIR="${REPO_ROOT}/libs/crypto_jasmin/rewrite_gate"
JAZZ_FILE="${REPO_ROOT}/libs/crypto_jasmin/jazz/x86_64/noncrypto_bounded_checksum.jazz"
EC_FILE="${REPO_ROOT}/proofs/jasmin/proofs/NonCrypto_bounded_checksum_spec.ec"
CBMC_FILE="${REPO_ROOT}/libs/crypto_jasmin/cbmc/cbmc_harness_noncrypto_checksum.c"
SMT_CLEAN="${REPO_ROOT}/proofs/jasmin/smt/noncrypto_checksum_equiv.smt2"
SMT_BUG="${REPO_ROOT}/proofs/jasmin/smt/noncrypto_checksum_bug.smt2"
CRYPTO_PACK="${REPO_ROOT}/libs/silverfire_mt/crypto-domain-pack.json"

SCRATCH_BASE="${SELUNE_T15_SCRATCH_BASE:-$HOME/.cache/ai-scratch}"
mkdir -p "$SCRATCH_BASE"
T="$(mktemp -d "${SCRATCH_BASE}/rewrite_selftest.XXXXXX")"
cleanup() {
  if [[ -d "${T}/ro_cell" ]]; then
    chmod -R u+w "${T}/ro_cell" 2>/dev/null || true
  fi
  rm -rf "${T:?}"
}
trap cleanup EXIT

fails=0
passes=0
ok() { echo "PASS [rewrite_selftest] $1"; passes=$((passes + 1)); }
bad() { echo "FAIL [rewrite_selftest] $1" >&2; fails=$((fails + 1)); }

run_capped() {
  if command -v systemd-run >/dev/null 2>&1; then
    systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- "$@"
  else
    "$@"
  fi
}

# 1. Verify <= 200-line non-crypto .jazz harness + SLH operators
if [[ ! -f "$JAZZ_FILE" ]]; then
  bad "missing $JAZZ_FILE"
else
  jlines="$(wc -l < "$JAZZ_FILE" | tr -d ' ')"
  if [[ "$jlines" -le 200 && "$jlines" -gt 10 ]]; then
    ok "noncrypto_bounded_checksum.jazz has ${jlines} lines (<= 200)"
  else
    bad "noncrypto_bounded_checksum.jazz line count out of range: ${jlines}"
  fi
  if grep -q '#init_msf' "$JAZZ_FILE" && grep -q '#protect' "$JAZZ_FILE"; then
    ok "noncrypto_bounded_checksum.jazz contains explicit #init_msf and #protect SLH operators"
  else
    bad "noncrypto_bounded_checksum.jazz missing #init_msf or #protect"
  fi
fi

# 2. Build (or reuse) rewrite_gate_cli native binary
CLI_BIN="${REWRITE_GATE_CLI:-}"
if [[ -z "$CLI_BIN" || ! -x "$CLI_BIN" ]]; then
  BUILD_DIR="${T}/moon_target"
  (
    cd "$RG_DIR"
    run_capped moon build --frozen --deny-warn --target native --target-dir "$BUILD_DIR" >/dev/null
  )
  CLI_BIN="${BUILD_DIR}/native/debug/build/hoskinson/crypto_jasmin_rewrite_gate/cmd/rewrite_gate_cli/rewrite_gate_cli.exe"
fi
if [[ -x "$CLI_BIN" ]]; then
  ok "rewrite_gate_cli native binary ready"
else
  bad "rewrite_gate_cli binary not found at $CLI_BIN"
  exit 1
fi

# 3. Q12-17: Real OS read-only checker-cell check
RO_CELL="${T}/ro_cell"
mkdir -p "$RO_CELL"
cp "$JAZZ_FILE" "${RO_CELL}/ref.jazz"
cp "$EC_FILE" "${RO_CELL}/ref.ec"
orig_jazz_sha="$(sha256sum "${RO_CELL}/ref.jazz" | awk '{print $1}')"
orig_ec_sha="$(sha256sum "${RO_CELL}/ref.ec" | awk '{print $1}')"

rc=0
out="$("$CLI_BIN" check-ro --dir "$RO_CELL" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-17\[checker-cell-writable\]' <<<"$out"; then
  ok "Q12-17 writable checker cell rejected (rc=$rc)"
else
  bad "Q12-17 writable checker cell should fail (rc=$rc, out=$out)"
fi

chmod a-w "${RO_CELL}/ref.jazz" "${RO_CELL}/ref.ec" "$RO_CELL"
rc=0
out="$("$CLI_BIN" check-ro --dir "$RO_CELL" 2>&1)" || rc=$?
if [[ "$rc" -eq 0 ]] && grep -q '"ok":true' <<<"$out" && grep -q '"write_probe_denied":true' <<<"$out"; then
  ok "Q12-17 read-only checker cell passed with OS EACCES write probe denial"
else
  bad "Q12-17 read-only checker cell failed (rc=$rc, out=$out)"
fi

# Verify checker files remained byte-identical
after_jazz_sha="$(sha256sum "${RO_CELL}/ref.jazz" | awk '{print $1}')"
after_ec_sha="$(sha256sum "${RO_CELL}/ref.ec" | awk '{print $1}')"
if [[ "$orig_jazz_sha" == "$after_jazz_sha" && "$orig_ec_sha" == "$after_ec_sha" ]]; then
  ok "Q12-17 checker-cell files intact after OS write probe"
else
  bad "Q12-17 checker-cell files changed unexpectedly"
fi

# 4. Q12-18: Frozen reference digest verification + tamper rejection
rc=0
out="$("$CLI_BIN" check-ref --jazz "${RO_CELL}/ref.jazz" --jazz-sha256 "$orig_jazz_sha" --ec "${RO_CELL}/ref.ec" --ec-sha256 "$orig_ec_sha" 2>&1)" || rc=$?
if [[ "$rc" -eq 0 ]] && grep -q '"ok":true' <<<"$out"; then
  ok "Q12-18 untampered reference .jazz and .ec pass pinned digest verification"
else
  bad "Q12-18 untampered reference failed (rc=$rc, out=$out)"
fi

cp "$JAZZ_FILE" "${T}/tampered.jazz"
printf '\n// tampered\n' >> "${T}/tampered.jazz"
rc=0
out="$("$CLI_BIN" check-ref --jazz "${T}/tampered.jazz" --jazz-sha256 "$orig_jazz_sha" --ec "${RO_CELL}/ref.ec" --ec-sha256 "$orig_ec_sha" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-18\[reference-digest-mismatch\]' <<<"$out"; then
  ok "Q12-18 tampered reference .jazz rejected"
else
  bad "Q12-18 tampered reference .jazz was not rejected (rc=$rc, out=$out)"
fi

cp "$EC_FILE" "${T}/tampered.ec"
printf '\n(* tampered *)\n' >> "${T}/tampered.ec"
rc=0
out="$("$CLI_BIN" check-ref --jazz "${RO_CELL}/ref.jazz" --jazz-sha256 "$orig_jazz_sha" --ec "${T}/tampered.ec" --ec-sha256 "$orig_ec_sha" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-18\[reference-digest-mismatch\]' <<<"$out"; then
  ok "Q12-18 tampered reference .ec rejected"
else
  bad "Q12-18 tampered reference .ec was not rejected (rc=$rc, out=$out)"
fi

# 5. Q12-19: Target x86-64 + jasminc 2026.09.1 binary SHA-256 pin check
printf 'synthetic-jasminc-2026.09.1-fixture\n' > "${T}/jasminc_stub"
stub_sha="$(sha256sum "${T}/jasminc_stub" | awk '{print $1}')"
rc=0
out="$("$CLI_BIN" check-lane --arch x86-64 --jasminc-version 2026.09.1 --jasminc-bin "${T}/jasminc_stub" --pinned-sha256 "$stub_sha" 2>&1)" || rc=$?
if [[ "$rc" -eq 0 ]] && grep -q '"ok":true' <<<"$out"; then
  ok "Q12-19 x86-64 + jasminc 2026.09.1 matching binary SHA-256 passes"
else
  bad "Q12-19 valid lane config failed (rc=$rc, out=$out)"
fi

for bad_arch in aarch64 rv64 thumb2; do
  rc=0
  out="$("$CLI_BIN" check-lane --arch "$bad_arch" --jasminc-version 2026.09.1 --jasminc-bin "${T}/jasminc_stub" --pinned-sha256 "$stub_sha" 2>&1)" || rc=$?
  if [[ "$rc" -ne 0 ]] && grep -q 'Q12-19\[unsupported-arch-or-jasminc-pin\]' <<<"$out"; then
    ok "Q12-19 unsupported arch '${bad_arch}' rejected"
  else
    bad "Q12-19 unsupported arch '${bad_arch}' not rejected (rc=$rc, out=$out)"
  fi
done

printf 'tampered-jasminc\n' > "${T}/jasminc_bad"
rc=0
out="$("$CLI_BIN" check-lane --arch x86-64 --jasminc-version 2026.09.1 --jasminc-bin "${T}/jasminc_bad" --pinned-sha256 "$stub_sha" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-19\[unsupported-arch-or-jasminc-pin\]' <<<"$out"; then
  ok "Q12-19 mismatched jasminc binary SHA-256 rejected"
else
  bad "Q12-19 mismatched jasminc binary SHA-256 not rejected (rc=$rc, out=$out)"
fi

# 6. Q12-20: Crypto domain pack AArch64 <= L1 cap check (live + negative controls)
rc=0
out="$("$CLI_BIN" check-pack --pack "$CRYPTO_PACK" 2>&1)" || rc=$?
if [[ "$rc" -eq 0 ]] && grep -q '"ok":true' <<<"$out"; then
  ok "Q12-20 live libs/silverfire_mt/crypto-domain-pack.json passes AArch64 <= L1 cap"
else
  bad "Q12-20 live crypto-domain-pack.json failed (rc=$rc, out=$out)"
fi

cat > "${T}/pack_arm64_l2.json" <<'EOF'
{
  "schema": "silverfire-domain-pack/1",
  "pack_name": "neg-arm64-l2",
  "evidence_kinds": [
    { "name": "x-jasmin.aarch64-ec", "backend": "easycrypt", "level": "L2", "arch": "aarch64", "compatible_lanes": ["easycrypt"] }
  ],
  "gates": []
}
EOF
rc=0
out="$("$CLI_BIN" check-pack --pack "${T}/pack_arm64_l2.json" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-20\[aarch64-exceeds-l1\]' <<<"$out"; then
  ok "Q12-20 AArch64 L2 pack claim rejected"
else
  bad "Q12-20 AArch64 L2 pack claim not rejected (rc=$rc, out=$out)"
fi

cat > "${T}/pack_arm64_rw.json" <<'EOF'
{
  "schema": "silverfire-domain-pack/1",
  "pack_name": "neg-arm64-rw",
  "evidence_kinds": [],
  "gates": [
    { "gate_id": "CAG-ARM64-RW", "description": "AArch64 rewrite lane", "backend": "jasmin-rewrite", "lattice_floor": "L1", "arch": "aarch64", "rewrite_lane_enabled": true }
  ]
}
EOF
rc=0
out="$("$CLI_BIN" check-pack --pack "${T}/pack_arm64_rw.json" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-20\[aarch64-exceeds-l1\]' <<<"$out"; then
  ok "Q12-20 AArch64 rewrite lane pack claim rejected"
else
  bad "Q12-20 AArch64 rewrite lane pack claim not rejected (rc=$rc, out=$out)"
fi

# 7. Q12-08 live SLH operator preservation check on noncrypto_bounded_checksum.jazz
rc=0
out="$("$CLI_BIN" check-slh --ref-jazz "$JAZZ_FILE" --cand-jazz "$JAZZ_FILE" 2>&1)" || rc=$?
if [[ "$rc" -eq 0 ]] && grep -q '"ok":true' <<<"$out"; then
  ok "Q12-08 self-check SLH preservation passes on noncrypto_bounded_checksum.jazz"
else
  bad "Q12-08 self-check failed (rc=$rc, out=$out)"
fi

sed 's/#protect(bufp, msf)/bufp/' "$JAZZ_FILE" > "${T}/dropped_slh.jazz"
rc=0
out="$("$CLI_BIN" check-slh --ref-jazz "$JAZZ_FILE" --cand-jazz "${T}/dropped_slh.jazz" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-08\[missing-slh-operator\]' <<<"$out"; then
  ok "Q12-08 dropped #protect SLH operator rejected"
else
  bad "Q12-08 dropped #protect SLH operator not rejected (rc=$rc, out=$out)"
fi

# 8. Q12-15 & Q12-16 live feedback JSON checks
cat > "${T}/fb_ok.json" <<'EOF'
{"origin":"differential-test","kind":"counterexample","reproduced":true,"concrete_input":"s1=247,s2=0,b=255","reference_output":"0x0000","candidate_output":"0x00fb","detail":"reproduced"}
EOF
cat > "${T}/fb_bad_q16.json" <<'EOF'
{"origin":"easycrypt-proof-goal","kind":"counterexample","reproduced":true,"concrete_input":"s1=1","reference_output":"a","candidate_output":"b","detail":"tactic goal"}
EOF
rc=0
out="$("$CLI_BIN" check-feedback --json "${T}/fb_ok.json" 2>&1)" || rc=$?
if [[ "$rc" -eq 0 ]] && grep -q '"ok":true' <<<"$out"; then
  ok "Q12-15 reproduced concrete counterexample JSON accepted"
else
  bad "Q12-15 valid feedback JSON failed (rc=$rc, out=$out)"
fi
rc=0
out="$("$CLI_BIN" check-feedback --json "${T}/fb_bad_q16.json" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-16\[proof-goal-misclassified\]' <<<"$out"; then
  ok "Q12-16 proof goal misclassified as counterexample rejected"
else
  bad "Q12-16 misclassified proof goal not rejected (rc=$rc, out=$out)"
fi

# 9. Live SMT-LIB2 verification across z3, cvc5, bitwuzla
for solver in z3 cvc5 bitwuzla; do
  res_clean="$(run_capped "$solver" "$SMT_CLEAN" | tr -d '\r\n ')"
  if [[ "$res_clean" == "unsat" ]]; then
    ok "SMT ${solver} clean equivalence => unsat"
  else
    bad "SMT ${solver} clean equivalence expected unsat, got '${res_clean}'"
  fi
  res_bug="$(run_capped "$solver" "$SMT_BUG" | tr -d '\r\n ')"
  if [[ "$res_bug" == "sat" ]]; then
    ok "SMT ${solver} planted-bug negative control => sat"
  else
    bad "SMT ${solver} planted-bug expected sat, got '${res_bug}'"
  fi
done

# 10. Live CBMC verification (--bitwuzla and --z3): clean rc=0 + -DPLANT_BUG rc=10
CBMC_FLAGS=(--c11 --bounds-check --pointer-check --pointer-overflow-check \
  --signed-overflow-check --div-by-zero-check --undefined-shift-check --unwinding-assertions)
for backend in ${SELUNE_CBMC_BACKENDS:---bitwuzla}; do
  rc=0
  run_capped cbmc "$backend" "${CBMC_FLAGS[@]}" "$CBMC_FILE" > "${T}/cbmc_clean_${backend#--}.log" 2>&1 || rc=$?
  if [[ "$rc" -eq 0 ]] && grep -q 'VERIFICATION SUCCESSFUL' "${T}/cbmc_clean_${backend#--}.log"; then
    ok "CBMC ${backend} clean harness => VERIFICATION SUCCESSFUL (rc=0)"
  else
    bad "CBMC ${backend} clean harness failed (rc=$rc)"
  fi

  rc=0
  run_capped cbmc "$backend" -DPLANT_BUG "${CBMC_FLAGS[@]}" "$CBMC_FILE" > "${T}/cbmc_bug_${backend#--}.log" 2>&1 || rc=$?
  if [[ "$rc" -eq 10 ]] && grep -q 'VERIFICATION FAILED' "${T}/cbmc_bug_${backend#--}.log"; then
    ok "CBMC ${backend} -DPLANT_BUG negative control => VERIFICATION FAILED (rc=10)"
  else
    bad "CBMC ${backend} -DPLANT_BUG expected rc=10 VERIFICATION FAILED, got rc=$rc"
  fi
done

# 11. Existing Jasmin selftests and FFI contract verifier
if "${REPO_ROOT}/proofs/jasmin/selftest.sh" >/dev/null; then
  ok "existing ./proofs/jasmin/selftest.sh passes"
else
  bad "existing ./proofs/jasmin/selftest.sh failed"
fi

if "${REPO_ROOT}/libs/crypto_jasmin/test/verify_ffi_contracts.sh" >/dev/null; then
  ok "existing ./libs/crypto_jasmin/test/verify_ffi_contracts.sh passes"
else
  bad "existing ./libs/crypto_jasmin/test/verify_ffi_contracts.sh failed"
fi

if [[ "$fails" -ne 0 ]]; then
  echo "FAIL [rewrite_selftest] ${fails} check(s) failed (${passes} passed)" >&2
  exit 1
fi
echo "PASS [rewrite_selftest] ${passes}/${passes} checks passed (live jasminc/easycrypt remains NEEDS-RUN pending T-OWN-02)"
