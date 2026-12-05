# Silverfire Jasmin design

## Context

Silverfire uses a guarded C11 vault for native signing and pure MoonBit arithmetic on managed targets. A native accelerator sits below parsing and custody. One call performs a complete public verification or an already reserved signing attempt. Field multiplication and inversion stay inside that call.

## Native kernels

| Component | x86-64 | ARMv8-A |
| --- | --- | --- |
| Addition and full-table selection | Jasmin | Stock Jasmin |
| Wide multiplication, squaring, reduction and fixed-step inversion | Jasmin ADX/BMI2 | C11 unsigned 4×64 with `__uint128_t` products |
| Point operations, ladders and scalar multiplication | Jasmin | Hybrid C11 orchestration with the qualified kernels |
| Assembly generation | `-arch x86-64 -stack-zero loopSCT` | `-arch armv8a -stack-zero loop` for Jasmin leaves |

Stock ARMv8-A lists 43 scalar mnemonics in the pinned probe. The list excludes `UMULH`, `SBC`/`SBCS`, NEON and SLH support. Use `MUL` and `UMULH` from the qualified C compiler for the C11 product. Review carry chains and fixed-step inversion in the emitted machine code. The ARM checker supports `--doit` on the stock Jasmin leaves. ARM speculative checking and `jasmin-checksafety` are unavailable in this release.

Use four least-significant-word-first unsigned limbs. A limb is native little-endian `uint64_t` on these two targets. Network formats remain fixed-width big-endian. Give Fp and Fn separate types and constants for each curve. Keep Montgomery values internal and require canonical outputs at the bridge. For P-256 use Montgomery radix R = 2^256. Montgomery one is R mod m for each modulus m. The base prime has n0′ = 1. Compute the scalar-order constant separately. Prove the widened reduction bound before truncation. For secp256k1, apply the 2^32 + 977 fold only to the base prime. Qualify its scalar order independently.

R3 and R4 provide bounded field kernels. Use a fixed, proved step count for secret SafeGCD. Public inversion may use a separately named variable-time path. R5 uses public GLV and Global-Z tables for secp256k1, including BIP-340 verification with its own parity and tagged-hash checks. R6 uses Global-Z and a = −3 formulas for P-256. Treat the public table widths as tuning parameters. ECDSA projective comparison rejects infinity and covers x = r and x = r + n when the latter is below p. Enforce complete handling of zero scalars, identity and exceptional points.

R5 and R6 qualify fixed-base signed Booth combs (`w=6` L1-resident tables) with complete constant-time linear table scans over every row entry (`comb_select_row32`, handling identity, sign and zero digit with fixed addresses and without runtime scalar or projective blinding on the native 256-bit route; 128-bit scalar blinding with a 384-bit comb and projective coordinate randomization remain scoped to the browser Wasm linear-memory signer R7). Derive recoding from the actual scalar width, including the terminal carry. Bind the table generator, curve/domain tag, shape and canonical digest to each linked object.

## Native ABI

Use one bridge header, `libs/crypto_jasmin/csrc/sf_jasmin_abi.h`. Keep its functions hidden and its structure version internal. Fix the standard Linux SysV AMD64 and AAPCS64 calling conventions. Use 16-byte stack alignment, 8-byte record address alignment and compile-time size and offset checks. The worker links only the public translation units.

```c
#include <stdint.h>

enum {
    SFJ_ABI_V1 = 1,
    SFJ_K1_ECDSA = 1,
    SFJ_P256_ECDSA = 2,
    SFJ_K1_BIP340 = 3,
    SFJ_OK = 0,
    SFJ_INVALID = 1,
    SFJ_RETRY = 2,
    SFJ_ERROR = 3
};

struct sfj_verify_v1 {
    uint32_t abi;
    uint32_t suite;
    uint8_t digest_or_challenge[32];
    uint8_t public_xy_be[64];
    uint8_t sig_rs_be[64];
};

struct sfj_attempt_v1 {
    uint32_t abi;
    uint32_t suite;
    uint8_t digest[32];
};

struct sfj_vault_frame;

int32_t sfj_verify_v1(const struct sfj_verify_v1 *in);
int32_t sfj_sign_attempt_v1(struct sfj_vault_frame *frame,
                            const struct sfj_attempt_v1 *in);
```

Assert verify size 168, public-key offset 40 and signature offset 104. Assert attempt size 40 and digest offset 8. The wire-neutral bridge records have natural alignment 4. The public and guarded entry points require 8-byte-aligned record addresses. The guarded frame itself is at least 16-byte aligned. Use aligned storage at call sites. No pointer or enum crosses the public language ABI.

Verify takes validated public records. It accepts affine X and Y for ECDSA. For BIP-340 it accepts the even-y lift of the 32-byte x-only key. The public adapter computes the BIP-340 tagged challenge from the original message, key and signature bytes. Encode the reduced challenge as 32 bytes. The internal ABI accepts only records produced by the validation and challenge adapter. It rejects an invalid point, signature range or ABI. It returns `SFJ_OK`, `SFJ_INVALID` or `SFJ_ERROR`. The bridge may recheck canonical public ranges. Public interop adapters keep SEC1/DER parsing, low-s policy and external status mapping.

Sign accepts only ECDSA suite tags for this integration. The vault resolves the guarded frame after the capability and epoch checks and the durable attempt reservation. The frame owns d, the selected nonce k, scratch and a private candidate result slot (no runtime scalar blinding inputs on the native fixed-base L1 w=6 Booth comb route). The callee performs one attempt and never retains a pointer. It returns `SFJ_RETRY` for the mathematical zero-r/s outcome. The caller uses the existing retry and journal transitions. Success initializes the candidate slot. All other returns leave that slot zero. The vault applies the existing output normalization and validation policy before the public response. Inputs and outputs are disjoint. Check the wrapper's frame bounds and lifetimes before using the entry point. Internal kernels may alias a span only where the corresponding contract and tests authorize it.

Use one FFI call from MoonBit for the complete public operation, or the existing custody call for native signing. The vault invokes one internal guarded attempt per reserved attempt. Fields and single inversions have test entry points only. The native linked fallback can run the existing full operation after a public dispatch decision. It must never switch or issue a second nonce after failure of a started attempt.

## Dispatch, custody and erasure

Select the backend using only public metadata before resolving secret storage. On x86-64, require both BMI2 and ADX from CPUID. Compile the dispatcher and fallback without those requirements. Keep target code in separately compiled objects and prevent dispatch-crossing LTO. On ARMv8-A, require a qualified object and approved runtime profile. Pin the chosen backend through the attempt and epoch. Missing capability or evidence selects the approved baseline. A started attempt follows the existing failure and retry states.

For ECDSA the vault validates the capability and group, reserves and flushes the attempt, then runs the SF-01 nonce derivation. It selects from exactly retry_idx + 5 rounds and uses the pinned order. Window exhaustion produces the existing terminal error without an extra HMAC round. The vault independently verifies the candidate against stored Q. Only a verified and durably committed signature is released. Mismatch means withholding, erasure and a durable terminal failure. Retain crash-unresolved states and the existing fence. Keep the stored-Q verification path independent of the candidate signing arithmetic.

Keep key, nonce and scratch buffers inside the guarded, locked, non-forking, non-dumpable arena. Keep native signing away from managed heap buffers. Use fixed-size workspace with no dynamic allocation in a kernel or its bridge. Define a spill budget and inventory the actual frames, stack pads and callee-saved spills. The Jasmin epilogues wipe their own frames. Require reviewed C and bridge wrappers to wipe each secret-bearing spill slot on each exit. Explicitly wipe guarded buffers and verify volatile readback before reuse. Review register liveness and clear temporary secret registers where the platform ABI permits. Reject unexpected callee-saved spills or other compiler-created secret copies. Record the residual register, cache, asynchronous context and hardware exposure separately.

Use local assembly labels for inner control flow. Inspect relocation reachability and the final ELF symbol set. The verify-only worker starts by `posix_spawn` plus `exec`. Link it with public-only objects so there is no signing, nonce, vault or private-table reachability. Inspect the unstripped worker with `nm -a`, dynamic symbols and relocation/link maps. A stripped symbol list is insufficient. Browser workers retain the existing one-shot isolation and zero-secret standby policy.

## Build topology

Pin the Jasmin release archive, release packages and executable bytes. Pin the complete source and table include graph, C compiler, assembler, linker, flags and link map. Generate normalized assembly on both hosts for each same-target candidate. Fix include roots, code-generation options and the path-independent output convention at invocation. Compare byte digests. Hash the shipped ELF and the linked symbol ranges separately under its build profile. A matching demo is a compiler probe. It supplies no candidate artifact pin.

The native package uses a generated translation unit or an explicit archive dependency tracked by MoonBit. Keep per-target `moon.pkg` selection and the wrapper build stamp in the release graph. Detect edits to any included C, Jasmin, generated assembly or table input. Verify edit-to-rebuild-to-link evidence with a deliberate dependency mutation. Preserve out-of-tree build results and validate a clean build before packaging. Managed-target link manifests must show zero native objects.

## Assurance

| Level | Scope in this change | Examples |
| --- | --- | --- |
| L0 | Observation for exact inputs, host profiles and bytes | Four-target fixture parity, differential fuzzing, tool smoke tests, disassembly inspection and dudect |
| L1 | Bounded formal claim within a declared model | CBMC/Bitwuzla bounds, unwinding, safety and modeled memory |
| L2 | Deductive evidence on explicitly stated source or binary semantics | CryptoLine field identities, pinned BINSEC/Rel trace and erasure properties, checked Jasmin source discipline |
| L3 | Kernel-checked functional theorem with source and artifact binding | Future target. Requires a pinned exact implementation theorem and an audited axiom and dependency cone. |

Use MARS to record the evidence kind and its claim. MARS checker ranks are separate from this release taxonomy. An open row grants no release credit. An empirical or bounded result remains within its stated scope. Keep the two permanent trust boundaries even if further evidence is added.

A4 covers the physical timing behavior under each hardware and system profile. ADX/BMI2 presence and DOITM are distinct on x86-64. ARM DIT feature discovery and the effective PSTATE.DIT state are distinct. Record both the capability and the effective policy where relevant. No benchmark or static instruction whitelist discharges the hardware assumption.

The upstream Coq semantic-preservation theorem `it_compile_prog_to_asmP` has supported-language and successful-compilation premises. It is separate from constant-time preservation. A CT theorem outside the pinned build proof cone grants zero artifact credit. Check the actual linked code with BINSEC/Rel to scope the release's separate relational claim.

### Required verification and controls

- Run `jasmin-ct --arch=x86-64 --doit` and `--sct`, plus `jasmin-checksafety --arch=x86-64`, for every exported x86-64 Jasmin slice. Check input annotations and negative controls.
- Run `jasmin-ct --arch=armv8a --doit` for the stock ARMv8-A slices. Apply CBMC/Bitwuzla safety, unwinding and memory bounds to the C11 bridge and wide backend. Keep solver timeout and unproved bounds open.
- Use CryptoLine for carry, reduction, SafeGCD and range identities on both targets. Pin machine-readable assumptions, width bounds, preconditions and instruction mappings. Use an exact reference arithmetic model.
- Extend the three-lane C11 assembly guard. Inspect both C compilers' assembly and the checked C IR. Inspect Jasmin assembly and every linked candidate, including wipe epilogues, with `objdump` and the public/secret call graph. Analyze effective addresses and flags as well as branch and division instructions.
- Use BINSEC/Rel on the shipped object paths with published input labels, exact memory layouts and scoped observers. Check control flow, addresses and erasure. Treat uncovered exits, instructions or callees as open.
- Fail the applicable checker on deliberately tainted branch and address controls. Exercise carry and width mutants, a missing wipe, unsupported dispatch, stale generated assembly, stored-Q faults and custody crash points. Keep a positive control for each path.
- Run dudect on ARM64 and x86-64 with idle and 16-worker saturated profiles. Use fixed versus random and natural RFC 6979 rejection-boundary classes. Require `|t| < 4.5` for each acceptance run and `|t| > 10` for a deliberately leaky control. Record configuration and raw receipts.
- Run deterministic ECDSA test fixtures on native, `wasm`, `wasm-gc` and `js` wherever their capability contracts expose the operation. Use test-only signing fixtures for managed verification targets. Replay the 464 and 484 Wycheproof groups, standard BIP-340 vectors, portable-oracle differential cases and Order-13 specification fixtures. Keep toy-curve evidence scoped to its small-group model.
- Run at least 100,000 pinned-seed Tribble differential cases with the portable path and the external reference for each curve. Record the run’s total and per-suite split. Exercise encoding rejection, carry limits, infinity, zero-r/s and the fixed-window failure path. Replay exact outputs and statuses where the comparison contracts match.

## Browser, journal and multicore

R7 uses a 384-bit blinded comb (128-bit scalar blinding + projective coordinate randomization) in the portable linear-memory signer and R2 fixed-step SafeGCD30. The hashed worker bundle can cache immutable code. Only HTML uses `no-store` in the static bundle policy. Each standby worker verifies the pinned SHA-256 digest and compiles the Wasm bytes locally (rejecting external precompiled modules) and verifies full linear-memory wipe. A standby worker holds no secret. Retain the existing separate non-extractable P-256 signing path.

R8 may use an append-only framed journal with a verified in-memory anchor under exclusive `flock` and a generation fence. Preserve reserve, terminal flush, unresolved crash recovery and anti-rollback behavior through compaction. R9 consumes the resulting fault receipts and R5/R6 public kernels. For ECDSA, reject invalid lanes independently and batch-invert only nonzero public s values. For BIP-340, retain exact serial verdicts as the default. A randomized Pippenger check can assist this path. An opt-in probabilistic result requires a separate contract and a stated bound. Use independent nonzero coefficients drawn uniformly from 1 through 2^128, fresh after fixing the chunk, and exact serial fallback for failed chunks or unavailable randomness. Preserve output order and worker-loss semantics for every worker count.

## Performance receipts

Run on both native hosts with the same flags, feature policy, CPU affinity, warm-up, sample size and inputs for each comparison. Record CPU, frequency policy, compiler, revision, backend and artifact hashes. Report median, p95 and sample dispersion. Report cold and warm separately, including every enabled and forced-fallback profile. Record parsing, pre-parsed verify, signing kernel, complete durable custody, browser worker startup, signing and wipe as separate measurements. Publish no-fsync measurements only as diagnostic results. Include worker-count sweeps and batch-size distributions.

The release tracks the profile's engineering targets separately. In microseconds, the goals are 11–14 for pre-parsed secp256k1 verification and 21–25 for pre-parsed P-256 verification. Raw signing targets are 8.5–11.5 and 10.0–13.5 respectively. Browser targets are below 0.40 ms for the secp256k1 kernel and below 15 ms for one-shot ephemeral signing. Record misses with the exact qualified path and sample distribution.

The profile's historical references in microseconds are `libsecp256k1 v0.8.0` verify 17.83/18.64 and sign 12.50/14.17, with OpenSSL `ecp_nistz256` about 38.0 and 14.8. Rerun the references on each eligible host with equivalent inputs and scopes. The historical records are targets for comparison. Separate P-256 pre-parsed and cold SEC1/DER metrics. Keep the R8 durable WAL comparison separate from raw signing. Use identical fixtures, final policies and safety semantics for each comparative claim.

## Source basis

Use the dual-host `TOOLCHAIN-PROBE.md`, the `HOTPATH-PROFILE.md` round schedule and `JASMIN-KG-PACKET.md`. The project dossiers `docs/jasmin-crypto/sources/05-jasmin-2026-09-compiler-and-armv8a.md` and `06-formosa-libjade-and-ecc-implementations.md` describe upstream scope. The project hard-gate checklist and live SF-01 receipts govern release acceptance.

## Hardening refinements

- **Single-translation-unit AArch64 hot path:** Keep AArch64 4×64 wide field multiplication, squaring, reduction, SafeGCD and point arithmetic `static inline` inside dedicated public and secret C11 translation units compiled with pinned flags (`-mgeneral-regs-only` on the secret unit, verified via CBMC/Bitwuzla, three-lane `check_ct_asm.sh`, `objdump` and `dudect`). Keep stock ARMv8-A Jasmin leaves (`add256`, full-table select, checked with `jasmin-ct --arch=armv8a --doit` and `-stack-zero loop`) as separately qualified verified leaves and differential parity kernels without injecting cross-object call overhead into the ~10 ns inner field loop.
- **Separate sign and verify objects:** Compile public verification (`sfj_verify_v1`) and secret signing (`sfj_sign_attempt_v1`) into strictly separate object files (and separate Jasmin `-slice` units) so static linking can never pull signing routines, vault helpers or secret comb tables into `selune_mcw` (`nm -a` and link-map gated).
- **AArch64 `PSTATE.DIT` runtime guard:** When `HWCAP_DIT` is present at runtime on AArch64, set `PSTATE.DIT = 1` on entry to native secret kernels and restore the prior state on every exit path. Report runtime hardware posture as `enforced`, `assumed` or `unavailable` (never `enforced` on x86-64 without platform attestation), while keeping `A4` permanently open and non-upgradable.
- **L1-resident CT comb and complete addition:** Size native secret fixed-base signed Booth comb tables for L1d residency (`w=6`, 22–44 KiB rather than 148 KiB `w=7`) with complete constant-time linear table scans and complete RCB point addition without runtime scalar blinding on the native route (128-bit scalar blinding and projective coordinate randomization remain scoped to the browser 384-bit Wasm linear-memory comb in R7).
- **Proven SafeGCD step counts:** Bind constant-time iteration counts to the exact variant (`>= 590` divsteps for `delta = 1/2`, such as `10×59` or `20×30`; `>= 741` divsteps for `delta = 1`, such as `12×62` at 256 bits) with `inv(0) = 0` fail-closed, keeping variable-time inversion strictly inside public translation units unreachable from the vault.
- **x86-64 `#MULX` discipline and ELF security notes:** Issue every x86-64 64×64->128 multiply through a single reviewed inline wrapper that fixes `RDX` placement and `(hi, lo)` return ordering. Require non-executable stack notes (`.section .note.GNU-stack,"",@progbits` / `-Wa,--noexecstack`) and audit `readelf -n` on linked objects so generated assembly never drops platform CFI/BTI/IBT properties.
- **Two explicit `L2` bases and honest benchmark scope:** Record the x86-64 `L2` basis (Coq-verified compiler + `jasmin-ct --doit --sct` + `jasmin-checksafety` + binary gates) separately from the AArch64 `L2`/bounded basis (pinned C11 + CBMC/Bitwuzla + three-lane CT asm + `objdump` + `dudect` + stock ARMv8-A Jasmin `--doit`). Every benchmark comparison against `libsecp256k1` or OpenSSL explicitly discloses that those references do not perform Selûne's mandatory `CRYPTO-Q4` stored-`Q` self-verification.

