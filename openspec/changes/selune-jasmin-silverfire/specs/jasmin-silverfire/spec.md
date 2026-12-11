# Silverfire native acceleration requirements

## ADDED Requirements

### Requirement: JASMIN-SF-001 Toolchain identity

The build SHALL pin the Jasmin v2026.09.0 release assets, executable digests and complete candidate build input closure.

#### Scenario: Toolchain identity

- **GIVEN** two independently pinned host environments
- **WHEN** each host regenerates the target release manifest
- **THEN** The manifest identifies every executable and transitive input by digest. On both hosts, change a tool or included file and require manifest rejection.

### Requirement: JASMIN-SF-002 Deterministic code generation

When both hosts build the same target from identical pinned inputs, the build SHALL produce byte-identical candidate assembly.

#### Scenario: Deterministic code generation

- **GIVEN** the same pinned source and flags for one target
- **WHEN** both hosts generate assembly
- **THEN** The full assembly bytes match for that target. Rebuild each target on ARM64 and x86-64 and compare full assembly digests.

### Requirement: JASMIN-SF-003 x86-64 limb kernels

While the x86-64 accelerator is active, Silverfire SHALL use ADX/BMI2 Jasmin 4×64 arithmetic for the qualified Fp and Fn kernels on both curves.

#### Scenario: x86-64 limb kernels

- **GIVEN** the ADX/BMI2 route on each curve
- **WHEN** the runner tests each Fp and Fn assembly slice
- **THEN** The arithmetic outputs and linked carry chains match the signed-off contract. Compare against modular reference arithmetic with boundary operands and inspect emitted MULX, ADCX and ADOX.

### Requirement: JASMIN-SF-004 ARMv8-A hybrid kernels

While the ARMv8-A accelerator is active, Silverfire SHALL use stock Jasmin addition and table selection with C11 4×64 wide arithmetic.

#### Scenario: ARMv8-A hybrid kernels

- **GIVEN** an ARMv8-A build
- **WHEN** the runner resolves the complete native link map
- **THEN** Only the qualified stock leaves and C11 wide backend implement the hybrid path. Check bounds of C11 unsigned wide products and inspect the linked MUL/UMULH path.

### Requirement: JASMIN-SF-005 Jasmin source checks

Before enabling x86-64 kernels, the release SHALL pass the pinned Jasmin DOIT, speculative CT and safety checks for each exported slice.

#### Scenario: Jasmin source checks

- **GIVEN** an x86-64 candidate export
- **WHEN** the pinned source tools consume the release annotations
- **THEN** The DOIT, speculative CT and safety checks all pass. Run DOIT and speculative checks separately. Pin annotations, safety parameters and stdout/stderr.

### Requirement: JASMIN-SF-006 ARMv8-A source checks

Before enabling ARMv8-A Jasmin leaves, the release SHALL pass the pinned Jasmin DOIT check for each exported leaf.

#### Scenario: ARMv8-A source checks

- **GIVEN** an ARMv8-A candidate leaf
- **WHEN** the pinned source tool checks its annotations
- **THEN** The applicable DOIT check passes and the receipt records the narrower tool scope. Check add256 and full-table select. Report ARM speculative checking and Jasmin safety as unavailable.

### Requirement: JASMIN-SF-007 Negative assurance controls

When a check receives its in-scope defective control, the assurance suite SHALL detect the defect.

#### Scenario: Negative assurance controls

- **GIVEN** a known-good input and a deliberately defective variant
- **WHEN** the matching assurance check evaluates both
- **THEN** The positive control passes and the defective control fails. Inject a tainted branch or address, carry defect, omitted wipe and stale dependency in separate fixtures. Run a matched positive control.

### Requirement: JASMIN-SF-008 Coarse native ABI

When a caller selects a native accelerator, the bridge SHALL use one native call per complete public verify or guarded signing attempt.

#### Scenario: Coarse native ABI

- **GIVEN** the two native ABIs and guarded frame contract
- **WHEN** a caller invokes each valid operation
- **THEN** The entry count, layout and caller-visible status match the contract. Scope the call count by operation. Verify sizes, offsets, status codes and pointer lifetime on both ABIs.

### Requirement: JASMIN-SF-009 Native secret workspace

While a native signing attempt is active, Silverfire SHALL confine secret buffers to the guarded, locked, non-forking, non-dumpable workspace.

#### Scenario: Native secret workspace

- **GIVEN** a guarded vault and adversarial invalid handles
- **WHEN** the vault starts and completes signing attempts
- **THEN** Only valid frame extents receive secret buffers and no kernel or bridge allocates. Inspect and test allocations, guarded frame extent, transient spills and invalid-handle rejection.

### Requirement: JASMIN-SF-010 Stack and buffer erasure

When a native kernel returns on any exit, Silverfire SHALL erase its secret stack slots and guarded scratch before reuse.

#### Scenario: Stack and buffer erasure

- **GIVEN** every reachable candidate exit
- **WHEN** the test runner inspects the actual linked code and reads back scratch
- **THEN** Secret stack slots and guarded scratch are zero before reuse. Inspect the actual epilogues, C spills and guarded buffer readback on success and error paths.

### Requirement: JASMIN-SF-011 Dispatch and fallback

When a candidate lacks a required public capability or release qualification, Silverfire SHALL select its qualified baseline before accessing secrets.

#### Scenario: Dispatch and fallback

- **GIVEN** native capability and qualification masks
- **WHEN** a required bit or profile is absent
- **THEN** The selected public dispatch target is the existing baseline. Mask ADX and BMI2 separately, disable the ARM profile and force an in-flight failure. Verify selection and absence of a second attempt.

### Requirement: JASMIN-SF-012 Four-target oracle parity

When replaying deterministic fixtures, Silverfire SHALL match the portable MoonBit outputs and statuses across native, wasm, wasm-gc and js.

#### Scenario: Four-target oracle parity

- **GIVEN** shared fixtures and a portable MoonBit oracle
- **WHEN** the runner evaluates the supported operations on all four targets
- **THEN** The canonical outputs and status values match. Compare supported operations and use test-only signer fixtures for managed verification targets. Include range and encoding failures.

### Requirement: JASMIN-SF-013 Reference suites

Before release, Silverfire SHALL pass both Wycheproof groups and the applicable BIP-340 and Order-13 fixtures.

#### Scenario: Reference suites

- **GIVEN** the two Wycheproof groups and the BIP-340 and Order-13 fixtures
- **WHEN** the runner replays each group's applicable targets
- **THEN** Each group passes in its declared scope. Replay the 464/464 and 484/484 groups. Keep Order-13 results scoped to the toy model.

### Requirement: JASMIN-SF-014 Fixed-window nonce derivation

When ECDSA derives a nonce, Silverfire SHALL preserve the SF-01 retry_idx + 5 schedule and its pinned-order exhaustion behavior.

#### Scenario: Fixed-window nonce derivation

- **GIVEN** attempts at the first retry and retry limit
- **WHEN** the sampler runs with accept and reject fixtures
- **THEN** The round count is fixed for each public retry index and exhaustion returns the existing terminal status. Check attempt 0 and the retry limit, natural rejection, exhaustion and invalid-order negative controls.

### Requirement: JASMIN-SF-015 Stored-key self-verification

When a signing attempt produces a candidate, the vault SHALL verify it against the stored public key before release.

#### Scenario: Stored-key self-verification

- **GIVEN** an independent stored Q and a signing fault control
- **WHEN** the vault checks a candidate
- **THEN** The verification result, durable terminal state and release decision agree. Use CRYPTO-Q4 stored-Q fault controls. Require withholding and a durable failure on mismatch.

### Requirement: JASMIN-SF-016 Durable nonce lifecycle

When a native signing attempt crosses a custody transition, the vault SHALL preserve the existing one-use reservation, terminal flush and crash fence.

#### Scenario: Durable nonce lifecycle

- **GIVEN** a one-use reservation and the custody fault matrix
- **WHEN** the system restarts after interruption at each transition
- **THEN** The attempt remains fenced and the nonce cannot be reused. Model reserve, sign, verify, terminal flush, restart and compaction. Replay the existing I/O fault fixtures on the implementation.

### Requirement: JASMIN-SF-017 C11 bounded safety

Before enabling the ARMv8-A candidate, the release SHALL pass CBMC with Bitwuzla on the C11 bridge and wide arithmetic.

#### Scenario: C11 bounded safety

- **GIVEN** the ARM bridge and C11 wide backend
- **WHEN** CBMC evaluates the pinned bounds and unwind assumptions
- **THEN** All scoped memory and arithmetic properties pass without incomplete unwinding. Pin complete targets, safe-argument contracts, unwind completeness, object bounds and arithmetic checks.

### Requirement: JASMIN-SF-018 Machine-code constant-time scope

Before enabling a native candidate, the release SHALL pass a scoped relational check of the linked control flow, addresses and erasure.

#### Scenario: Machine-code constant-time scope

- **GIVEN** the release ELF and exact public and secret input labels
- **WHEN** the relational checker evaluates every reachable scoped path
- **THEN** Linked control flow, addresses and secret erasure satisfy the modeled properties. Replay bound linked objects, full call coverage and both analyzer input classes. Reject unmodeled instructions or exits.

### Requirement: JASMIN-SF-019 Three-lane guard

When assembling a release candidate, the release SHALL check C assembly, C IR and native linked disassembly for applicable secret-path violations.

#### Scenario: Three-lane guard

- **GIVEN** the pinned compilers and actual linked objects
- **WHEN** the guard evaluates C assembly, C IR and native disassembly
- **THEN** The exact applicable forbidden operations are absent from the classified secret paths. Run GCC and Clang at O2 with assembly plus Clang IR. Inspect Jasmin output and linked paths with objdump and exact function maps.

### Requirement: JASMIN-SF-020 Dual-host timing gate

Before enabling a native candidate, the release SHALL pass the pinned dudect acceptance profiles on ARM64 and x86-64.

#### Scenario: Dual-host timing gate

- **GIVEN** both host profiles with fixed/random and natural-rejection fixtures
- **WHEN** the runner measures idle and saturated timing
- **THEN** Each acceptance class clears the threshold and the leaky control is detected. Record idle and 16-worker saturation, fixed/random and natural rejection classes, each |t| < 4.5 and a leaky |t| > 10 control.

### Requirement: JASMIN-SF-021 Differential fuzzing

Before release, Silverfire SHALL replay at least 100,000 pinned-seed Tribble differential cases against the portable path and reference implementations.

#### Scenario: Differential fuzzing

- **GIVEN** the pinned corpus, seeds and reference versions
- **WHEN** the runner executes the Tribble differential matrix
- **THEN** Each comparable output and status agrees across the applicable oracles. Record seed, corpus, curve and operation split, oracle revisions and failures.

### Requirement: JASMIN-SF-022 Verify-only worker linkage

While the native worker pool runs, Silverfire SHALL use posix_spawn plus exec of a worker with a verify-only link closure.

#### Scenario: Verify-only worker linkage

- **GIVEN** the unstripped audit twin, shipped ELF and link map
- **WHEN** the supervisor starts a native verifier
- **THEN** The worker is launched by spawn and exec with no reachable signing or secret implementation. Check nm, relocations, worker launch and exit receipts. Check both release ELF and unstripped audit twin.

### Requirement: JASMIN-SF-023 A4 hardware timing boundary

The release SHALL record hardware DOIT/DIT as a permanently open, non-upgradable trust boundary.

#### Scenario: A4 hardware timing boundary

- **GIVEN** a release profile with measured or modeled CT evidence
- **WHEN** the release stamps the evidence records
- **THEN** The hardware assumption remains open and non-upgradable. Record CPU, runtime state and policy for DOITM or DIT. A timing or instruction result cannot close A4.

### Requirement: JASMIN-SF-024 Coq constant-time proof cone

The release SHALL record unlinked Coq constant-time preservation as a permanently open, non-upgradable trust boundary.

#### Scenario: Coq constant-time proof cone

- **GIVEN** the pinned compiler build and its certificate sources
- **WHEN** the release evaluates the proof import cone
- **THEN** The unlinked CT theorem receives zero compiler artifact credit. Trace the pinned compilation theorem and proof imports. An unlinked CT result receives zero artifact credit.

### Requirement: JASMIN-SF-025 Evidence ceiling and provenance

The release SHALL cap Jasmin implementation evidence at L2 until a kernel-checked functional proof binds the exact shipped implementation.

#### Scenario: Evidence ceiling and provenance

- **GIVEN** a claim about exact Jasmin source or emitted instructions
- **WHEN** the release derives the claim's scope from the supplied evidence
- **THEN** Each evidence item retains its original kind and the candidate stays at or below L2. Review the exact evidence kind, artifact, premises, proof dependencies and code pins. Preserve the evidence classes when a stronger result is added.

### Requirement: JASMIN-SF-026 Matched benchmark scopes

When publishing a latency comparison, the release SHALL compare matching workload scopes and publish per-host configuration, median and p95.

#### Scenario: Matched benchmark scopes

- **GIVEN** per-host artifact pins and equivalent reference workloads
- **WHEN** the benchmark report compares candidates and baselines
- **THEN** Each comparison exposes its exact scope, median and p95. Separate parsed and end-to-end verify, signing-only and durable custody, and browser startup and kernel timings.

### Requirement: JASMIN-SF-027 Field-domain correctness

When operating on Fp or Fn, the kernels SHALL preserve the curve-specific residue representation and return the specified canonical result at the bridge.

#### Scenario: Field-domain correctness

- **GIVEN** the four curve and modulus domains
- **WHEN** the field runners evaluate boundary and carry inputs
- **THEN** The typed representations preserve the reference residue and canonical output. Cover widened Montgomery subtraction, top carry, separate constants, secp256k1 folding, fixed-step inversion and zero handling.

### Requirement: JASMIN-SF-028 Secret comb selection

When signing with a fixed-base comb, the kernel SHALL preserve the blinded scalar width and select entries with a full masked scan.

#### Scenario: Secret comb selection

- **GIVEN** the widest blinded scalar and fixed-base table manifest
- **WHEN** the comb processes a final-carry or zero-digit case
- **THEN** The output matches the reference and reads the same table addresses. Test final carry, zero digit, signed negation, infinity, table digest and the actual emitted address trace.

### Requirement: JASMIN-SF-029 Portable target boundaries

While a portable target runs, Silverfire SHALL preserve the existing pure MoonBit crypto path and the target's signing capability boundary.

#### Scenario: Portable target boundaries

- **GIVEN** wasm, wasm-gc and js release builds
- **WHEN** the runner inspects capability and link manifests
- **THEN** The builds expose the expected capabilities and link no native objects. Check managed target link manifests, capability surfaces and the separate non-extractable P-256 browser path.

### Requirement: JASMIN-SF-030 Browser worker lifecycle

When a browser receives a secp256k1 signing request, the one-shot worker SHALL erase its linear-memory secret state before termination.

#### Scenario: Browser worker lifecycle

- **GIVEN** a browser worker and a request with a success or failure outcome
- **WHEN** the one-shot worker returns or is cancelled
- **THEN** The worker drains and wipes before its terminal acknowledgement, with isolation on abnormal loss. Exercise success, cancellation, error, wipe counterchecks and a zero-secret standby worker.

### Requirement: JASMIN-SF-031 Native dependency freshness

When a native input changes, the build SHALL invalidate the affected MoonBit native object and release receipt.

#### Scenario: Native dependency freshness

- **GIVEN** a known-good incremental native build
- **WHEN** a transitive C, assembly or table input changes
- **THEN** The old manifest is rejected and the new build links the updated bytes. Mutate a transitive include and a generated table. Compare incremental build, clean build and final linked ranges.

### Requirement: JASMIN-SF-032 Indexed batch results

When a multicore verification chunk completes or fails, Silverfire SHALL preserve the exact per-index serial API verdicts.

#### Scenario: Indexed batch results

- **GIVEN** valid and invalid public chunks under varying worker counts
- **WHEN** the worker completes, fails or becomes unavailable
- **THEN** The API returns the contract's deterministic indexed verdicts or worker-loss status. Test zero s, malformed members, entropy failures, invalid chunks, WorkerLost and deterministic order for W = 1..16.

### Requirement: JASMIN-SF-033 Release gates and live pins

Before shipping, the release SHALL pass the Silverfire hard gates with live source and shipped-artifact bindings.

#### Scenario: Release gates and live pins

- **GIVEN** the exact release commit, objects and receipt pins
- **WHEN** the gate evaluates the candidate and its fallback
- **THEN** Every applicable gate is complete and the two permanent boundaries stay visible. Run CAG-01..36, WD-CAG-001..006, the existing receipt checks, MARS check/audit and the bounded audit. Leave unfinished lanes open.

### Requirement: JASMIN-SF-034 Target-specific release claims

When describing an enabled target, the release documentation SHALL identify its backend, fallback, checked artifacts and applicable evidence scope.

#### Scenario: Target-specific release claims

- **GIVEN** the per-target release manifests
- **WHEN** a documentation review compares the published claims
- **THEN** Each active route and fallback has the scope recorded in its manifest. Inspect README.md and site/silverfire/. Verify that the ARM labels name the hybrid and the portable labels name the actual capability.

### Requirement: JASMIN-SF-035 Suite-specific group verification

When a native verifier accepts an ECDSA or BIP-340 input, it SHALL satisfy the selected suite's group equation and range rules.

#### Scenario: Suite-specific group verification

- **GIVEN** suite-valid, exceptional and malformed inputs
- **WHEN** the native verifier evaluates the group equation
- **THEN** Each result matches the selected suite's reference rules. Check complete point formulas and equality cases, including ECDSA r+n and BIP-340 even-y and tagged challenge boundaries.
