# Workflow: from experiment to proof

This document gives one path from an idea to a proved artifact. It uses the five ontology phases `experiment`, `specify`, `build`, `test`, `prove`. Each phase names its tools, its input and output artifacts, the exact `selune` command, the evidence level, and the hand-off to the next phase. A step that has no `selune` command or where two tools cover the same claim is marked with a `GAP` line.

Evidence levels follow the MARS lattice. `L0` is empirical evidence such as tests and measurements. `L1` is a bounded model check. `L2` is implementation deduction such as `moon prove`, Jasmin code generation, and bounded C checking. `L3` is a kernel-audited proof in Lean. A lower level never upgrades a higher claim.

All commands run from the repository root. Heavy commands run under `systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- <command>` unless `selune` already wraps them.

> **Current `master` RC3 status (`28fdeb4c`, `2026-12-23`):** The latest tagged releases are platform `v0.7.0` (`2026-12-12`) and Silverfire `silverfire-v1.1.0` (`2026-12-22`). `master` (`28fdeb4c`) is ahead of both tags and pins **MoonBit 1.0 RC3** (`moonc v1.0.0-rc3+59b6157b9 (2026-12-22)`, `moon 0.1.20261218 (6ec65ea 2026-12-18)`, `moonrun 0.1.20261218`, `moonbitlang/core 1.0.0-rc3+59b6157b9`, `moonc-prove 1.0.0-rc3+59b6157b9`, `moonbitlang/x@0.5.10`) in [`toolchain.lock`](../../toolchain.lock) (raw `toolchain.lock` file SHA-256 `tc:sha256:f704dcecdda327cd1f334fa980df0a827aba012725203b1f504b3523781a9a5a`; Q05 resolved lock-set digest from `libs/toolchain/cmd` `lock-digest --lock toolchain.lock`: `tc:sha256:19e98fe384ec426a88b423c8f0097bddc829177b114d3bf98d62fd933a8d4156`). Pinned verification tools on `master` RC3 include `mars1 1.1.0` (accepting `mars 1.0` and `mars 1.1` modules; `21/21` EARS reader conformance vectors on Linux x86-64), `z3 5.5.0`, `cvc5 1.5.0`, `bitwuzla 0.11.1`, `cbmc 6.11.0`, `lean 4.36.0`, `veil 2.0`, `quint 0.35.0`, `drwatt 0.3.0`, `openspec 2.2.0`, `jasmin 2026.09.0`, `easycrypt 2026.10`, `binsec 0.11.3`, `clang 23.1.3`, and `graphify 0.9.121` (some architecture-specific binary pins remain `NEEDS-RUN` in `toolchain.lock`). Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it. Proposed commands referenced elsewhere in the Silverfire manual (`./bin/selune docs sync-receipts`, `./bin/selune formal quint-gate`) remain unshipped proposals.

## 1. Experiment

### Purpose

The experiment phase finds whether an idea is worth specifying. It explores behavior on small models and on pinned examples. It does not prove a claim.

### Tools and artifacts

| Item | Value |
|---|---|
| Tools | Quint (exploration and simulation), Graphify (code search only) |
| Input artifacts | Idea or issue text; pinned examples such as `curve-params.json` and the frozen oracle corpus; existing `.qnt` models |
| Output artifacts | Quint trace or simulation result; list of candidate invariants; list of rejected ideas with the trace that rejects them |
| selune command | `./bin/selune sim <dst\|dst-one\|conformance>` for deterministic simulation and Quint ITF trace replay; there is no direct Quint command in `selune` |
| Evidence level | `L0` for simulation traces; `L1` only when the same Quint model is later model-checked with mutants in the specify and test phases |
| Hand-off | Candidate invariants and the Quint model file go to the specify phase. A trace that contradicts the idea stops the path. |

Quint overlaps with the specify phase because the same `.qnt` file is first simulated and later checked. The split is the mode of use. Simulation explores. Model checking with mutants falsifies.

GAP: Quint has no `selune` command. The operator runs `quint` directly and records the Quint version `0.35.0`. `selune sim` replays a recorded ITF trace but it does not run Quint itself.

GAP: Graphify has no `selune` command. It is a search aid in this phase only and it gives no evidence.

## 2. Specify

### Purpose

The specify phase fixes what the code must satisfy before the code exists. It pins constants, states requirements, assigns each claim to one evidence lane, and records assumptions and exclusions.

### Tools and artifacts

| Item | Value |
|---|---|
| Tools | DrWatt `0.3.0` and OpenSpec `2.2.0` (requirements), MARS (`mars1 1.1.0` obligation ledger accepting `mars 1.0` and `mars 1.1` modules), Quint `0.35.0` (protocol model), Veil `2.0` (state-machine specification) |
| Input artifacts | Candidate invariants from the experiment phase; external standards and pinned constants; out-of-scope list |
| Output artifacts | `requirements.json` with EARS sentences; OpenSpec change folder; `obligations.mars` ledger with one row per claim; Quint model with invariants and mutants; Veil specification where a state machine is specified; assumptions `A1` to `A5` and exclusions `OOS-01` and following |
| selune command | `./bin/selune mars check spec/SELUNE.mars [--fresh] [--exercise] [--moonprove] [--format json]` checks pins, schemas, and digests for the platform ledger. For a change ledger, use the same form with that ledger path, for example `./bin/selune mars check openspec/changes/selune-ecdsa/obligations.mars --fresh`. Exit `0` means no error diagnostics. |
| Evidence level | No proof yet. The ledger gives traceability only. Quint invariants checked in this phase give `L1` when each invariant kills its mutant. |
| Hand-off | The frozen ledger, the Quint model, and the pinned constants go to the build phase. The build phase may not change a requirement. A requirement change returns to this phase. |

DrWatt writes EARS requirements. OpenSpec holds the change that owns them. MARS (`mars1 1.1.0`, with `21/21` EARS reader conformance vectors on Linux x86-64 and `34` tracked `.mars` files at `28fdeb4c`: `21` `mars 1.0` and `13` `mars 1.1`) binds each requirement to a file digest and to one primary lane such as `moon-prove`, `lean4`, `model-check`, `ct-receipt`, or `oracle-replay`. This binding is the control that stops one passing receipt from being counted for a different claim.

Veil overlaps with Quint and with Lean. Veil states a state machine for protocol reasoning. Quint checks the same protocol by bounded simulation. Lean proves the algebra that the protocol uses. The three artifacts are different. The overlap is in the subject, not in the evidence.

GAP: DrWatt has no `selune` command. The operator runs the Rust `drwatt` tool directly and commits `requirements.json`. `selune mars check` detects a stale EARS digest but it does not author requirements.

GAP: OpenSpec has no `selune` command. The operator edits the change folder directly. `selune mars check` reads the ledger that refers to it.

GAP: Veil authoring has no `selune` command. `./bin/selune spec-build` builds the Lean and Veil tree and `./bin/selune verify-lean` audits it, but neither command authors a Veil specification.

## 3. Build

### Purpose

The build phase writes the implementation against the frozen specification. Every function corresponds to a resolution or a ledger row. No new claim is introduced in this phase.

### Tools and artifacts

| Item | Value |
|---|---|
| Tools | MoonBit (`moon 0.1.20261218`, `moonc v1.0.0-rc3+59b6157b9`, `moonbitlang/x@0.5.10`), Jasmin `2026.09.0` (assembly kernels) |
| Input artifacts | `obligations.mars`; Quint model; pinned constants; OpenSpec resolutions |
| Output artifacts | MoonBit packages under `libs/`; proof kernels under `proofs/`; Jasmin sources under `libs/crypto_jasmin/jazz/`; generated assembly under `libs/crypto_jasmin/gen/`; C shims under `libs/crypto_ffi/csrc/` |
| selune command | `./bin/selune test [--all-targets] [--fail-fast] [lib]` compiles and runs `moon test --deny-warn`. There is no separate `selune build` command. |
| Evidence level | `L0`. Compilation and unit tests show that examples behave. They prove no universal claim. |
| Hand-off | The built tree with a clean test run goes to the test phase. A compile failure or a test failure returns to this phase. |

MoonBit is the implementation language. Jasmin is a second implementation language for the x86-64 and ARM64 cryptographic kernels. The two overlap where a Jasmin kernel and a MoonBit kernel compute the same field operation. The ledger names one of them as the shipped symbol. The other is a reference or a target-specific replacement. A proof about the reference does not cover the shipped symbol.

GAP: MoonBit compilation has no dedicated `selune build` command. The operator uses `moon build` and `moon check` directly or uses `selune test` as the compile gate.

GAP: Jasmin compilation has no `selune` command. The operator runs `make -C libs/crypto_jasmin` with `jasminc 2026.09.0`. `selune` checks the constant-time digest and MARS pins the generated assembly, but `selune` does not invoke `jasminc`.

## 4. Test

### Purpose

The test phase runs every falsifiable check that is not a proof. It runs unit and oracle tests, bounded model checks, fuzzing, bounded C checking in its test mode, the constant-time gate, and the Warden regression gate. A failure in this phase is a defect. A pass in this phase is not a proof.

### Tools and artifacts

| Item | Value |
|---|---|
| Tools | MoonBit test runner, Quint (mutant checks), CBMC in bounded test use, the constant-time gate, Tribble fuzzing, Warden |
| Input artifacts | Built tree from the build phase; frozen oracle corpus and Wycheproof files; Quint mutants; C harnesses |
| Output artifacts | Test receipts; Quint mutant receipt; Tribble execution count; constant-time receipt bound to source digest, build flags, toolchain, target, and binary digest; Warden gate table |
| selune command | `./bin/selune test [--all-targets] [lib]`; `./bin/selune sim <dst\|dst-one\|conformance>` for trace replay; `./bin/selune tribble [args...]` for fuzzing; `./bin/selune ct-gate [--manifest FILE] [--binary PATH] [--receipt FILE] [--json] [--neg-control]` for the four-stage compiled constant-time gate; `./bin/selune check-ct-digest [RECEIPT]` for receipt digest verification; `./bin/selune warden gate [--root DIR] [--scope all\|crypto] [--strict]` for the regression gate; `./bin/selune hygiene [--docs\|--full\|--strict]` for the combined pre-commit gate |
| Evidence level | `L0` for tests, oracle replay, fuzzing, and timing measurement. `L1` for Quint bounded checks. CBMC gives `L2` only up to its unwind bound and only when unwinding assertions pass. The constant-time gate gives a scoped `ct-receipt` and never a universal proof. |
| Hand-off | All receipts with their tree digest go to the prove phase. The prove phase checks that each receipt binds the same tree. A stale digest blocks the hand-off. |

The constant-time gate needs at least 10,000 timing samples, a clean statistic below the threshold, and a deliberately leaky control above the threshold. If the leaky control passes, the harness cannot see leaks and the gate refuses the receipt. Branch-free source alone is recorded as `StaticSourceOnly` and never passes. Native constant-time requalification of the RC3-touched crypto sources is separate work; earlier receipts do not cover it.

CBMC overlaps with the prove phase. In this phase CBMC runs as a bounded bug finder on C harnesses. In the prove phase the same tool runs with unwinding assertions as an `L2` bounded proof. The difference is the harness, the bound, and the assertion setting. The receipt must record all three.

Warden overlaps with MARS. MARS states the obligation. Warden checks at gate time that sources, mirrors, and receipts still match the statement. Warden enforces honesty. It does not prove the obligation.

GAP: Quint mutant execution has no `selune` command. The operator runs `quint` directly. `selune mars check spec/SELUNE.mars --exercise` recompiles Quint IR and replays ITF traces, but the mutant run itself is external.

GAP: Wycheproof and oracle replay have no single `selune` command. They run through package tests and through the formal bridge replay. The receipt names the corpus digest so the prove phase can bind it.

## 5. Prove

### Purpose

The prove phase discharges the universal claims that the specify phase assigned. Each claim is discharged by its one primary lane. The phase ends with receipts bound to one clean tree.

### Tools and artifacts

| Item | Value |
|---|---|
| Tools | `moon prove` (`moonc-prove 1.0.0-rc3+59b6157b9`, Why3 `1.7.2`, Z3 `5.5.0`, CVC5 `1.5.0`), Lean `4.36.0` and Veil `2.0`, Jasmin `2026.09.0` and EasyCrypt `2026.10`, CBMC `6.11.0` with Bitwuzla `0.11.1`, MARS (`mars1 1.1.0` ledger audit) |
| Input artifacts | Built tree; test receipts from the test phase; `obligations.mars`; Lean statements; Jasmin sources; EasyCrypt theories under `proofs/jasmin/` |
| Output artifacts | `moon prove` discharge count under both the `default` and `--machine-int` preludes; Lean `ProofAudit` with zero `sorry` and standard axioms only; EasyCrypt compilation of all theories with zero `admit`, zero `axiom`, and zero warnings; CBMC property count with unwinding assertions; MARS ledger check with zero diagnostics (`v0.3.1` baseline pinned `606` of `606` pins; `master` `28fdeb4c` tracks `34` `.mars` files) |
| selune command | `./bin/selune prove [--machine-int] [--jobs N] [--timeout SEC] [pkg\|all]`; `./bin/selune verify-lean [--receipt FILE]`; `./bin/selune spec-build [--receipt FILE]`; `./bin/selune formal <probe\|dogfood\|verify\|cbmc>` and in particular `./bin/selune formal verify --manifest <manifest.json> [--replay] <receipt.json>`; `./bin/selune mars check spec/SELUNE.mars --fresh` for the final platform-ledger audit, and the same form with each change ledger path (for example `./bin/selune mars check openspec/changes/selune-ecdsa/obligations.mars --fresh`). `./bin/selune hygiene --full` is the repository-wide entry point because it runs `mars check --fresh` on every tracked `.mars` ledger |
| Evidence level | `L3` for Lean kernel-audited theorems on their stated models. `L2` for `moon prove`, Jasmin Coq-verified code generation, EasyCrypt proofs of the extracted Jasmin model, and CBMC with passing unwinding assertions. `L1` remains the ceiling for Quint. `L0` remains the ceiling for tests and timing. The release ceiling for compiled binaries is `L2`. |
| Hand-off | The proved tree and all receipts go to release. Release re-runs `./bin/selune hygiene --full`, `./bin/selune warden gate`, and `./bin/selune mars check spec/SELUNE.mars --fresh` on the clean tree and publishes only when all three exit `0`. The `hygiene --full` run already sweeps every tracked `.mars` ledger with `mars check --fresh`, so no bare `mars check --fresh` without a ledger file is used. |

`moon prove` and Lean overlap on arithmetic. `moon prove` discharges contracts on shipped MoonBit symbols through Why3 and SMT solvers. Lean proves the algebraic identity over every group element on a Lean model. The first covers the shipped symbol. The second covers the mathematics. Neither replaces the other. Where unsigned bitwise operators block in-place proving, a mirror kernel is proved and Warden `WD-DRIFT-001` checks that the mirror and the shipped source stay aligned.

Jasmin and EasyCrypt overlap with Lean. Lean proves curve laws on a model. Jasmin compiles the kernel with a verified compiler. EasyCrypt proves that the extracted Jasmin program satisfies its specification. The three steps cover model, code generation, and program specification. A Lean proof alone does not cover the compiled assembly.

CBMC proves memory safety and integer properties of C shims up to the stated bound. It does not prove MoonBit arithmetic and it does not prove constant-time behavior of the linked binary. Linked binary constant-time verification stays deferred. The ledger records it as an open row and no test receipt upgrades it.

GAP: EasyCrypt checking has no `selune` command. The operator runs `proofs/jasmin/check.sh`, which checks tool versions against `proofs/jasmin/MANIFEST.txt`, regenerates assembly, diffs fresh `jasmin2ec` extraction, audits lemmas, and compiles all theories. The extracted and extracted-lowering loops run `easycrypt compile -no-eco` without explicit prover flags and take provers from the private `why3.conf`. Only the proof loop runs `easycrypt compile -no-eco -p Z3 -p CVC5`. `proofs/jasmin/selftest.sh` runs the negative controls for that script and needs no install.

GAP: CBMC has only a partial `selune` command. `./bin/selune formal cbmc` runs the formal bridge CBMC lane. The full Silverfire CBMC suites run through repository harnesses and `make` targets. The receipt must name the harness, the unwind bound, and the negative control result.

GAP: There is no single top-level `./bin/selune prove-all` command that runs `moon prove`, Lean, EasyCrypt, and CBMC in one invocation and binds them to one tree digest (`./bin/selune mars prove-all` is a MARS-specific subcommand, not a full multi-prover orchestrator). The operator runs the four commands above in order and checks that each receipt names the same tree. `./bin/selune hygiene --full` is the closest combined gate, but it is a hygiene gate and not a proof orchestrator.

## Summary of the path

| Phase | Primary selune command | Evidence ceiling | Output that the next phase consumes |
|---|---|---|---|
| experiment | `./bin/selune sim` (replay only) | `L0`, `L1` after mutant checks | Candidate invariants and Quint model |
| specify | `./bin/selune mars check spec/SELUNE.mars` | Traceability, `L1` for checked Quint invariants | Frozen `obligations.mars` and pinned constants |
| build | `./bin/selune test` (compile gate) | `L0` | Built tree with clean unit tests |
| test | `./bin/selune test`, `./bin/selune tribble`, `./bin/selune ct-gate`, `./bin/selune warden gate` | `L0`, `L1`, bounded `L2` | Receipts bound to the tree digest |
| prove | `./bin/selune prove`, `./bin/selune verify-lean`, `./bin/selune formal verify`, `./bin/selune mars check spec/SELUNE.mars --fresh` | `L2`, `L3` on Lean models | Proved tree and bound receipts for release |

A claim is done only when its primary lane has produced its receipt on the current tree, its negative control has failed as designed, and MARS and Warden both accept the binding. Any other state is recorded with the result words `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, or `tool-error`. A tool that did not run is `NEEDS-RUN`.
