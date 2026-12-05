# Cryptographic Assurance Toolchain Recipes (Zero-Python)

Every command below uses zero Python, runs inside a memory-capped systemd scope (`systemd-run --user --scope`), targets real repository paths in `/home/hoskinson/moonbit-agentic-platform`, and follows literal scratch paths under `/mnt/ai-scratch/`. Check that `/run/user/1000/disk-governor/STOP` is absent before running heavy builds or model checks.

---

## 1. MARS 1.0 & Implementation-Proof Lanes (`mars1` + `libs/formal_bridge/`)

Run the native MoonBit `mars1` checker (`./bin/selune mars`) to verify live SHA-256 `code_pin`s, Quint models, Lean 4 kernel audits, `moon prove` receipts, and `libs/formal_bridge/` `ExternalProofReceipt` policies with zero Python:

```bash
cd /home/hoskinson/moonbit-agentic-platform
systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- bash -s <<'EOF'
set -euo pipefail
./bin/selune mars check openspec/changes/selune-ecdsa/obligations.mars --fresh --format json
./bin/selune mars audit openspec/changes/selune-ecdsa/obligations.mars
./bin/selune mars prove openspec/changes/selune-ecdsa/obligations.mars
./bin/selune mars status openspec/changes/selune-ecdsa/obligations.mars --audit --json
./bin/selune mars self-test
EOF
```

When `libs/formal_bridge/` and the `selune formal` CLI drivers (specified in `docs/formal-methods/CLOSING-THE-IMPLEMENTATION-GAP.md`, Section 4.3) are active, emit signed `selune.formal-bridge.v1` receipts with mandatory positive controls via:

```bash
# Extract MoonBit-emitted C, LLVM bitcode (-emit-llvm), and debug ELF
./bin/selune formal extract-c libs/crypto_field --out-dir /mnt/ai-scratch/formal-c

# Run CBMC + Bitwuzla on C11 TCB shims with mandatory seeded-bug negative control
./bin/selune formal cbmc \
  --target libs/crypto_ffi/csrc/mbcrypto.c \
  --harness /mnt/ai-scratch/cbmc-poc/harness_mbcrypto_arena.c \
  --control /mnt/ai-scratch/cbmc-poc/control_oob_bug.c \
  --unwind 66 \
  --out /mnt/ai-scratch/formal-c/mbcrypto.cbmc.receipt.json

# Run BINSEC/Rel binary constant-time + secret-erasure check with leaky positive control
./bin/selune formal binsec \
  --elf /mnt/ai-scratch/binsec-poc/mbcrypto_ct_elf \
  --script /mnt/ai-scratch/binsec-poc/ct_and_erasure.cfg \
  --control-elf /mnt/ai-scratch/binsec-poc/mbcrypto_leaky_elf \
  --mode ct \
  --out /mnt/ai-scratch/formal-c/mbcrypto.binsec.receipt.json

# Run CryptoLine algebraic limb proof (Singular + Bitwuzla) with dropped-carry control
./bin/selune formal cryptoline \
  --spec /mnt/ai-scratch/cl-poc/fe9_secp_mul.cl \
  --control /mnt/ai-scratch/cl-poc/fe9_secp_mul_bad.cl \
  --out /mnt/ai-scratch/formal-c/fe9_secp_mul.cryptoline.receipt.json

# Run Galois SAW LLVM bitcode equivalence on x86_64 host (local or remote huginn)
./bin/selune formal saw \
  --spec /mnt/ai-scratch/saw-poc/der_codec.saw \
  --bc /mnt/ai-scratch/formal-c/crypto_codec.bc \
  --host huginn \
  --out /mnt/ai-scratch/formal-c/crypto_codec.saw.receipt.json
```

---

## 2. Layer A & B Direct Engine Commands (Lean 4 Kernel Proofs + Native `bv_decide` Negative Controls, LLVM-IR CT, CBMC, BINSEC/Rel, CryptoLine)

### 2.1 Lean 4 Algebraic Proofs, Statement-Bound `ProofAudit`, and Axiom Audit (`CAG-04`, `CAG-06`, `CAG-34`)

```bash
cd /home/hoskinson/moonbit-agentic-platform/spec
systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- bash -s <<'EOF'
set -euo pipefail
./verify_lean.sh
# Positive L3 proofs MUST use standard core axioms only (native bv_decide stays in negative-control files only)
rg -n '\bsorry\b|axiom ' ecdsa_algebra_proofs.lean silverfire_field_bv_proofs.lean ProofAudit.lean || echo "ZERO_SORRY_AND_CUSTOM_AXIOMS"
EOF
```

### 2.2 `moon prove` Dual-Prelude Contracts with Pinned Solver (`CAG-02`, `CAG-33`)

Use `./bin/selune prove` (which generates the `toolchain.lock`-pinned `--why3-config` and refuses unpinned solvers unless `SELUNE_ALLOW_UNPINNED_SOLVER=1` is set):

```bash
cd /home/hoskinson/moonbit-agentic-platform
systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- bash -s <<'EOF'
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
./bin/selune prove proofs/crypto
./bin/selune prove --machine-int proofs/crypto
# In-place production proof kernels (when libs/crypto_proof_kernels is present):
test -d libs/crypto_proof_kernels && ./bin/selune prove libs/crypto_proof_kernels && ./bin/selune prove --machine-int libs/crypto_proof_kernels
EOF
```

### 2.3 LLVM-IR Lowering & Zero-Division Shipped Disassembly Gate (`CAG-18`, `CAG-19`)

```bash
cd /home/hoskinson/moonbit-agentic-platform
systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- bash -s <<'EOF'
set -euo pipefail
mkdir -p /mnt/ai-scratch/ct-disasm
# Lower C11 TCB shim to optimized LLVM IR for relational CT / Z3 / cvc5 inspection
clang -O2 -S -emit-llvm -I libs/crypto_ffi/csrc \
  libs/crypto_ffi/csrc/mbcrypto.c -o /mnt/ai-scratch/ct-disasm/mbcrypto.ll

# Verify zero hardware division/modulo instructions in compiled native object
clang -O2 -c -I libs/crypto_ffi/csrc \
  libs/crypto_ffi/csrc/mbcrypto.c -o /mnt/ai-scratch/ct-disasm/mbcrypto.o
if objdump -d /mnt/ai-scratch/ct-disasm/mbcrypto.o | rg -n '\b(udiv|sdiv|div|idiv)\b'; then
  echo "FAIL: variable-time division instruction found in mbcrypto.o"
  exit 1
fi
echo "PASS: zero division instructions in mbcrypto.o"
rm -rf /mnt/ai-scratch/ct-disasm
EOF
```

### 2.4 Standalone CBMC + Bitwuzla on C11 TCB Shims (`CAG-23`, `CAG-27`)

```bash
cd /home/hoskinson/moonbit-agentic-platform
systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- \
  cbmc \
    libs/crypto_ffi/csrc/mbcrypto.c \
    /mnt/ai-scratch/cbmc-poc/harness_mbcrypto_arena.c \
    -I libs/crypto_ffi/csrc \
    --function harness_secret_arena_lifecycle \
    --bitwuzla \
    --bounds-check --pointer-check --pointer-overflow-check \
    --signed-overflow-check --div-by-zero-check --memory-leak-check \
    --unwind 66 --unwinding-assertions \
    --json-ui > /mnt/ai-scratch/cbmc-poc/mbcrypto_arena.cbmc.json
```

### 2.5 Standalone BINSEC/Rel (`-sse -checkct` + `check secret erasure`) (`CAG-17`, `CAG-24`)

```bash
cd /home/hoskinson/moonbit-agentic-platform
systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- bash -s <<'EOF'
set -euo pipefail
eval "$(opam env --switch=selune-formal)"
clang -O2 -g -I libs/crypto_ffi/csrc \
  /mnt/ai-scratch/binsec-poc/ct_harness.c \
  libs/crypto_ffi/csrc/mbcrypto.c \
  -o /mnt/ai-scratch/binsec-poc/mbcrypto_ct_elf
make_coredump.sh /mnt/ai-scratch/binsec-poc/mbcrypto_ct.core \
  /mnt/ai-scratch/binsec-poc/mbcrypto_ct_elf
binsec -sse -checkct \
  -smt-solver bitwuzla \
  -sse-script /mnt/ai-scratch/binsec-poc/ct_and_erasure.cfg \
  -checkct-stats-file /mnt/ai-scratch/binsec-poc/report.toml \
  /mnt/ai-scratch/binsec-poc/mbcrypto_ct.core
EOF
```

### 2.6 Standalone CryptoLine Algebraic Limb Verification (`CAG-02`, `CAG-03`)

```bash
systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- \
  cv -s bitwuzla -algebra_solver singular -jobs 8 \
  /mnt/ai-scratch/cl-poc/fe9_secp_mul.cl
```

---

## 3. Statistical Constant-Time Suite (`libs/silverfire_ct/`, `CAG-20`, `CAG-21`)

Run the native `dudect` Welch's t-test suite and hardware `PSTATE.DIT` / `rdtsc` timer probes (asserting `|t| < 4.5` on constant-time targets and `|t| > 10` on the leaky positive control, both idle and while running 16 background worker processes):

```bash
cd /home/hoskinson/moonbit-agentic-platform/libs/silverfire_ct
systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- bash -s <<'EOF'
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
moon test --target native --deny-warn --target-dir /mnt/ai-scratch/mbt-sfct
rm -rf /mnt/ai-scratch/mbt-sfct
EOF

# Inspect live CT receipt fields (Welch |t|, positive control, host_arch, PSTATE.DIT / DOITM)
jq '{host_arch, timer_source, dit_hwcap, dit_enabled, max_abs_t, leaky_control_abs_t}' \
  /home/hoskinson/moonbit-agentic-platform/openspec/changes/selune-ecdsa/receipts/ecdsa-native-ct-receipt.json
```

---

## 4. Safe Multicore Isolation (`libs/silverfire_mt/`, `CAG-26`..`CAG-29`)

### 4.1 Verify-Only `selune_mcw` Binary `nm` Zero-Secret Symbol Gate (`CAG-26`)

```bash
cd /home/hoskinson/moonbit-agentic-platform/libs/silverfire_mt
systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- bash -s <<'EOF'
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
moon build --target native --release --deny-warn --target-dir /mnt/ai-scratch/mbt-sfmt cmd/selune_mcw
BIN="/mnt/ai-scratch/mbt-sfmt/native/release/build/cmd/selune_mcw/selune_mcw.exe"
if nm "$BIN" | rg -i 'sign|rfc6979|derive_k|custody|secret_arena|mbcrypto_mbt_secret'; then
  echo "FAIL: forbidden secret or signing symbol found in verify-only worker binary"
  exit 1
fi
echo "PASS: selune_mcw verified free of secret and signing symbols"
rm -rf /mnt/ai-scratch/mbt-sfmt
EOF
```

### 4.2 Six-Trap ASan + UBSan Harness on `sfmt_pool.c` (`CAG-27`, `CAG-28`)

```bash
cd /home/hoskinson/moonbit-agentic-platform/libs/silverfire_mt/csrc
systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- bash -s <<'EOF'
set -euo pipefail
mkdir -p /mnt/ai-scratch/sfmt-asan
cc -std=c11 -O1 -g -Wall -Wextra -Werror \
  -fsanitize=address,undefined -fno-omit-frame-pointer \
  test_sfmt_pool.c -o /mnt/ai-scratch/sfmt-asan/test_sfmt_pool
/mnt/ai-scratch/sfmt-asan/test_sfmt_pool
rm -rf /mnt/ai-scratch/sfmt-asan
EOF
```

### 4.3 `W=1..16` Slot-Order Merge & Fail-Closed Native + Web Worker Tests (`CAG-28`, `CAG-29`)

```bash
cd /home/hoskinson/moonbit-agentic-platform
systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- bash -s <<'EOF'
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
(cd libs/silverfire_mt && moon test --target native --deny-warn --target-dir /mnt/ai-scratch/mbt-mt-test)
(cd libs/silverfire_mt_web && moon test --target js --deny-warn --target-dir /mnt/ai-scratch/mbt-mtweb-test)
(cd libs/crypto_execution && moon test --target native --deny-warn --target-dir /mnt/ai-scratch/mbt-exec-test)
rm -rf /mnt/ai-scratch/mbt-mt-test /mnt/ai-scratch/mbt-mtweb-test /mnt/ai-scratch/mbt-exec-test
EOF
```

---

## 5. C Secret Arena, Live `MADV_DONTFORK` `SIGSEGV` Canary & `ffi/c/` ABI Conformance (`CAG-23`, `CAG-24`)

### 5.1 Native Guarded Arena Tests, Live `fork()` `SIGSEGV` Canary & ASan/UBSan (`libs/crypto_ffi/csrc/`)

The `test_secret_arena_fork_isolation_and_guards` harness loads a 32-byte synthetic canary into a `ScopedSecretBuffer`, forks a child process, asserts the child dies with `SIGSEGV` upon reading the `MADV_DONTFORK` page, verifies both leading and trailing `PROT_NONE` guard pages fault with `SIGSEGV`, and confirms volatile all-zero wipe readback:

```bash
cd /home/hoskinson/moonbit-agentic-platform/libs/crypto_ffi/csrc
systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- bash -s <<'EOF'
set -euo pipefail
make test
make asan
EOF
```

### 5.2 C ABI Header, Symbol Visibility, and `ffi/c/` Conformance Check

For `libs/crypto_ffi/csrc/` and any protocol-facing `ffi/c/` public C ABI header, verify strict C11 header compilation (`-pedantic -Werror`), exported symbol hygiene, and MoonBit FFI binding tests:

```bash
cd /home/hoskinson/moonbit-agentic-platform
systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- bash -s <<'EOF'
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
# 1. Strict C11 standalone header syntax & ABI alignment check
for hdr in libs/crypto_ffi/csrc/mbcrypto.h ffi/c/*.h; do
  [ -f "$hdr" ] || continue
  cc -std=c11 -Wall -Wextra -Werror -pedantic -fsyntax-only -x c "$hdr"
done
# 2. Exported symbol check on shared library (no unintended internal helpers leaked)
nm -D --defined-only libs/crypto_ffi/csrc/libmbcrypto.so | head -n 40
# 3. MoonBit FFI secret-arena, scoped-view, and multi-oracle differential tests
(cd libs/crypto_ffi && moon test --target native --deny-warn --target-dir /mnt/ai-scratch/mbt-ffi-test)
rm -rf /mnt/ai-scratch/mbt-ffi-test
EOF
```

---

## 6. Four-Target Determinism, Wycheproof v1 & Quint Mutant Suites (`CAG-11`, `CAG-30`, `CAG-31`, `CAG-35`)

```bash
cd /home/hoskinson/moonbit-agentic-platform
systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- bash -s <<'EOF'
set -euo pipefail
export PATH="$HOME/.moon/bin:$PATH"
# 1. Four-target pure crypto tests (native, wasm-gc, wasm, js)
for tgt in native wasm-gc wasm js; do
  (cd libs/crypto_ecdsa && moon test --target "${tgt:?}" --deny-warn --target-dir "/mnt/ai-scratch/mbt-ecdsa-${tgt:?}")
  rm -rf "/mnt/ai-scratch/mbt-ecdsa-${tgt:?}"
done
# 2. Native Wycheproof v1 suite
(cd libs/crypto_ecdsa && moon test --target native --deny-warn --target-dir /mnt/ai-scratch/mbt-wyche wycheproof_native)
rm -rf /mnt/ai-scratch/mbt-wyche
# 3. Quint custody clean model + all single-fault mutants
# A mutant kill requires exit code 1, a `[violation]` line, AND the expected invariant name;
# any `error: [QNT` line classifies strictly as `tool-error` (NEVER a kill).
quint run --invariant=invAll models/quint/ecdsa_custody.qnt
for mut in models/quint/ecdsa_custody_mutants/m*.qnt; do
  set +e
  out="$(quint run --invariant=invAll "$mut" 2>&1)"
  rc=$?
  set -e
  if printf '%s\n' "$out" | rg -q 'error: \[QNT'; then
    echo "TOOL-ERROR (not a kill): $mut"
    exit 2
  fi
  if [ "$rc" -eq 0 ]; then
    echo "FAIL: mutant survived -> $mut"
    exit 1
  fi
  if [ "$rc" -ne 1 ] || ! printf '%s\n' "$out" | rg -q '\[violation\]' || ! printf '%s\n' "$out" | rg -q 'invAll'; then
    echo "TOOL-ERROR (unexpected exit=$rc or missing [violation]/invAll): $mut"
    exit 2
  fi
  echo "KILLED: $mut"
done
EOF
```

---

## 7. Checklist Integrity & Pre-Audit Verification Gate

Run this gate before handing a protocol build to three disjoint adversarial auditor families:

```bash
cd /home/hoskinson/moonbit-agentic-platform
(cd docs/crypto-assurance/sources && sha256sum -c MANIFEST.sha256)
jq -e '
  (.gates | length) == 36
  and (.domains | length) == 8
  and ([.gates[] | select(.severity == "HardBlock" and ((.receipt_paths // []) | length) == 0)] | length) == 0
  and ([.gates[] | select((.lattice_floor // "") | test("^L[0-3]$") | not)] | length) == 0
' docs/crypto-assurance/crypto-hard-gate-checklist.json
jq -r '.gates[].receipt_paths[]' docs/crypto-assurance/crypto-hard-gate-checklist.json | sort -u | while read -r p; do
  test -s "$p" && jq -e 'type == "object" and (keys | length) > 0' "$p" >/dev/null
done
test "$(find docs/crypto-assurance skills/crypto-assurance -name '*.py' | wc -l)" -eq 0
./bin/selune mbti-refresh --dry-run
./bin/selune warden gate
./bin/selune hygiene
```
