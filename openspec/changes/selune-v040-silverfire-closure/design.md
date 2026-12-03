# Silverfire closure design

## Evidence and ownership

The release baseline is `63d723664c4a32f5f8cb33bbe24c701116adf796`. The frozen code baseline is `29dfe2d3e11fc74d1458724cc93e63937b90e5ec`. The package covers 38 EARS statements. MARS reports 49 blocks because it includes four policies and seven trust catalogs.

MARS resolves pins from the module directory. The scratch view `../../frozen-source/` exposes repository-relative paths read-only by convention. The reconciliation compared referenced bytes with the frozen commit. At integration use `../../../libs/…` and the equivalent repository-relative paths for other directories. Repin every candidate artifact. `x-baseline.pin` identifies frozen inputs and replaced symbols. It confers neither checker enforcement nor candidate credit. A model cannot use an implementation `code_pin`. SFC-022 pins `sg30_invert_ct_core`, and all SafeGCD30 model rows carry the corresponding baseline digest.

L0 evidence stays empirical. L1 covers bounded exploration. L2 requires complete exploration of the declared finite model, or deductive or exhaustive evidence for the scoped native artifact. The native ceiling remains L2. The Quint rows declare the maximum ceiling L2. Their initial bounded checks retain L1 results. The checker accepts `runtime-gate` with `x-evidence.method "browser-test"` for browser runtime tests. The checked Quint wording sits in `x-model.obligation` because this checker has no `SHALL CHECK` verb. No prose proof claim substitutes for a model run.

Only SFC-017 through SFC-020 and SFC-032 target L3. Their claims concern mathematical values and the model. Native and Wasm source alignment, compilation, machine erasure and constant-time behavior use separate evidence. Require the applicable CAG gates and the independent release audit. Use the exact evidence vocabulary of the owner ledgers.

### Permanent evidence inventory

The frozen `permanent-boundaries-v032.json` pins 18 core rows. The table also names the adjacent trust catalogs and all explicit permanent rows in the multicore and Cardano owner ledgers named by this change. Scope identifiers by owner ledger. The two occurrences of `LeanCoreStdlib` are distinct entries.

| Owner ledger under `openspec/changes/` | Exact row or catalog | Related SFC | Admission |
| --- | --- | --- | --- |
| selune-ecdsa | `A1_ECDLP` | 001–007, 021–026, 033–036 | Core pin, immutable |
| selune-ecdsa | `A2_SHA256_CR` | 001–007, 021–026, 033–036 | Core pin, immutable |
| selune-ecdsa | `A2b_SHA256_RO` | 001–007, 021–026, 033–036 | Core pin, immutable |
| selune-ecdsa | `A3_HMAC_SHA256_PRF` | 001–007, 021–026, 033–036 | Core pin, immutable |
| selune-ecdsa | `A4_HardwareMicroarch` | 001–007, 021–026, 033–036 | Core pin, immutable |
| selune-ecdsa | `A5_SingleFaultSelfVerify` | 001–007, 021–026, 033–036 | Core pin, immutable |
| selune-ecdsa | `InstA1Ecdlp` | 001–007, 021–026, 033–036 | Core pin, immutable |
| selune-ecdsa | `InstA2Sha256Cr` | 001–007, 021–026, 033–036 | Core pin, immutable |
| selune-ecdsa | `InstA2bSha256Ro` | 001–007, 021–026, 033–036 | Core pin, immutable |
| selune-ecdsa | `InstA3HmacSha256Prf` | 001–007, 021–026, 033–036 | Core pin, immutable |
| selune-ecdsa | `InstA4HardwareMicroarch` | 001–007, 021–026, 033–036 | Core pin, immutable |
| selune-ecdsa | `InstA5SingleFaultSelfVerify` | 001–007, 021–026, 033–036 | Core pin, immutable |
| selune-jasmin-silverfire | `JasminSf023` | 001–005, 021, 023–026, 033–035 | Core pin, immutable |
| selune-jasmin-silverfire | `JasminSf024` | 001–005, 021, 023–026, 033–035 | Core pin, immutable |
| selune-wasm-signing | `WasmSign030BrowserTrustBoundaries` | 008–011, 021, 027–030, 037 | Core pin, immutable |
| selune-wasm-signing | `WasmSign047ProcessPlacementBoundary` | 008–011, 021, 027–030, 037 | Core pin, immutable |
| selune-wasm-signing | `WasmSign048ErasureBoundary` | 008–011, 021, 027–030, 037 | Core pin, immutable |
| selune-wasm-signing | `WasmSign049WholeStoreFreshnessBoundary` | 008–011, 021, 027–030, 037 | Core pin, immutable |
| selune-ecdsa | `NonUpgradableAssumptions` | 021 | Owner hash, immutable |
| selune-ecdsa | `LeanCoreStdlib` | 021 | Owner hash, immutable |
| selune-v030/verification/multicore | `MulticoreTrustBoundary` | 014–016, 021, 031, 038 | Owner hash, immutable |
| selune-v030/verification/multicore | `A1_KernelMadvDontforkEnforcement` | 014–016, 021, 031, 038 | Owner hash, immutable |
| selune-v030/verification/multicore | `A2_HostMicroarchUnderSaturation` | 014–016, 021, 031, 038 | Owner hash, immutable |
| selune-v030/verification/multicore | `InstA1KernelMadvDontfork` | 014–016, 021, 031, 038 | Owner hash, immutable |
| selune-v030/verification/multicore | `InstA2HostMicroarchSaturation` | 014–016, 021, 031, 038 | Owner hash, immutable |
| selune-cardano-ledger | `NonUpgradableAssumptions` | 021 | Owner hash, immutable |
| selune-cardano-ledger | `LeanCoreStdlib` | 021 | Owner hash, immutable |
| selune-cardano-ledger | `A1_ScriptHookFidelity` | 021 | Owner hash, immutable |
| selune-cardano-ledger | `A2_CryptoHardnessConway` | 021 | Owner hash, immutable |
| selune-cardano-ledger | `InstA1ScriptHookFidelity` | 021 | Owner hash, immutable |
| selune-cardano-ledger | `InstA2CryptoHardnessConway` | 021 | Owner hash, immutable |
| selune-cardano-ledger-v040 | `ClReq041` | 021 | Owner cap, immutable |
| selune-cardano-ledger-v040 | `ClReq042` | 021 | Owner cap, immutable |
| selune-cardano-ledger-v040 | `ClReq044` | 021 | Owner cap, immutable |
| selune-cardano-ledger-v040 | `ClReq045` | 021 | Owner cap, immutable |
| selune-cardano-ledger-v040 | `ClReq046` | 021 | Owner cap, immutable |
| selune-cardano-ledger-v040 | `ClReq047` | 021 | Owner cap, immutable |
| selune-cardano-ledger-v040 | `ClReq048` | 021 | Owner cap, immutable |
| selune-cardano-ledger-v040 | `ClReq049` | 021 | Owner cap, immutable |
| selune-cardano-ledger-v040 | `ClReq063` | 021 | Owner cap, immutable |
| selune-cardano-ledger-v040 | `ClReq065` | 021 | Owner cap, immutable |

SFC-021 consumes CFP-022 and applies it to this package's closure targets and receipt fields. Cross-check the frozen manifest and additional owner ledger block hashes. Reject changes to status, owner, scope, ceiling or upgrade policy. Reject any `closes` or `upgrades` entry targeting a protected row. Reject `promotes_to_ct=true` on L0. Negative controls alter a protected source row or name WasmSign048 as a closure target. Keep this gate separate from the MARS structural check.

### Tool trust and policy controls

Use the seven named catalogs in the module. Pin the compiler, assembler, linker, analyzer semantics, solver, runtime and approval infrastructure before qualifying evidence. The release trust registry names the `SilverfireReleaseEvidence` role. The approval record supplies the key fingerprint and rotation epoch. The Chromium runtime lock has its own approval identity.

Run separate Lean axiom probes for `native_decide` and a declaration depending on `Lean.trustCompiler`. Require rejection of generated native-decision axioms, `Lean.ofReduceBool` and trust-compiler dependencies. Use a kernel `decide` proof as a passing control. A standard Lean proof checks only its own proposition.

## Native linked closure

### Stack policy and ABI

Use ARMv8-A Jasmin as the proposed default for secret point and field kernels. Require `jasminc 2026.09.0 -arch armv8a -stack-zero loop -wall` and `jasmin-ct --arch=armv8a --doit` on every new ARM64 entry slice. Audit the linked binary as well. The source flags allow explicit frame spills and require frame erasure. Admit secret spills only in a declared locked, guarded frame covered by the wipe proof. Audited assembly is an owner-approved substitution with the same linked postconditions. Keep the fixed schedules, curve formulas, audited ABI, nonce and key ownership intact.

For portable C helpers target zero secret spills to ordinary stack slots on both architectures. Include `mbcrypto_ct_mont_mul_mod_u256_ws` and `mbcrypto_sha256_compress_sw_ws` in every applicable dispatch route. The former processes secret scalar or field arithmetic. The latter can process keyed SHA-256 state through RFC 6979 HMAC. CI run 47031749899 recorded GCC/Clang assembly spill counts of 124/26 and 8/16, respectively. These are compiler scan results. The linked gate determines which slots carry secrets. For qualified GCC builds evaluate `-fzero-call-used-regs=all` and `-fstrub=strict` with the appropriate at-calls or internal annotations. GCC 16.1.1 exposes those variants on ARM64. For Clang, use separately verified equivalent cleanup. Pin and check each release compiler and flags. No flag grants linked erasure credit.

Split the proof inventory into owned stack, register and workspace locations. SFC-003 checks stack and ABI slots before frame release. SFC-034 checks general-purpose and vector registers, caller-state restoration and authorized outputs. SFC-035 checks temporary heap and arena buffers before reuse. Keep persistent keys in their authorized vault. Preserve lock failure, quarantine and wipe-readback behavior. Literal zero is required at each declared wipe location. Observably transient state outside authorized outputs must be independent of the secret.

### Stage-zero analyzer qualification

Provision and pin BINSEC/Rel 0.11.3, Bitwuzla 0.11.0, lifters and dependency locks on each architecture. The baseline has no qualified installed analyzer. Run SFC-024 before any candidate claim. Require independent fixtures for a secret branch, secret address, variable-latency divide operand, unwiped spill, missing DIT restore and retained secret register. Include a passing fixture and a forced timeout control.

Use an ARM64 fixture containing `msr DIT`, `mrs DIT` and an unknown system register. The unknown instruction must be explicitly unsupported. Reject silent no-ops, unconstrained havoc and unverifiable summaries. If DIT semantics are absent, use an independently checked architectural instruction proof at exact ELF PCs and compose it into the relational result. Bare stubs leave the path owed. Stop at the preapproved qualification timebox and report the analyzer outcome. The recommended fallback leaves JasminSf018 owed, preserves the release gate and gives existing L0/L1 evidence its original scope.

### Exhaustive linked relation and admission

Bind release ELF digests, loader, relocations, actual symbols, exact snapshot and scripts, source digests, compiler, environment, solver and input classes. Class A varies keys and derived nonce/RNG state across equal public inputs. Class B exercises public edge cases and matched fault schedules, including natural RFC 6979 rejection, zero results and cleanup exits. Vary secrets within both classes. Public inputs include profile, curve, public digest policy, addresses, capabilities and controlled fault schedule. Keep private key, scalar, nonce, entropy, scratch, PRF state and blinding state secret.

Publish a declassification register for RFC 6979 retry, `s==0`, and low-S normalization. Identify exactly which status, normalized output or public retry decision the existing profile permits and where it becomes public. Compare traces up to each authorized publication and pair only equal declassified observations where the specification permits. Preserve fixed windows and branchless secret selection. Never declassify raw nonce material, internal comparison bits or a previously forbidden branch. Check branch and effective-address equality plus absence of secret operands to variable-latency division instructions.

Declare every entry, resolved callee and return, tail, error or failure exit. Record candidate-measured exits and proved exits by symbol. Require proved/declared coverage of 100% with identical exit sets and zero unresolved callees or instructions. Admit fixed-iteration bounds only with a checked completeness argument. Reject `passed`, `unknown`, `timeout`, `unsupported`, `cancelled`, `tool-error`, incomplete results and stale identities. Follow the exact receipt policy of R1-23.

Authenticate raw trace and erasure logs independently of their summaries. Use a signed ExternalProofReceipt manifest binding the tool, tree, ELF, scripts, model, controls, coverage, runner identity, key and replay identifier. Recompute live digests and require independent peer reports. Closure is conjunctive across SFC-001–005, 023–026 and 033–035, with the relevant SFC-022 guard included in analyzed callers. Neither architecture qualifies the other. Reject attempts to close or upgrade an immutable boundary.

### DIT and signal frames

Check `getauxval(AT_HWCAP) & HWCAP_DIT` before any DIT instruction. Cache capability, verify enabled DIT before secret access, and preserve the prior bit on all returning paths after ownership. Test entry values zero and one, masked HWCAP, failed readback and wrong restore tokens. Missing capability returns typed Unsupported. Retain the single outer ownership sequence and barriers. x86-64 has no PSTATE.DIT. Record its measured DOITM posture under A4 and keep hardware attestation outside this closure.

Kernel-written signal frames are a named boundary. The proposed policy masks maskable signals on the signing thread over the owned secret region, then restores the original mask after wipe and register clearance. Measure the mask operations. Test pending signals and verify handler delivery occurs after cleanup. Mark synchronous fatal faults, kernel state, external dumps and unmodeled signal contexts outside the returning-path claim. The owner sets process dump policy. A vault-stack or documented residual route needs explicit owner approval, distinct fixtures and scope adjustments. No asynchronous frame or hardware DIT guarantee follows from the linked proof.

## Native latency

Measure cold map, lock, faults and setup separately from hot workspace lease and release. Time the initial point multiplication, SF-02 recompute, scalar work, RFC 6979, stored-key self-verification, mask operations, DIT and wipe-readback in exclusive intervals. Record instrumentation calibration, median, p95 and the residual distribution. Measure end-to-end again on the production ELF. Keep a separate custody/WAL result.

Bind all instrumented and test-only ablation artifacts to CFP-020. Give them distinct build IDs and marker symbols. Require a production loader and ELF-gate refusal. Use synthetic inputs only. The release artifact retains every guard and all four registered native timing cells. Consume CFP-001/002 matched references, CFP-003 guarded blinded qualification and CFP-004 timing policy as applicable.

For SFC-007, preregister randomized interleaved paired batches, at least 100 retained pairs per architecture/curve cell and metric, a frozen exclusion rule, and at least 10,000 bootstrap resamples. Compute one-sided 95% BCa upper confidence bounds of paired bootstrap ratios of median and p95. Report sample floors and handle degenerate intervals as owed. Proposed frozen guarded margin is 1.02. The owner selects a receipt-derived reference margin or a fixed 1.05 target before confirmatory measurements. Use independent attribution data for a receipt-derived budget. Report unqualified or missed cells as owed. SFC-036 rejects a guard failure independently of latency.

## Browser custody and timing

Use a distinct authenticated envelope profile for direct derivation. Verify WebAuthn, origin, RP, credential and stable PRF input. Bind vault, key, epoch, slot, profile and curve into the canonical KDF and envelope transcript. Use domain-separated HKDF-SHA256 in fixed Wasm memory with fresh public salt and unique AEAD nonce. Verify known answers, distinct route semantics and substitutions. WebAuthn raw PRF reaches JavaScript and remains key-equivalent. A derived DEK can stay in Wasm. Keep `keyEquivalentDekTransitedJs=true` on raw PRF routes and distinguish raw PRF, derived DEK and scalar in the receipt. Neither route closes or narrows WasmSign048.

The non-extractable WebCrypto key remains an opaque handle. For the wrapped-DEK route, await the decrypt inside the receiving function. In the same synchronous turn, copy the result to fixed linear memory inside `try` and zero plus readback in `finally`. Require the latter on copy failure. Do not return key bytes. Allow no await, microtask, callback or buffer cloning between receipt of bytes and verified wipe. For a one-time raw PRF transfer, inventory ownership before and after transfer. Prohibit additional structured clones and transfers. Record observed buffer wipes only.

Default `allowLegacyV1Migration` off. Use an explicit operation bound to vault, key and epoch. Authenticate the WAL minimum envelope version and exact envelope digest under the exclusive lock. Stage and sync v2 before publishing the new A/B commitment. Once committed, accept only v2 and logically retire legacy records or references from both slots. Recovery repeats retirement idempotently. Before commit, recover the precommit state. A corrupt or incomplete authenticated committed pair fences the vault. Model the declared finite crash interleavings and replay every boundary in a browser. A deleted WAL, wholesale A/B rollback or missing independent freshness authority stays within WasmSign049. OPFS removal is logical and has no physical erasure credit. The owner sets the v1-opener cutoff. At cutoff require an artifact scan and a fail-closed v1 opener control.

Pin exact Chromium release, build or revision, process executable and image digests, platform, launch settings and admission authority. Record Node and V8 separately. Bind served worker bytes, the Wasm artifact, secure context, cross-origin isolation, timer and Dedicated Worker scope. A mismatched build stays unmeasured. Keep the Welch threshold at 4.5. Use at least 60/48 browser target and 200/160 browser control samples per class, raw/cropped. Preserve Node minima 100/80 and 400/300. Preregister a planted-leak ladder, minimum effect and pass criterion before measurement, then check the minimum using the same runtime, timer, counts and pipeline. Record the detectable effect, uncertainty and failure when the minimum control survives. A large-leak positive control alone earns no timing admission.

## Jasmin reproducibility

Lock OCaml 5.3.0, jasminc 2026.09.0 source, binary digests, opam lock and switch export, dependency closure, flags, locale and build path on muninn and huginn. Compare two raw builds per host. Pin the unchanged inputs and the final output bytes against the release manifest. Allow no normalized comparison or host exception. Extend the exact parity set to every new ARM64 Jasmin output.

| Target directory | Baseline assembly files |
| --- | --- |
| `gen/x86_64/` | `secp256k1_fp.s`, `secp256k1_fn.s`, `p256_fp_mont.s`, `p256_fn_mont.s`, `secp256k1_point_pub.s`, `secp256k1_point_ct.s`, `p256_point_pub.s`, `p256_point_ct.s` |
| `gen/aarch64/` | `sfj_arm_leaves.s` |

Always run the matched full-wire P-256 verification check on huginn, even if its assembly is unchanged. Consume CFP-001 and CFP-002 where a C comparison is made. Replay the original full-wire boundary, dispatch, workload and differential vectors. The historical reference is 29.0912 µs median and 29.5201 µs p95. Compare both metrics under the approved paired regression policy. Do not substitute the 25.76 µs preparsed run.

## Worker ownership

Use `clone3(CLONE_PIDFD)` with `exit_signal=0` and a separate address space. Maintain the owned pidfd through confirmed reap with `waitid(P_PIDFD, ..., WEXITED | WNOHANG | __WALL)`. The pidfd selects one child for the owner. An ordinary `waitpid(-1)` reaper cannot select the clone-class worker. A competing clone-class wait, `__WALL` or ptrace crosses this boundary. Such hosts need an independently owned supervisor or an explicitly selected serial route. Kernel floor candidates are 5.3 for clone3 and 5.4 for P_PIDFD. Admit the actual pinned kernel and configuration only after live fixture checks. The glibc 2.43 `pidfd_spawn` gives atomic creation but uses SIGCHLD and leaves ordinary-reaper exposure.

Preserve the pinned verify-only executable, process-group placement, close-on-exec discipline, IPC authentication, socket EOF supervision and confirmed exit before reuse. Prohibit descendants on the verified worker route. Use only `pidfd_send_signal`. Remove numeric `kill()` in the old launch-failure path and prohibit `killpg`. Audit every failure path for single cleanup. Avoid `PR_SET_PDEATHSIG` because the creating thread can terminate independently. Use minimal syscall-safe pre-exec code and an empty signal mask at exec. Preserve host signal dispositions. Exclude runtime callbacks, allocator interaction and shared VM or descriptor tables. Immediate exec ends a short copy-on-write window. Existing stale non-vault residue can be visible during that window. Retain the live MADV_DONTFORK canary.

Run fixtures for immediate exit, exec failure, ordinary wait competition, SIG_IGN, SA_NOCLDWAIT, ptrace or clone-class reaper, teardown and PID churn. Verify the worker's exit class across exec in the pinned kernel. Treat `ECHILD` from ownership loss as WorkerLost. Classify ENOSYS as unavailable syscall or filter emulation, EPERM as policy denial, and EINVAL as unsupported arguments or ABI. Refuse an automatic two-step fallback. Admit serial verification only under explicit caller configuration with `route=serial`.

Use Quint with a pinned version and pinned Apalache or TLC backend. Register the finite domain, exact exploration mode, state or depth bound, limits, invariants and one mutant per hazard. Keep bounded receipts at L1 until full finite-state coverage is demonstrated. Pin the updated model on integration. MT-001 is the source ID and `Mt001PosixSpawnProcessIsolationImpl` is the MARS row. Owner sign-off precedes changes to MT-001 and CAG-26. Keep immediate exec and no child MoonBit runtime under CAG-27.

## SafeGCD30 proof contract

### Domain and recurrence

Use Lean 4.35.0 and pin the toolchain, import closure and dependencies. Use Mathlib first under R5 and record its exact git revision and dependency lock. Use checked Pratt or Lucas primality certificates. Keep executable oracles Mathlib-free. Declare a closed four-case modulus type. Decode each modulus from the exact nine limbs in `libs/crypto_field/safegcd30.mbt`. Bind the source digest and prove equality to the standard constants. Hexadecimal values below use big-endian notation.

| Domain | Modulus |
| --- | --- |
| secp256k1 field | `FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFC2F` |
| secp256k1 scalar | `FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141` |
| P-256 field | `FFFFFFFF00000001000000000000000000000000FFFFFFFFFFFFFFFFFFFFFFFF` |
| P-256 scalar | `FFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551` |

For each decoded modulus `m`, prove `1 < m < 2^256`, oddness and primality by checked certificates or audited library lemmas. Prove that the stored `inv30` satisfies `m * inv30 ≡ 1 (mod 2^30)`. Check conversions from the canonical field and scalar input domains. State decoding and encoding congruence explicitly at any Montgomery boundary.

Let `a` be the canonical integer in `[0,m)`. Initialize `(zeta,f,g,d,e)=(-1,m,a,0,1)`. The libsecp256k1 half-delta convention encodes initial delta = 1/2. The cited 256-bit bound is 590 ≤ 600. Prove its relevance and premises in the kernel before claiming it for this model. For an integer divstep, set `b = g mod 2`. If `zeta < 0` and `b = 1`, the new triple is `(-zeta-2, g, (g-f)/2)`. Otherwise it is `(zeta-1, f, (g+b*f)/2)`. Use exact division for each even numerator. Define reachability as the actual iteration from initialization. Prove the invariant from initialization and preservation. Do not assume a terminal bound as a premise.

### Theorems to audit

| Row | Required theorem conclusions |
| --- | --- |
| SFC-017 | For each reachable block entry and every inner prefix `j ≤ 30`, the source-ordered half-delta step produces the integer recurrence. The accumulated matrix `T_j` starts at identity, has determinant `2^j`, and satisfies `2^j · (f_j,g_j) = T_j · (f_0,g_0)`. At 30 steps, each component divides exactly by `B = 2^30`. The coefficient update adds the selected modulus multiple before exact division by `B`. Preserve `d·a ≡ f (mod m)` and `e·a ≡ g (mod m)`. Preserve odd `f` and `gcd(abs(f),abs(g)) = gcd(m,a)`. |
| SFC-018 | For every case and `0 ≤ a < m`, let `s` be the state after exactly 20 proved blocks of 30 steps. Prove `s.g = 0` and `abs(s.f) = gcd(m,a)`. Prove stability of zero `g` through remaining steps if using an earlier bound. Prove the half-delta convergence bound or instantiate a kernel-audited theorem for this exact recurrence, initialization and domain. A literature value is a lead for the proof. |
| SFC-019 | For every block boundary through 20 and every inner prefix through 30, prove representation and intermediate ranges. Decode each value as `sum(limb[i] · B^i, i=0..8)`. For each of `f,g,d,e`, prove lower limbs in `[0,B)` and a signed top limb in `[-2^17,2^16)`. Prove `abs(f), abs(g) ≤ m` and `-2m < d,e < m` at block boundaries, or an equally strong inductive bound that proves the same normalization conclusion. Prove `abs(zeta) ≤ 1 + steps`, matrix row absolute sums at most `2^j`, and both correction factors have magnitude below `2B`. Bound every exact signed intermediate to `[-2^63,2^63)` or `[-2^31,2^31)` as appropriate. Include products, additions, shifts, terminal casts and both normalization passes. Prove intended unsigned wrap and masks implement the required low-bit projections. |
| SFC-020 | For every case and `0 < a < m`, assume the declared convergence postcondition. Prove `0 ≤ Normalize(d,f) < m` and `a·Normalize(d,f) ≡ 1 (mod m)`. Prove canonical uniqueness. |
| SFC-032 | For all four moduli, prove the canonical interface returns zero on zero input. This convention is separate from the inverse theorem. |

For the matrix statement, `(f_0,g_0)` refers to the current block entry. For the limb statement, use the actual signed 32-bit interval if it is stricter than the selected mathematical bound. Prove site-specific intermediate bounds for the code's order of operations. The range of a final sum alone cannot justify its intermediate additions.

### Witnesses and premise controls

Supply a real Lean witness theorem for every main theorem. Include one witness per modulus, with `a=1` and `a=m-1` across the schedule, and a separate zero witness. Exercise both normalization sign cases with checked states. For every named MARS `WHERE` premise, provide a `drop` theorem giving inputs that satisfy the remaining premises and falsify the conclusion. Avoid redundant premises that cannot have meaningful drop controls.

Use the identity block or a zero-block schedule on a nonzero input as a schedule control. Use an out-of-range lower limb or an exact negative carry case for representation and arithmetic controls. Use `a=0` when dropping the nonzero inverse premise and a realizable terminal `f=-1` case for sign correction. Include an incorrect modulus or inverse-30 constant and require the encoding check to reject it. Save kernel-checked counterexamples and mutant traces. Bind their actual declaration names only after they exist.

Run `mars1 audit` on the typed model statements with exact Lean imports and proof terms. Require zero `sorry`, zero custom axioms and the audited standard axiom closure. Attach source-alignment and fidelity review to V032-H-003. Preserve the L2 ceiling for compiled code. This model proves the stated arithmetic and representation claims. Compiler fidelity, native trace behavior and physical erasure have their own evidence.

### Runtime guard and Wave 0

SFC-022 checks terminal `g = 0` and `f ∈ {-1,1}` before authorizing a nonzero result. Traverse every signed limb with fixed operations. Include the zero-input convention in the validity mask without a secret branch. Compute the guard before wiping the terminal state. Mask unauthorized outputs and withhold signatures on internal failure. Propagate a typed error through the existing guarded boundary without exposing internal data. Qualify reachable compiled consumers on both native targets. Use injected invalid terminal states for g and f plus a zero-input regression.

The runtime guard grants no P3 proof credit. If the full convergence theorem is missing, keep `SafeGcdConvergence600` open with an OWED record. Prove conditional correctness and limb bounds on their own premises. The owner chooses whether a scoped release can proceed with P3 owed. It never becomes an L2 mathematical claim.

Before landing the package, supply a substantive Wave 0 witness and drop pair for a real load-bearing premise. The recommended first pair concerns the nonzero inverse premise: use a concrete canonical nonzero witness and prove the inverse relation fails at zero. Bind actual Lean declarations using `WHERE nonzero : ...`, `witness \`Declaration.witness\`` and `drop nonzero \`Declaration.nonzeroDrop\``. Audit the pair in the typed row. Require `drop_count > 0` under WD-MARS-003 before moving into `openspec/changes/`. Subsequent theorem admission requires every load-bearing premise to have its checked drop. A modulus-15 non-unit counterexample applies to a generic coprime lemma, never to a closed four-modulus type. A wrong initialization is a fidelity mutant unless the proof exposes initialization as a nonredundant premise.

## Execution ownership and freeze

Ten worker cells, one Warden and one Coordinator use the single-writer map in [tasks.md](tasks.md). Workers deliver inputs to a file owner instead of modifying shared files. C6 alone owns the Jasmin Makefile and manifest, including C1 and C3 input. The Coordinator alone writes central OpenSpec release admission files.

Wave 0 lands the foundation Lean witness/drop and checked spec. Wave 1 runs C1, C2, C3, C7, C8, C9 and C10 in parallel on disjoint files. Resolve the recorded owner decisions, stage-zero tool qualification and all changes affecting the release ELF before freeze. Freeze the source tree and ELF identities, then record all tool and corpus pins. Wave 2 runs C4, C5 and C6 on the frozen digests. A byte or configuration change invalidates the affected reports. Route the change to the file owner, refreeze and rerun all affected checks. Keep the Warden read-only apart from its own log. The Coordinator records handoffs and owns the freeze decision.
