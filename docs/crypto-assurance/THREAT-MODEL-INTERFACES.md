# Silverfire Adversary Interface Threat Model

Security failures in cryptographic implementations gather at trust boundaries where an external party drives inputs, schedules, or persistence. A structural type check over an internal signing pipeline cannot close an adversary wire. Every untrusted component that talks to Silverfire needs an explicit interface boundary, a concrete engineering defence, and either a killed mutant or a named MARS assumption row.

This threat model adopts the interface discipline of categorical universal composability: each untrusted runtime surface acts as an explicit adversary wire attached to the real signing or verification system, while shared native memory acts as a global subroutine $\gamma$. Every wire below names its attacker capabilities, the deployed defence, and the exact verification mutant or MARS `A`-row that covers it.

## 1. Master Adversary-Wire Coverage Matrix

Every untrusted boundary wire maps directly to code defences, killed mutants, and non-upgradable MARS assumptions.

| Wire ID | Adversary Surface | Attack Capabilities | Concrete Defence | Killed Mutant / MARS Assumption |
|---|---|---|---|---|
| `ADV-W1` | Multicore worker processes (`selune_mcw`, Node, Web Workers) | Forged verify verdict (`lyingReply`), crash or hang mid-batch, reap failure (`reapFails`), malformed `SFMT-v1` frame | Verify-only `posix_spawn`+`exec` binary pinned by SHA-256 and `nm` symbol list; parent re-check or digest binding; bounded `waitpid` retry and fail-closed `WorkerLost`; direction-indexed exhaustive channel decoding | `MTM1`–`MTM8` (`models/quint/silverfire_multicore_mutants/`), `A1_KernelMadvDontforkEnforcement`, `A2_HostMicroarchUnderSaturation` |
| `ADV-W2` | Custody journal filesystem & rollback surface | Crash between write, file `fsync`, rename, and parent-dir `fsync`; stale backup rollback; cross-process lock race; relabeling or curve swap across reload | Material-derived physical key ID; external `.anchor` store decoupled from journal file; atomic temp-write + file `fsync` + rename + parent-dir `fsync`; fork-safe `flock` exclusion; unresolved reservation retention | `m1`–`m16` (`models/quint/ecdsa_custody_mutants/`), `A5_SingleFaultSelfVerify` |
| `ADV-W3` | FFI caller & shared `crypto_ffi` memory space (global subroutine $\gamma$) | Guessing sequential slot handles across domains; reading `ECDSA_VAULT` keys through `GENERAL` FFI APIs; child `fork()` memory inheritance; exceeding `RLIMIT_MEMLOCK` | Isolated `ECDSA_VAULT` vs `GENERAL` arenas; 64-bit CSPRNG capability tokens paired with generation tags; opaque `VaultHandle*` pointers; `PROT_NONE` guards + `MADV_DONTFORK` + `MADV_DONTDUMP`; `RLIMIT_MEMLOCK <= 64 KiB` budget; `explicit_bzero` + volatile readback | `07 M1`–`M11` / `10 M01`–`M13` campaign + live `fork()` `SIGSEGV` canary; `A1_KernelMadvDontforkEnforcement`, `A4_HardwareMicroarch` |
| `ADV-W4` | Browser / TypeScript verifier host (`silverfire_mt_web`, `bindings/ts/`) | Returning unrecognised numeric status codes (`code \| 0` fail-open); injecting untyped postMessage payloads; swapping compiled Wasm verifier bundle | Fail-closed unknown-code sentinel `251` (`MalformedInputError` / reject); direction-indexed exhaustive channel decoder rejecting any unknown tag; pinned verifier import-closure SHA-256 digest; zero signing capability exported on non-native targets | `MTM7` (lying/malformed worker reply) + JS fail-closed decode tests; `CAG-21` / `CAG-25` non-native boundary |
| `ADV-W5` | Ideal functionality `F_SIG` & trace refinement link | Relabeling a revoked key, cross-curve scalar reuse, rollback replay, nonce reuse across profiles or digests, forged acceptance under corrupted state | Ideal machine `F_SIG` (`models/quint/custody_ideal.qnt`) holding `{ keyMaterial, revokedSet, epoch, curve, policy, signedSet }` with explicit adversary ports; ITF trace replay (`B3`) checking real signer execution against `F_SIG` | `m12_identity_from_label`, `m13_anchor_inside_journal`, `m14_reload_curve_swap`, `m15_drop_digest_from_kinput`, `m16_skip_dir_fsync`; `A1_ECDLP`, `A2_SHA256_CR`, `A2b_SHA256_RO`, `A3_HMAC_SHA256_PRF` |

## 2. Wire `ADV-W1`: Multicore Worker Processes

Native verification dispatches batches across isolated child processes running `selune_mcw`, while browser and Node hosts dispatch batches across Web Workers or worker threads. A worker sits outside the signing TCB. Treating worker replies as trusted truth opens a forged-acceptance bug whenever a compromised or buggy worker sends a lying verdict.

### Threat Surface

- **Lying worker replies (`lyingReply`):** A compromised worker returns `Valid` on an invalid signature or alters a rejection code across an `SFMT-v1` frame or `postMessage` boundary.
- **Reap failures and PID reuse (`reapFails`):** A dead or hung worker fails `waitpid` reclamation, leaks file descriptors, or invites a signal against a reused operating-system PID.
- **Channel confusion (`SFMT-v1`):** Raw integer opcodes and unchecked frame lengths allow mismatched request/response directions or truncated payloads to decode as default zero values.
- **Secret leakage across process launch:** A worker spawned via raw `fork()` without `exec` inherits parent address space mappings, file descriptors, or environment tokens.

### Concrete Defences

- **Isolated verify-only executable (`CAG-26`, `CAG-27`):** The native pool in `libs/silverfire_mt/csrc/sfmt_pool.c` launches `selune_mcw` strictly via atomic Linux `clone3(CLONE_PIDFD | CLONE_AUTOREAP, exit_signal=0)` plus immediate `execveat(AT_EMPTY_PATH)` on the parent-hashed executable descriptor, restores an empty child signal mask, marks inherited descriptors above FD 3 close-on-exec (`close_range(CLOSE_RANGE_CLOEXEC)`), sanitizes stdio to `/dev/null`, and signals workers exclusively through `pidfd_send_signal` (verified free of `kill`, `killpg`, `waitpid`, `posix_spawn`, and `pidfd_spawn` symbols in `sfmt_pool.o`). Symbol audits via `nm` record the explicit inspected symbol list and exact shipped binary digest, verifying zero signing, RFC 6979, custody, or secret-arena symbols link into `selune_mcw`.
- **Direction-indexed typed channels (`E2`):** Request and response frames use distinct direction-indexed message enums decoded by exhaustive pattern matches. Any unknown opcode, malformed length, or wrong-direction frame fails closed.
- **Honest merge and parent checks (`CAG-28`, `CAG-29`):** Canonical slot-order merging enforces `W`-invariant results across `W = 1..16`. The Quint model `models/quint/silverfire_multicore.qnt` includes both `lyingReply` and `reapFails` transitions with an `osAlive` ghost tracker, checking that parent re-verification or fail-closed abort blocks forged verdicts and that reaping retries never signal unowned PIDs.

### Mutants & MARS Assumptions

- **Killed mutants (`models/quint/silverfire_multicore_mutants/`):** Standalone per-mutant modules `mtm1` through `mtm8` cover slot-order violation, duplicate acceptance, missing `waitpid` quiescence, silent swallow of `WorkerLost`, non-canonical merge, stale epoch response, skipped parent re-verification on `lyingReply` (`MTM7`), and skipped reap retry on `reapFails` (`MTM8`).
- **Named MARS assumptions (`openspec/changes/selune-v030/verification/multicore/obligations.mars`):** Operating-system enforcement of `MADV_DONTFORK`, `MADV_DONTDUMP`, and `PROT_NONE` sits in `A1_KernelMadvDontforkEnforcement`. Host microarchitectural isolation under 16-worker load sits in `A2_HostMicroarchUnderSaturation`.

## 3. Wire `ADV-W2`: Custody Journal Filesystem & Rollback Surface

A durable signing journal defends against nonce reuse across crashes, restarts, and key-handle aliasing. File systems reorder writes, drop unsynced directory entries across power loss, and allow an external operator or attacker with storage access to restore an old snapshot.

### Threat Surface

- **Partial commit crashes:** Power loss occurs between writing the pending journal file, syncing file bytes (`fsync(fd)`), renaming over the live journal, and syncing the parent directory (`fsync(dir_fd)`).
- **Snapshot rollback:** An adversary replaces the custody journal file with an older backup copy so a previously used nonce reservation or key revocation disappears.
- **Label-derived key aliasing and curve swap:** Importing the same secret key under a new caller label or reloading a key under a different curve or prehash flag bypasses revocation and single-curve invariants.
- **Concurrent writer race:** Two host processes open the same journal directory simultaneously and overwrite each other's monotonic reservation records.

### Concrete Defences

- **Material-derived physical key identity:** Key identity binds deterministically to the cryptographic key material (via authenticated public point `Q` and domain separator), never to caller-supplied labels. Revocation tracks physical key material across reloads and aliases.
- **Four-step durable commit with parent-dir `fsync`:** The native sink `libs/crypto_custody/file_sink_native.mbt` and `custody_fs_stub.c` write to a temporary file, call `fsync` on the file descriptor, atomically rename into place, and call `fsync` on the parent directory descriptor before acknowledging commit. Crashes before acknowledgement leave the reservation `Unresolved` so restarts never auto-clear pending nonces.
- **External `.anchor` rollback fence:** The monotonic journal head digest persists in a separate `.anchor` location decoupled from the journal payload file. On open and before signing, the signer reads the anchor back and fails closed on any mismatch or downgrade.
- **Fork-safe `flock` locking:** Directory locking uses `flock` on an open directory/lock descriptor with explicit `O_CLOEXEC`, preventing concurrent writers from corrupting journal ordering without inheriting unsafe POSIX `fcntl` lock release semantics across unrelated closes.

### Mutants & MARS Assumptions

- **Killed mutants (`models/quint/ecdsa_custody_mutants/`):** Single-fault custody mutants `m1` through `m11` test missing reservation, cross-alias reuse, crash auto-clear, release-before-record, epoch regression, bypassed stored-`Q` self-verify (`m6`), cross-curve reuse, and prehashed signing without capability (`m8`). Audit-derived mutants `m12` through `m16` cover label-derived identity (`m12_identity_from_label`), an anchor stored inside the journal (`m13_anchor_inside_journal`), curve swaps on reload (`m14_reload_curve_swap`), a dropped digest in `kInput` (`m15_drop_digest_from_kinput`), and skipped parent-directory `fsync` (`m16_skip_dir_fsync`).
- **Named MARS assumption (`openspec/changes/selune-ecdsa/obligations.mars`):** Post-sign `self_verify` against stored `Q` catches single-bit faults in `[k]G`, `d`, `r`, or `s`, while forced constant-nonce faults stay explicitly bounded by `A5_SingleFaultSelfVerify`.

## 4. Wire `ADV-W3`: FFI Caller & Shared `crypto_ffi` Memory Space

When a host language calls into `libs/crypto_ffi/csrc/mbcrypto.c`, the shared native secret arena functions as a global subroutine $\gamma$ visible to both general FFI callers and the ECDSA custody signer. Under universal composability with global subroutines, security must hold with $\gamma$ present. Guessable integer handles break isolation immediately because any general FFI caller can probe handles belonging to the custody signer.

### Threat Surface

- **Cross-domain handle guessing:** An untrusted FFI caller iterates small sequential slot indices or stale generation numbers to read or zero private keys held by the ECDSA signer.
- **Arena exhaustion and lock-limit denial:** An FFI caller allocates unbounded locked pages to starve `RLIMIT_MEMLOCK` or force secrets onto swappable memory.
- **Child-process memory leakage and core dumps:** A host process calls `fork()` or crashes with core dumps enabled while secret scalars reside in mapped memory.
- **Dead-store elimination of wipes:** An optimizing C compiler (`clang -O2`/`-O3`) strips zeroization loops before freeing or releasing a secret buffer.

### Concrete Defences

- **Domain-isolated arenas (`ECDSA_VAULT` vs `GENERAL`):** Custody signing keys live inside a dedicated `ECDSA_VAULT` arena domain strictly partitioned from `GENERAL` FFI secret buffers. General FFI entry points reject handles belonging to `ECDSA_VAULT`, and custody signing rejects `GENERAL` handles.
- **Unforgeable capability tokens and opaque `VaultHandle*`:** Slot handles pair a 64-bit CSPRNG capability token (`getrandom` / OS CSPRNG) with a monotonic generation tag and return an opaque `VaultHandle*` rather than a guessable raw integer index. All token comparisons run in constant time.
- **Page-level OS isolation (`CAG-23`, `CAG-24`):** Every arena slot maps page-aligned memory flanked by leading and trailing `PROT_NONE` guard pages, pins pages with `mlock` within a documented `RLIMIT_MEMLOCK <= 64 KiB` budget, and sets both `MADV_DONTFORK` and `MADV_DONTDUMP`. Release calls `explicit_bzero` (or `memset_explicit`) followed by a compiler barrier and volatile all-zero readback.
- **ARM64 locked-workspace stack trampoline & per-slot below-workspace guard pages (`SFC-001`):** On AArch64, `sfj_arm64_sign_ws_t` reserves a dedicated 2048-byte locked stack buffer (`jasmin_stack[256]`) inside the `mlock`ed, `MADV_DONTDUMP`, `MADV_DONTFORK` workspace. The branch-free trampoline `sfj_arm64_ws_stack.S` switches `SP` into `ws->jasmin_stack` before invoking the ARMv8-A Jasmin point/signing kernels and restores caller `SP` on return, so zero secret limbs or Jasmin frame spills touch the caller thread's ordinary stack and the full `jasmin_stack` is wiped and readback-verified inside active `PSTATE.DIT`. Every `mlock`ed `sfj_arm64_sign_ws_t` slot in `sf_jasmin_ct_bridge.c`'s workspace pool is laid out on its own page-aligned slot flanked directly below and above by `PROT_NONE` guard pages (`[PROT_NONE][slot 0][PROT_NONE]...[slot 7][PROT_NONE]`, 32 KiB locked <= 64 KiB `RLIMIT_MEMLOCK` on 4 KiB hosts; `PROT_NONE` guard pages do not count toward `RLIMIT_MEMLOCK`), so even if another thread installs a non-`SA_ONSTACK` handler for an unblocked fault signal mid-sign, pushing a ~4.7 KiB AArch64 `rt_sigframe` below `ws` hits the below-workspace `PROT_NONE` guard page and fails closed via immediate kernel `SIGSEGV` instead of overflowing into adjacent secret workspaces.
- **Signal masking, post-return posture verification & accepted synchronous-fault-signal residual (`SFC-026`, Owner Decision #2):** Before acquiring fallback workspace slots, entering `PSTATE.DIT`, or loading secrets, both `sf_jasmin_ct_bridge.c` and `mbcrypto.c` mask all maskable signals outside the synchronous fault set (`SIGSEGV`, `SIGBUS`, `SIGFPE`, `SIGILL`, `SIGTRAP`, `SIGSYS`, `SIGABRT`, plus unmaskable `SIGKILL`/`SIGSTOP`) via direct Linux `SYS_rt_sigprocmask` on a scalar 64-bit mask (zero stack `sigset_t`, zero `sigfillset@plt`, zero `__stack_chk_fail@plt`), and restore the caller's exact mask only after workspace wipe and readback verification. Because POSIX leaves those 7 fault signals unmasked and they can also be raised asynchronously (`kill`/`tgkill`/`sigqueue`), the hardened profile enforces a fail-closed host signal posture check (`sfj_host_signal_posture_check` / `mbcrypto_host_signal_posture_ok` via `SYS_rt_sigaction`) BOTH before secret work begins AND again after kernel return (following workspace wipe-verify and signal-mask restore), scrubbing outputs and returning `SFJ_ERROR` / `MBCRYPTO_ERR_INTERNAL` if any catchable excluded fault-signal disposition changed away from `SIG_DFL` (or gained `SA_SIGINFO`) mid-sign. Accepted residual: under `SIG_DFL`, an asynchronously delivered fault signal terminates the process immediately without entering user signal handlers (`ucontext` / `siglongjmp`); preventing crash-dump disclosure of live registers remains bounded by `MADV_DONTDUMP`, the per-slot `PROT_NONE`-guarded locked workspace stack, and host `RLIMIT_CORE=0` / `PR_SET_DUMPABLE=0` policy.
- **Live isolation canary:** The native harness `libs/crypto_ffi/csrc/test_mbcrypto.c` loads a canary secret, forks a child process, and asserts `SIGSEGV` when the child touches the `MADV_DONTFORK` page or either `PROT_NONE` guard page.

### Mutants & MARS Assumptions

- **Killed controls & mutation campaign:** The C11 sanitizer suite (`ASan`/`UBSan`), live `fork()` `SIGSEGV` canary, and seeded mutation suite (`scripts/run-mutation-campaign.sh`, covering `10 M01`–`M13` and `07 M1`–`M11`) detect weakened handle validation, removed `explicit_bzero` wipes, and altered C TCB source files (`./bin/selune check-ct-digest`).
- **Named MARS assumptions:** Kernel enforcement of `MADV_DONTFORK`, `MADV_DONTDUMP`, and `PROT_NONE` rests on `A1_KernelMadvDontforkEnforcement`. CPU data-independent timing posture (`PSTATE.DIT` / `DOITM`) and transient execution sit inside `A4_HardwareMicroarch`.

## 5. Wire `ADV-W4`: Browser & TypeScript Verifier Host

Browser and Node integrations load compiled `wasm-gc` verification modules through `libs/silverfire_mt_web/host/` and `bindings/ts/`. JavaScript runtimes coerce undefined fields to `0` under bitwise `code | 0` idioms, turning unrecognised wire payloads into silent `0` (success) verdicts if decoding is permissive.

### Threat Surface

- **Fail-open integer coercion:** A corrupted, truncated, or malicious worker message carries an unknown or `undefined` status field; evaluating `code | 0` maps it onto numeric `0` (`Valid`).
- **Worker-code substitution:** A tampered or stale Wasm bundle executes with different validation rules than the audited Silverfire verifier.
- **Accidental signing exposure on managed runtimes:** A caller invokes custody signing on `js`, `wasm`, or `wasm-gc`, where garbage-collected heaps cannot guarantee secret zeroization.

### Concrete Defences

- **Fail-closed `251` sentinel and exhaustive channel decoding (`E2`):** The JS/TS host decoder in `libs/silverfire_mt_web/host/mt_pool.mjs`, `mt_worker_node.mjs`, and `bindings/ts/` validates frame types and enums exhaustively against the allowed direction-indexed tag set. Every unrecognised, missing, non-integer, or out-of-range status maps strictly to the fail-closed error sentinel `251` (never `0`).
- **Verifier import-closure digest:** The build and release manifests pin the SHA-256 digest of the verifier Wasm import closure so tampered or mismatched browser bundles fail verification before dispatch.
- **Compile-time and runtime signing block (`CAG-21`, `CAG-25`):** Browser and TypeScript packages expose verification only. Any custody signing entry point on `wasm`, `wasm-gc`, or `js` fails closed with `ForbiddenCapability`, and `target_ecdsa_capability` reports signing as `Unsupported`.

### Mutants & MARS Assumptions

- **Killed mutants & negative tests:** Negative unit tests in `libs/silverfire_mt_web` inject unknown numeric opcodes, `undefined` status objects, and corrupted worker frames to confirm every malformed reply resolves to fail-closed sentinel `251`. Multicore mutant `MTM7` checks that a lying worker reply never reaches canonical acceptance without detection.
- **Disclosed boundaries (`CAG-21`, `CAG-25`):** Managed-GC memory lifetime and browser JIT timing stay explicitly marked `Unsupported` in `openspec/changes/selune-ecdsa/obligations.mars` (`Ecdsa015PureMoonBitMemoryZeroization`, `Ecdsa019NonNativeSigningUnsupported`).

## 6. Wire `ADV-W5`: Ideal Functionality `F_SIG` & Trace Refinement Link

Ad-hoc invariants catch individual bugs one by one. Grouping custody safety under an ideal signing functionality `F_SIG` (`models/quint/custody_ideal.qnt`) states what the real signer must emulate across all five adversary ports at once.

### Specification Structure

- **Ideal state:** The machine `F_SIG` holds the tuple `{ keyMaterial, revokedSet, epoch, curve, policy, signedSet }`. Every key binds permanently to its material identity, single curve, and prehash policy at import time.
- **Adversary ports:** Explicit actions model external import (`advImport`), revocation (`advRevoke`), signing (`advSign`), restart/reload (`advReload`), and backup/rollback (`advBackup` / `advRollback`). Every port enforces the five core custody laws: revoked material never signs, one material binds to one curve, reloads match stored `Q` and policy, each `(material, digest, retryIdx)` releases at most once, and rollback restores cannot erase committed nonces.
- **Trace refinement link (`B3`):** Quint generates deterministic ITF execution traces from `ecdsa_custody_core.qnt` and `custody_ideal.qnt` under `spec/traces/`. A native MoonBit replay test drives the real custody signer through the same action sequence and asserts step-for-step state and verdict agreement.

### Honest Scope of Trace Refinement

Trace refinement checks functional emulation over the finite abstraction modeled in Quint. It does not prove computational indistinguishability ($\approx$) against probabilistic polynomial-time adversaries, nor does it discharge cryptographic hardness or hardware timing. Those boundaries stay explicit in the non-upgradable MARS assumption catalog:

- **Hardness and oracle assumptions:** Discrete logarithm hardness (`A1_ECDLP`), SHA-256 collision resistance (`A2_SHA256_CR`), SHA-256 random-oracle idealization (`A2b_SHA256_RO`), and HMAC-SHA-256 pseudorandomness (`A3_HMAC_SHA256_PRF`).
- **Physical and fault assumptions:** ISA data-independent timing (`A4_HardwareMicroarch`), OS memory isolation (`A1_KernelMadvDontforkEnforcement`), host saturation isolation (`A2_HostMicroarchUnderSaturation`), and single-fault self-verification limits (`A5_SingleFaultSelfVerify`).
