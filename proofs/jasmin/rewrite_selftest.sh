#!/usr/bin/env bash
# Silverfire v1.0.0 T15 Stage 5/6 Jasmin Rewrite Gate Self-Test (W4-06 honest boundary).
# Pure bash (ZERO Python, ZERO fake compiler stubs).
#
# Explicitly separates:
#   Section A [installed-tool:rewrite_gate_cli]:
#     - <= 200-line non-crypto .jazz harness check + SLH operators (Q12-08)
#     - OS read-only checker-cell permission & write-denial probe (Q12-17)
#     - Frozen reference .jazz/.ec digest verification & tamper rejection (Q12-18)
#     - x86-64 + jasminc 2026.09.1 binary SHA-256 negative controls against toolchain.lock (Q12-19)
#     - Crypto pack AArch64 L1 cap check against live crypto-domain-pack.json (Q12-20)
#     - Mandatory candidate .s diff-instr check (Q12-14)
#     - Search feedback Q12-15/Q12-16 JSON validation
#   Section B [installed-tool:model-checks] (independent C/SMT controls ONLY;
#     NEVER substitutes for live Jasmin/EasyCrypt execution):
#     - z3, cvc5, bitwuzla SMT-LIB2 clean (unsat) + planted-bug (sat)
#     - CBMC (--bitwuzla / --z3) clean + -DPLANT_BUG negative control
#   Section C [installed-tool:repo-hygiene]:
#     - Existing ./proofs/jasmin/selftest.sh and ./libs/crypto_jasmin/test/verify_ffi_contracts.sh
#   Section D [NEEDS-RUN:unavailable-jasmin-easycrypt]:
#     - Live jasminc 2026.09.1, jasmin-ct (--doit/--sct), jasmin-checksafety,
#       jasmin2ec extraction, and EasyCrypt equivalence proof execution remain
#       strictly NEEDS-RUN pending owner hold T-OWN-02 (T15b).
set -euo pipefail

export LC_ALL=C
export PATH="$HOME/.elan/bin:${MOON_HOME:-$HOME/.moon}/bin:$HOME/.local/bin:$PATH"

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

# 5. Q12-19 [installed-tool:rewrite_gate_cli]: Pin-check negative controls (ZERO fake jasminc stubs!)
# Extract pinned jasminc SHA-256 from toolchain.lock for real fail-closed negative controls.
LOCK_JASMINC_SHA="$(awk -F'"' '/^jasminc_binary_sha256_linux_x86_64[[:space:]]*=/{print $2; exit}' "${REPO_ROOT}/toolchain.lock")"
if [[ ! "$LOCK_JASMINC_SHA" =~ ^[0-9a-f]{64}$ ]]; then
  bad "failed to read pinned jasminc SHA-256 from toolchain.lock"
else
  rc=0
  out="$("$CLI_BIN" check-lane --arch x86-64 --jasminc-version 2026.09.1 --jasminc-bin "${T}/nonexistent_jasminc" --pinned-sha256 "$LOCK_JASMINC_SHA" 2>&1)" || rc=$?
  if [[ "$rc" -ne 0 ]] && grep -q 'Q12-19\[unsupported-arch-or-jasminc-pin\]' <<<"$out"; then
    ok "[installed-tool:rewrite_gate_cli] Q12-19 missing jasminc binary rejected fail-closed"
  else
    bad "Q12-19 missing jasminc binary was not rejected (rc=$rc, out=$out)"
  fi

  for bad_arch in aarch64 rv64 thumb2; do
    rc=0
    out="$("$CLI_BIN" check-lane --arch "$bad_arch" --jasminc-version 2026.09.1 --jasminc-bin "$CLI_BIN" --pinned-sha256 "$LOCK_JASMINC_SHA" 2>&1)" || rc=$?
    if [[ "$rc" -ne 0 ]] && grep -q 'Q12-19\[unsupported-arch-or-jasminc-pin\]' <<<"$out"; then
      ok "[installed-tool:rewrite_gate_cli] Q12-19 unsupported arch '${bad_arch}' rejected"
    else
      bad "Q12-19 unsupported arch '${bad_arch}' not rejected (rc=$rc, out=$out)"
    fi
  done

  rc=0
  out="$("$CLI_BIN" check-lane --arch x86-64 --jasminc-version 2026.09.1 --jasminc-bin "$CLI_BIN" --pinned-sha256 "$LOCK_JASMINC_SHA" 2>&1)" || rc=$?
  if [[ "$rc" -ne 0 ]] && grep -q 'Q12-19\[unsupported-arch-or-jasminc-pin\]' <<<"$out"; then
    ok "[installed-tool:rewrite_gate_cli] Q12-19 mismatched binary SHA-256 against toolchain.lock rejected"
  else
    bad "Q12-19 mismatched binary SHA-256 was not rejected (rc=$rc, out=$out)"
  fi
fi

# 5b. Q12-14 [installed-tool:rewrite_gate_cli]: Mandatory --cand-asm on diff-instr
rc=0
out="$("$CLI_BIN" diff-instr --ref-jazz "$JAZZ_FILE" --cand-jazz "$JAZZ_FILE" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-14\[missing-candidate-asm\]' <<<"$out"; then
  ok "[installed-tool:rewrite_gate_cli] Q12-14 diff-instr rejects omitted --cand-asm"
else
  bad "Q12-14 diff-instr did not reject omitted --cand-asm (rc=$rc, out=$out)"
fi
cat > "${T}/ref.s" <<'EOF'
.text
.globl f
f:
  movq %rsi, %rax
  addq %rdx, %rax
  ret
EOF
cat > "${T}/cand_new.s" <<'EOF'
.text
.globl f
f:
  movq %rsi, %rax
  vpaddq %xmm0, %xmm1, %xmm2
  ret
EOF
rc=0
out="$("$CLI_BIN" diff-instr --ref-jazz "$JAZZ_FILE" --cand-jazz "$JAZZ_FILE" --ref-asm "${T}/ref.s" --cand-asm "${T}/cand_new.s" 2>&1)" || rc=$?
if [[ "$rc" -eq 0 ]] && grep -q '"VPADDQ"' <<<"$out"; then
  ok "[installed-tool:rewrite_gate_cli] Q12-14 diff-instr detects new VPADDQ instruction from mandatory .s"
else
  bad "Q12-14 diff-instr failed to detect VPADDQ (rc=$rc, out=$out)"
fi

# 6. Q12-20 [installed-tool:rewrite_gate_cli]: Crypto domain pack AArch64 <= L1 cap check (live + separate negative controls)
rc=0
out="$("$CLI_BIN" check-pack --pack "$CRYPTO_PACK" 2>&1)" || rc=$?
if [[ "$rc" -eq 0 ]] && grep -q '"ok":true' <<<"$out"; then
  ok "[installed-tool:rewrite_gate_cli] Q12-20 live libs/silverfire_mt/crypto-domain-pack.json passes AArch64 <= L1 cap"
else
  bad "Q12-20 live crypto-domain-pack.json failed (rc=$rc, out=$out)"
fi

cat > "${T}/pack_arm64_lane_id_rw.json" <<'EOF'
{
  "schema": "silverfire-domain-pack/1",
  "pack_name": "neg-arm64-lane-id-rw",
  "jasmin_lanes": [
    { "lane_id": "rewrite", "arch": "aarch64", "level": "L1", "enabled": true }
  ]
}
EOF
rc=0
out="$("$CLI_BIN" check-pack --pack "${T}/pack_arm64_lane_id_rw.json" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-20\[aarch64-rewrite-lane-forbidden\]' <<<"$out"; then
  ok "[installed-tool:rewrite_gate_cli] Q12-20 jasmin_lanes aarch64 L1 lane_id=rewrite rejected"
else
  bad "Q12-20 jasmin_lanes aarch64 L1 lane_id=rewrite not rejected (rc=$rc, out=$out)"
fi

cat > "${T}/pack_arm64_compat_l2.json" <<'EOF'
{
  "schema": "silverfire-domain-pack/1",
  "pack_name": "neg-arm64-compat-l2",
  "evidence_kinds": [
    { "name": "x-ecdsa.mt-stage5-ec", "backend": "easycrypt", "level": "L2", "compatible_lanes": ["jasmin-aarch64"] }
  ],
  "gates": []
}
EOF
rc=0
out="$("$CLI_BIN" check-pack --pack "${T}/pack_arm64_compat_l2.json" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-20\[aarch64-level-cap-exceeded\]' <<<"$out"; then
  ok "[installed-tool:rewrite_gate_cli] Q12-20 evidence_kinds L2 compatible_lanes=[jasmin-aarch64] rejected"
else
  bad "Q12-20 evidence_kinds L2 compatible_lanes=[jasmin-aarch64] not rejected (rc=$rc, out=$out)"
fi

cat > "${T}/pack_arm64_target_l2.json" <<'EOF'
{
  "schema": "silverfire-domain-pack/1",
  "pack_name": "neg-arm64-target-l2",
  "targets": [
    { "arch": "aarch64", "max_level": "L2", "rewrite_lane_enabled": false }
  ]
}
EOF
rc=0
out="$("$CLI_BIN" check-pack --pack "${T}/pack_arm64_target_l2.json" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-20\[aarch64-level-cap-exceeded\]' <<<"$out"; then
  ok "[installed-tool:rewrite_gate_cli] Q12-20 aarch64 L2 target rejected"
else
  bad "Q12-20 aarch64 L2 target not rejected (rc=$rc, out=$out)"
fi

cat > "${T}/pack_arm64_ceiling_l2.json" <<'EOF'
{
  "schema": "silverfire-domain-pack/1",
  "pack_name": "neg-arm64-ceiling-l2",
  "targets": [
    { "arch": "aarch64", "ceiling": "L2" }
  ]
}
EOF
rc=0
out="$("$CLI_BIN" check-pack --pack "${T}/pack_arm64_ceiling_l2.json" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-20\[aarch64-level-cap-exceeded\]' <<<"$out"; then
  ok "[installed-tool:rewrite_gate_cli] Q12-20 aarch64 ceiling=L2 target rejected"
else
  bad "Q12-20 aarch64 ceiling=L2 target not rejected (rc=$rc, out=$out)"
fi

cat > "${T}/pack_arm64_contra_rw.json" <<'EOF'
{
  "schema": "silverfire-domain-pack/1",
  "pack_name": "neg-arm64-contra-rw",
  "rewrite_lanes": [
    { "arch": "aarch64", "level": "L1", "enabled": false, "rewrite_lane_enabled": true }
  ]
}
EOF
rc=0
out="$("$CLI_BIN" check-pack --pack "${T}/pack_arm64_contra_rw.json" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-20\[aarch64-rewrite-lane-forbidden\]' <<<"$out"; then
  ok "[installed-tool:rewrite_gate_cli] Q12-20 aarch64 contradictory enabled=false + rewrite_lane_enabled=true rejected"
else
  bad "Q12-20 aarch64 contradictory enabled=false + rewrite_lane_enabled=true not rejected (rc=$rc, out=$out)"
fi

# 7. Q12-08 live SLH operator preservation check on noncrypto_bounded_checksum.jazz
rc=0
out="$("$CLI_BIN" check-slh --ref-jazz "$JAZZ_FILE" --cand-jazz "$JAZZ_FILE" 2>&1)" || rc=$?
if [[ "$rc" -eq 0 ]] && grep -q '"ok":true' <<<"$out"; then
  ok "[installed-tool:rewrite_gate_cli] Q12-08 self-check SLH preservation passes on noncrypto_bounded_checksum.jazz"
else
  bad "Q12-08 self-check failed (rc=$rc, out=$out)"
fi

sed 's/#protect(bufp, msf)/bufp/' "$JAZZ_FILE" > "${T}/dropped_slh.jazz"
rc=0
out="$("$CLI_BIN" check-slh --ref-jazz "$JAZZ_FILE" --cand-jazz "${T}/dropped_slh.jazz" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-08\[missing-slh-operator\]' <<<"$out"; then
  ok "[installed-tool:rewrite_gate_cli] Q12-08 dropped #protect SLH operator rejected"
else
  bad "Q12-08 dropped #protect SLH operator not rejected (rc=$rc, out=$out)"
fi

# 8. Q12-15 & Q12-16 [installed-tool:rewrite_gate_cli]: Bound counterexample & proof-goal feedback checks
cat > "${T}/fb_bad_unparseable.json" <<'EOF'
{"origin":"differential-test","kind":"counterexample","reproduced":true,"concrete_input":"not an input","reference_output":"yes","candidate_output":"no","detail":"fake"}
EOF
cat > "${T}/fb_bad_unbound.json" <<'EOF'
{"origin":"differential-test","kind":"counterexample","reproduced":true,"input_hex":"f700ff","ref_output_hex":"0000","cand_output_hex":"00fb","detail":"no replay receipt"}
EOF
cat > "${T}/fb_bad_q16.json" <<'EOF'
{"origin":"easycrypt-proof-goal","kind":"counterexample","reproduced":true,"input_hex":"f700ff","ref_output_hex":"0000","cand_output_hex":"00fb","detail":"tactic goal"}
EOF
cat > "${T}/fb_ok_diag.json" <<'EOF'
{"origin":"easycrypt-proof-goal","kind":"diagnostic","reproduced":false,"input_hex":"","ref_output_hex":"","cand_output_hex":"","detail":"unclosed subgoal"}
EOF

rc=0
out="$("$CLI_BIN" check-feedback --json "${T}/fb_bad_unparseable.json" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-15\[unparseable-counterexample-input\]' <<<"$out"; then
  ok "[installed-tool:rewrite_gate_cli] Q12-15 unparseable counterexample (not an input/yes/no) rejected"
else
  bad "Q12-15 unparseable counterexample not rejected (rc=$rc, out=$out)"
fi

rc=0
out="$("$CLI_BIN" check-feedback --json "${T}/fb_bad_unbound.json" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-15\[missing-replay-binding\]' <<<"$out"; then
  ok "[installed-tool:rewrite_gate_cli] Q12-15 unbound hex counterexample without replay receipt rejected"
else
  bad "Q12-15 unbound hex counterexample not rejected (rc=$rc, out=$out)"
fi

rc=0
out="$("$CLI_BIN" check-feedback --json "${T}/fb_bad_q16.json" 2>&1)" || rc=$?
if [[ "$rc" -ne 0 ]] && grep -q 'Q12-16\[proof-goal-misclassified\]' <<<"$out"; then
  ok "[installed-tool:rewrite_gate_cli] Q12-16 proof goal misclassified as counterexample rejected"
else
  bad "Q12-16 misclassified proof goal not rejected (rc=$rc, out=$out)"
fi

rc=0
out="$("$CLI_BIN" check-feedback --json "${T}/fb_ok_diag.json" 2>&1)" || rc=$?
if [[ "$rc" -eq 0 ]] && grep -q '"ok":true' <<<"$out"; then
  ok "[installed-tool:rewrite_gate_cli] Q12-16 proof goal properly classified as diagnostic accepted"
else
  bad "Q12-16 valid diagnostic feedback JSON failed (rc=$rc, out=$out)"
fi

# 9. Section B [installed-tool:model-checks]: Live SMT-LIB2 verification across z3, cvc5, bitwuzla
# NOTE: Independent model controls only; does NOT discharge live Jasmin/EasyCrypt execution.
for solver in z3 cvc5 bitwuzla; do
  res_clean="$(run_capped "$solver" "$SMT_CLEAN" | tr -d '\r\n ')"
  if [[ "$res_clean" == "unsat" ]]; then
    ok "[installed-tool:model-checks] SMT ${solver} clean equivalence => unsat"
  else
    bad "SMT ${solver} clean equivalence expected unsat, got '${res_clean}'"
  fi
  res_bug="$(run_capped "$solver" "$SMT_BUG" | tr -d '\r\n ')"
  if [[ "$res_bug" == "sat" ]]; then
    ok "[installed-tool:model-checks] SMT ${solver} planted-bug negative control => sat"
  else
    bad "SMT ${solver} planted-bug expected sat, got '${res_bug}'"
  fi
done

# 10. Section B [installed-tool:model-checks]: Live CBMC verification (--bitwuzla / --z3)
CBMC_FLAGS=(--c11 --bounds-check --pointer-check --pointer-overflow-check \
  --signed-overflow-check --div-by-zero-check --undefined-shift-check --unwinding-assertions)
for backend in ${SELUNE_CBMC_BACKENDS:---bitwuzla}; do
  rc=0
  run_capped cbmc "$backend" "${CBMC_FLAGS[@]}" "$CBMC_FILE" > "${T}/cbmc_clean_${backend#--}.log" 2>&1 || rc=$?
  if [[ "$rc" -eq 0 ]] && grep -q 'VERIFICATION SUCCESSFUL' "${T}/cbmc_clean_${backend#--}.log"; then
    ok "[installed-tool:model-checks] CBMC ${backend} clean harness => VERIFICATION SUCCESSFUL (rc=0)"
  else
    bad "CBMC ${backend} clean harness failed (rc=$rc)"
  fi

  rc=0
  run_capped cbmc "$backend" -DPLANT_BUG "${CBMC_FLAGS[@]}" "$CBMC_FILE" > "${T}/cbmc_bug_${backend#--}.log" 2>&1 || rc=$?
  if [[ "$rc" -eq 10 ]] && grep -q 'VERIFICATION FAILED' "${T}/cbmc_bug_${backend#--}.log"; then
    ok "[installed-tool:model-checks] CBMC ${backend} -DPLANT_BUG negative control => VERIFICATION FAILED (rc=10)"
  else
    bad "CBMC ${backend} -DPLANT_BUG expected rc=10 VERIFICATION FAILED, got rc=$rc"
  fi
done

# 11. Section C [installed-tool:repo-hygiene]: Existing Jasmin selftests and FFI contract verifier
if "${REPO_ROOT}/proofs/jasmin/selftest.sh" >/dev/null; then
  ok "[installed-tool:repo-hygiene] existing ./proofs/jasmin/selftest.sh passes"
else
  bad "existing ./proofs/jasmin/selftest.sh failed"
fi

if "${REPO_ROOT}/libs/crypto_jasmin/test/verify_ffi_contracts.sh" >/dev/null; then
  ok "[installed-tool:repo-hygiene] existing ./libs/crypto_jasmin/test/verify_ffi_contracts.sh passes"
else
  bad "existing ./libs/crypto_jasmin/test/verify_ffi_contracts.sh failed"
fi

# 12. Section D [NEEDS-RUN:unavailable-jasmin-easycrypt]: Explicit honest disclosure
for tool in jasminc jasmin-ct jasmin-checksafety jasmin2ec easycrypt; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "NEEDS-RUN [unavailable-jasmin-easycrypt] ${tool} is not installed on host (owner hold T-OWN-02; zero stub credit)"
  fi
done

if [[ "$fails" -ne 0 ]]; then
  echo "FAIL [rewrite_selftest] ${fails} check(s) failed (${passes} passed)" >&2
  exit 1
fi
echo "PASS [rewrite_selftest] ${passes}/${passes} installed-tool CLI/model/hygiene checks passed; live jasminc/jasmin-ct/jasmin-checksafety/jasmin2ec/easycrypt remain NEEDS-RUN (T-OWN-02)"
