# Selûne — Trusted Computing Base & Trust Boundary Specification

**Status:** Engineering specification (closes Audit 01b `R22.1`; aligns with Architecture §§15, 22, 23 and [`spec/SELUNE.mars`](../spec/SELUNE.mars))  
**Toolchain pin:** [`toolchain.lock`](../toolchain.lock) (`ToolchainDigest = tc:sha256:87efd65580f2458f820b11e4438c47e16b0360236e11422cca2c0b9b32313a41`)

---

## 1. Purpose and Separation of Trust

Selûne isolates untrusted, high-concurrency agent edits from an authoritative Git repository and a verifiable evidence ledger. Every safety claim in this repository rests on a bounded **Trusted Computing Base (TCB)**: the minimal set of host software, cryptographic assumptions, OS isolation primitives, and verification kernels that must behave correctly for Selûne's guarantees to hold.

### Explicitly Untrusted (Outside the TCB)

| Untrusted Component | Why It Is Untrusted | Enforcement Boundary |
|---|---|---|
| Coding agents & LLM prompts | May hallucinate, weaken tests, leak secrets, or follow prompt injections | Isolated inside locked worktree cells (cannot push to `main` or mutate `hub.git`); `held_out_tests/` is protected in layers: client-side defense-in-depth `PreToolUse` pattern guard (`scripts/selune-guard-held-out.sh`, evadable by shell obfuscation) plus authoritative server-side `libs/policy` diff/integrity gating before landing (note: the active cell `bwrap` mount is writable, so `bwrap` does not enforce per-subdirectory read-only binds on `held_out_tests/`) |
| Candidate MoonBit source, tests & macros | Untrusted code executed during `moon check`, `moon test`, and `moon prove` | Executed inside `bwrap --unshare-all --unshare-net` over a read-only worktree with ephemeral `tmpfs` build dir |
| Optional knowledge overlays (`llm-wiki/`, `SIM.md`, Graphify `0.9.121`, OGS/Cypher/SCIP exports) | Heuristic or human/agent-curated summaries that may lag or drift | Strictly **fail-open**, zero commit-path dependency; authoritative compiler facts always override |
| Unaudited proof drafts & external traces | May contain `sorry`, custom axioms, tampered theorem statements, or stale hashes | Re-checked by independent `Quint/ProofAudit.lean` / `MarsAudit.lean` or rejected |

---

## 2. Trusted Computing Base Inventory

Each TCB component below maps to its pinned version in [`toolchain.lock`](../toolchain.lock) and its formal assumption record in [`spec/SELUNE.mars`](../spec/SELUNE.mars).

### 2.1 MoonBit 1.0 RC1 Compiler & Semantic Toolchain (`MOONBIT_TCB`)

- **Pinned components:** `moon 0.1.20261126 (ccd306a)`, `moonc v1.0.0-rc1+3c0520448`, `moonrun`, `moon info`, `moon ide`, `moonbitlang/core 1.0.0-rc1+3c0520448`, and `moonbitlang/x@0.5.9` (registry SHA-256 `410bc5f928d84944c11a2f9be22070d1785fb65e5b80917ba92b2e67c910ce86`).
- **What is trusted:** Typechecking soundness, deterministic `.mbti` interface generation (`moon info`), code generation across `native`/`wasm`/`js` backends, diagnostic fidelity (`--output-json`, `--test-failure-json`), and `--frozen` offline resolution.
- **Known limits:** MoonBit 1.0 RC1 has no standalone lockfile (`moon.lock`); dependency integrity relies on exact version pins in `moon.mod`, SHA-256 registry checksums in `toolchain.lock`, and `--frozen` builds against pre-populated `.mooncakes/`.

### 2.2 Bubblewrap (`bwrap 0.13.1`), Linux Kernel & Cgroups (`OS_GIT_BWRAP_TCB`)

- **Validation sandbox (`libs/validate/sandbox.mbt`):** Runs `bwrap --unshare-all --unshare-net --die-with-parent --new-session --clearenv` with read-only system trees, read-only `~/.moon`, read-only candidate source (`--ro-bind <candidate> /work/src`), and writable ephemeral `--tmpfs /work/build` (`--target-dir /work/build`).
- **Worktree cell sandbox (`libs/cells/commands.mbt`):** Mounts the authoritative bare hub (`hub.git`, including `objects/`, `refs/`, `packed-refs`, `config`) read-only, masks sibling metadata via `--tmpfs hub.git/worktrees`, mounts only `<hub>/worktrees/<cell>` and `<cell>` read-write, and sets `GIT_OBJECT_DIRECTORY=<cell>/.cell_objects` over read-only `GIT_ALTERNATE_OBJECT_DIRECTORIES=<hub>/objects`. Because `<cell>` itself is mounted writable for editing, `held_out_tests/` immutability is enforced at landing time by the server-side `libs/policy` diff/integrity gate (with `scripts/selune-guard-held-out.sh` acting as a fast client-side pattern-based guardrail, not a kernel boundary).
- **Resource & process containment:** `systemd-run --user --scope` enforces memory/swap/task cgroup limits and clean process-group teardown. Cell garbage collection requires positive empty-cgroup confirmation (`ObsConfirmedDead`) before reclaiming a sealed worktree.
- **Honest kernel boundary:** Bubblewrap relies on Linux user/mount/PID/network namespaces sharing the host kernel. It defends against accidental writes, sibling-cell tampering, network exfiltration, and basic path escapes — **not** against hostile kernel privilege-escalation exploits. Multi-tenant untrusted workloads require a VM boundary (e.g., Firecracker/KVM or gVisor) outside `bwrap`.

### 2.3 Authoritative Git Hub (`git`)

- **What is trusted:** Atomic compare-and-swap reference updates (`git update-ref <ref> <new> <old>`), object-store speculative merging (`git merge-tree --write-tree`), worktree locking (`git worktree lock`), strict object import (`git pack-objects` -> `git unpack-objects --strict`), and `reference-transaction` hook enforcement requiring `CELL_ROLE=queue` for main-branch advances.
- **Operational requirement:** All agent and supervisor Git operations enforce `GIT_NO_LAZY_FETCH=1` and forbid partial/shallow clones (`--filter`, `blob:none`) to prevent fork-storm denial of service and incomplete object closures.

### 2.4 SQLite (`3.54.0`) WAL & Local Storage

- **Scope:** Local fact store (`schemas/fact_store.sql`), worktree cell registry (`registry.db`), and persistent evidence cache (`libs/cache`).
- **What is trusted:** ACID transactions under WAL mode, filesystem atomic rename / durability semantics on the host volume, and host OS file permissions isolating supervisor-owned databases from sandboxed cells.
- **Tamper mitigation:** Fact manifests and evidence records carry cryptographic MACs, and `libs/cache` enforces a `>= 1%` randomized re-execution drift audit that fails closed with `CacheDriftError` on any mismatch between cached and live outcomes.

### 2.5 Native C FFI & Subprocess Stubs

All native C code linked into Selûne is part of the memory-safety TCB:

| File | Role | Boundary & Risk Posture |
|---|---|---|
| `libs/runtime/host_proc/proc_stub.c` | Synchronous POSIX `fork`/`execvp`/`poll` subprocess runner (`mbt_host_exec`) | Zero shell invocation (prevents command injection), bounded stdout/stderr buffers, explicit `#borrow` MoonBit FFI annotations, process-group `SIGTERM` -> `SIGKILL` cleanup. Bugs here risk FD leaks, zombie processes, or memory corruption. |
| `libs/syntax/bridge/mbt_ts_bridge.c` | Tree-sitter `0.26.9` + `tree-sitter-moonbit` C parser bridge | Parses untrusted MoonBit source in C; memory-safety bugs in grammar/bridge code affect the calling process. Run on untrusted inputs inside sandboxed workers whenever possible. |
| `libs/crypto_ffi/csrc/mbcrypto.c` | Keyed crypto C ABI v1 (`mbcrypto.h`) | Opaque generation-counted `uint64_t` slot handles, `RETIRING` in-flight drain before free, no unwinding across FFI (`mbcrypto_status_t`), explicit volatile + compiler-barrier zeroization. |

### 2.6 Hand-Written C Crypto vs Audited FFI (Honest Assessment, Sec 16 & 22)

- **Current state:** `libs/crypto_ffi/csrc/mbcrypto.c` implements FIPS 180-4 SHA-256 and RFC 2104 HMAC-SHA256 in **hand-written C11** (verified via RFC test vectors and differential tests against Python `hashlib`/`hmac`, and constant-time 32-byte tag comparison `mbcrypto_ct_equal32`). Pure-MoonBit hashing (`libs/identity`, `libs/evidence`) uses `moonbitlang/x/crypto` over explicit `@utf8.encode` bytes.
- **Honest limitation:** Hand-written C cryptographic code has **not** undergone independent cryptographic audit, formal side-channel verification, or FIPS 140-3 validation. Furthermore, software zeroization (`volatile` loop + `__asm__ __volatile__("" ::: "memory")`) is strictly **best-effort**: CPU registers, compiler stack spills, OS swap pages, and core dumps remain outside software zeroization guarantees.
- **Production migration boundary:** `mbcrypto.h` ABI v1 intentionally isolates callers behind opaque handles so the backing implementation can be swapped without changing MoonBit callers to an audited, constant-time cryptographic library (BoringSSL, AWS-LC, OpenSSL FIPS provider, or libsodium / Rust `ring` + `zeroize` on hosts permitting Rust builds).

### 2.7 Symmetric HMAC-SHA256 vs Production Asymmetric Signing Keys (`SHA256_CR`)

- **Current state:** DSSE in-toto/SLSA Provenance v1.0 envelopes (`libs/evidence/attestation.mbt`), fact-store manifests (`libs/facts`), and spec-only reviewer override tokens (`libs/policy`) currently authenticate with **symmetric HMAC-SHA256** over DSSE PAE / canonical UTF-8 JSON.
- **Honest limitation:** Under symmetric HMAC, **every verifier holds the same secret key as the signer** and can therefore forge valid attestations or override tokens. This is acceptable only for single-trust-domain local development and CI runners where the supervisor controls both signing and verification.
- **Production requirement:** Before multi-tenant or external-auditor deployment, DSSE/SLSA attestations and spec-only reviewer approvals must move to **asymmetric digital signatures** (Ed25519 or ECDSA P-256) with hardware/KMS-backed private keys (or short-lived OIDC/Sigstore certificates), distinct `keyid` rotation, revocation checks, and verifier-only public key bundles.

### 2.8 Quint -> Veil -> Lean 4 Formal Verification Boundary (`LEAN_VEIL_TCB`, Sec 15)

- **Pinned stack:** Quint `0.35.0` (`quint-co/quint @ 8f5ca049111972f3cb64e7b4e5c18e71275b4dd3`), Veil `2.0` (`verse-lab/veil @ 57447722e7f25f06c75cff8735d10d41697afc14`), and Lean `4.35.0` (`eb6cafb7290e8bd5f2937522d8d804f58f02bafc`), built reproducibly via [`spec/lean-toolchain`](../spec/lean-toolchain) and [`spec/lakefile.toml`](../spec/lakefile.toml).
- **What is trusted for model proofs (`spec/commit_queue_proofs.lean`, `spec/cell_lifecycle_proofs.lean`):**
  1. Quint parser, typechecker, and `--target json --flatten=false` IR compiler;
  2. `quint-lean` embedding (`Quint/IR.lean`, `Quint/Resolve.lean`, `Quint/Builtins.lean`, `Quint/Embed.lean`) and Veil `2.0` transition semantics;
  3. `Quint/ProofAudit.lean` (41-line independent type & axiom auditor) / `mars-next/lean/MarsAudit.lean`;
  4. The Lean `4.35.0` kernel (checking all 18 proved safety invariants under standard axioms `[propext, Classical.choice, Quot.sound]` only — zero `sorry`, zero `native_decide`, zero SMT trust).
- **Model-to-code refinement gap (explicitly NOT in the proof claim):** Machine-checked Lean proofs establish properties of the *embedded Quint models* (`commit_queue_param` and `cell_lifecycle_param`), **not** automatic correctness of the MoonBit implementations (`libs/queue`, `libs/cells`). That refinement gap is tracked openly as owed in [`spec/SELUNE.mars`](../spec/SELUNE.mars) and mitigated empirically today by 1,000,000-schedule deterministic simulation (`libs/sim`) and Quint ITF trace conformance (`quint-connect-moonbit`).
- **Elaboration isolation:** Because Lean files can execute arbitrary metaprograms during elaboration, untrusted proof files must be elaborated in an isolated environment with controlled `LEAN_PATH`, and audited in a separate process (`loadExts := false`) that never imports untrusted project plugins.

### 2.9 `moon prove` / Why3 / SMT Advisory & Verification Boundary (`WHY3_SMT_TCB`, Sec 15 & 22)

- **Pinned stack:** Bundled `moonc-prove` + Why3 `1.7.2` (inside `~/.moon`) + host SMT solvers `z3 5.3.3` and `cvc5 1.4.2`.
- **Covered pure kernels:** `libs/queue/proofs/kernel.mbt` (4 goals), `beta-app/ledgerflow/packages/ledger/kernel/` (6 goals, verified under both default and `prelude_proof_machine_int` finite 64-bit preludes), and `site/verify_mbt/proofs/gate_kernel.mbt` (6 goals).
- **Trust difference vs Lean:** `moon prove` trusts `moonc-prove`'s VC translation, the Why3 prelude (note: default prelude models `Int` as unbounded mathematical integers unless `prelude_proof_machine_int` is selected), and the SMT solver (`z3`/`cvc5`) directly — there is **no** independent kernel proof-certificate replay.
- **Advisory boundary & no-upgrade invariant:**
  - `moon prove` is intentionally decoupled from interactive edit loops when solvers are absent (`libs/toolchain` and `libs/validate` emit `unsupported` / `tool-error` and **never** upgrade missing-solver, timeout, or empty-goal exits to `proved` or `passed`).
  - Passing a `moon prove` gate requires `total_goals_proved > 0`, zero `proof_axiomatized` assumptions (unless explicitly budgeted), and all required proved packages present (exit code 0 alone is insufficient).

---

## 3. Failure-Behavior Matrix (Fail-Closed vs Fail-Open)

| Subsystem / Condition | Mode | Required Runtime Behavior | Evidence Status Emitted |
|---|---|---|---|
| `bwrap` sandbox failure, escape attempt, or network/mount policy violation | **Fail-closed** | Reject candidate immediately; terminate scope; block commit | `failed` or `tool-error` |
| Anti-cheat policy weakening (test/assertion/contract removal) without valid spec-only token | **Fail-closed** | Veto candidate with exact violation codes (`libs/policy`) | `failed` |
| Access to `held_out_tests/` by agent edit or context query | **Fail-closed** | Block edit; strip completely from context packs | `failed` |
| Evidence cache HMAC mismatch or `>= 1%` drift audit discrepancy | **Fail-closed** | Raise `CacheDriftError`, invalidate entry, force clean sandbox rerun | `tool-error` -> re-evaluated |
| Git hub `reference-transaction` hook without `CELL_ROLE=queue` or CAS mismatch | **Fail-closed** | Abort ref update; preserve authoritative `main`; trigger replay/bisect | `failed` / conflict |
| Validation timeout or resource OOM (cgroup exit 137 / 143) | **Fail-closed** | Mark candidate non-servable; do not commit; never upgrade to `passed` | `timeout` / `cancelled` |
| `moon prove` SMT solver missing or solver `unknown`/timeout | **Fail-honest** | Never upgrade to `proved`/`passed`; fail closed if package is a required formal gate, advisory if optional | `unsupported` / `timeout` |
| Lean 4 / Veil offline or proof fails `ProofAudit` (`sorry`, extra axiom, type mismatch) | **Off commit hot path; fail-closed on release gate** | Never blocks interactive cell edits; blocks MARS formal release gate until fixed | `failed` / `OWED` |
| Context-pack prompt-injection or secret canary match | **Fail-safe quarantine** | Redact secret / quarantine snippet with `grants_permissions = false`; emit alert | Recorded in manifest |
| Optional `llm-wiki/`, `SIM.md`, Graphify `0.9.121`, or OGS export missing/stale/corrupt | **Fail-open** | Log diagnostic and degrade cleanly to authoritative compiler facts (`moon info`/`moon ide`); zero impact on commit correctness | Non-authoritative warning |

---

## 4. Open Questions & Hardening Roadmap (Architecture §23)

1. **Asymmetric attestation keys:** Standardize key management (Ed25519 / KMS / OIDC) for DSSE SLSA v1.0 envelopes and spec-only reviewer override tokens to eliminate shared-secret HMAC verifier forgery risk.
2. **Audited crypto backend:** Replace the hand-written C11 SHA-256/HMAC implementation inside `libs/crypto_ffi/csrc/mbcrypto.c` with an audited constant-time backend (BoringSSL, AWS-LC, or libsodium) behind the existing `mbcrypto.h` ABI v1.
3. **Stronger sandbox boundary for hostile multi-tenant workloads:** Add seccomp-bpf syscall filtering to `bwrap` profiles and evaluate microVM isolation (Firecracker/KVM) for running untrusted native C-FFI builds.
4. **Machine-integer prelude policy for `moon prove`:** Determine which pure kernels must enforce `prelude_proof_machine_int` (as done in `beta-app/ledgerflow/packages/ledger/kernel`) versus mathematical-integer bounds with explicit `proof_require` range guards.
5. **Model-to-code refinement proofs (MARS Level 3):** Discharge the open implementation refinement obligations (`QueueImplementation`, `CellControllerImplementation`) in [`spec/SELUNE.mars`](../spec/SELUNE.mars) connecting the Lean-proved Quint transition systems to `libs/queue` and `libs/cells`.
6. **Hermetic container & registry mirrors:** Pin OCI base image digests (`@sha256:...`) and mirror MoonBit/Lean/npm release tarballs with SHA-256 verification inside CI (see [`Containerfile`](../Containerfile)).
7. **Async finalizer error-preservation audit:** Continuously audit all `moonbitlang/core/async` `TaskGroup::add_defer` call sites against compiler error-overwrite semantics (`task_group.mbt:269-273`, documented in [`docs/TOOLCHAIN-FACTS.md`](TOOLCHAIN-FACTS.md)) so cleanup errors never mask primary failures.
