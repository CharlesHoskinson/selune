# MARS 1.0 verification summary

> **Current toolchain status (`28fdeb4c`, `2026-12-23`):** The compiler in [`libs/mars/`](../libs/mars/README.md) now targets **MoonBit 1.0 RC3** (`v1.0.0-rc3+59b6157b9`) and ships committed `mars1 1.1.0` on `master`, accepting both `mars 1.0` and `mars 1.1` modules (`34` tracked `.mars` files: `21` `mars 1.0` and `13` `mars 1.1`; `21/21` EARS reader conformance vectors on Linux x86-64). See the [MARS 1.1 specification](spec/MARS-1.1.md). The audited counts, checklist steps, and integration checks below preserve the historical MARS 1.0 verification baseline originally run on MoonBit 1.0 RC1.

In the historical MARS 1.0 verification baseline, the native MoonBit 1.0 RC1 MARS 1.0 compiler (`libs/mars/`, invoked via `./bin/selune mars`) checked two independent modules. Token escrow covers all ten of its source requirements. The Selûne example binds the existing commit-queue model, its proof file and the queue requirement from the platform manifest. All pure MoonBit library tests across `wasm`, `native`, and `js`, the native `mars1 self-test` regression suite, and all ten new-project checklist steps (`mars1 verify-checklist`) passed with zero Python code in MARS. Both examples have outstanding implementation obligations.

| Audited result | Token escrow | Selûne commit queue |
| --- | ---: | ---: |
| Source requirements covered / present | 10 / 10 | 1 / 18 |
| Rows in the resolved graph | 12 | 10 |
| Inductive model proofs | 4 | 7 |
| Implementation proofs | 1 | 0 |
| Outstanding implementation requirements | 3 typed journal obligations | 1 open refinement |

Escrow's implementation theorem establishes that debiting one unit decreases a funded natural-number balance. The three journal obligations concern monotonicity, replay and reordering. Selûne's seven model proofs cover five individual invariants and two named aggregates. Its open requirement calls for a proof that production transitions preserve the model invariants. [Escrow obligations](examples/token_escrow/obligations.mars) · [Queue obligations](examples/selune_commit_queue/obligations.mars)

## What changed in the language

A versioned module imports other modules by hash. The parser preserves multiline Lean terms and rejects repeated singleton fields and trailing tokens. An imported obligation becomes a typed hypothesis through `USES`. Named subjects specify which values the hypotheses share. An explicit rebinding records any change of subject name. Signature rows emit their expected types, including when proof work remains. [Language specification](spec/MARS-1.0-SPEC.md) · [Grammar](spec/GRAMMAR.ebnf)

DrWatt coverage binds the source UID and statement digest. OpenSpec deltas require a pinned ruling for changes to `THE`. Consumers can read resolved rows, edges and source identities from the versioned graph. A gate sidecar binds a review to the row and module hashes. [Interoperability specification](spec/DRWATT-OPENSPEC-INTEROP.md) · [Schemas](schemas/)

Quint search produces observations at the declared bounds. Veil can establish an invariant for every reachable model state. A Lean implementation proof can use that invariant through a stated refinement. The auditor checks the nominated declaration against the expected type, including universe parameters, transitive axioms and compiler flags. The examples explicitly budget the runtime hooks reached by the audit. Their native Veil proofs use standard logical axioms. [Binding](spec/QUINT-VEIL-LEAN-BINDING.md) · [Trust model](spec/MARS-TRUST-MODEL.md) · [Auditor](../libs/mars/lean/MarsAudit.lean)

## New-project checklist

| Step | Result on token escrow |
| ---: | --- |
| 1 | DrWatt validated ten source requirements. Strict EARS checking found zero defects and zero warnings. |
| 2 | Veil explored the finite model and reached the settled state. Two mutants produced exactly their declared violations. |
| 3 | The graph resolved all ten source identities, all four model mappings and the compiled IR pin. |
| 4 | Native Veil checked the three constituent invariants and their conjunction. MARS audited the four named declarations. |
| 5 | Editing one EARS sentence made its covering row stale. |
| 6 | Removing the funding premise broke the Lean proof. A separately weakened drop certificate failed the MARS audit. |
| 7 | Replacing the conclusion with `True` produced a closed-proposition diagnostic. |
| 8 | Weakening the funding condition caused a proof-type mismatch. |
| 9 | The full audit printed the three outstanding journal types and checked the established rows. |
| 10 | A renamed copy passed checking and coverage with its original Quint, Lean and DrWatt files and zero project-specific glue scripts. |

The checklist uses the native MoonBit `mars1 verify-checklist` subcommand and a declarative `checklist.toml` fixture. Its transcript records commands, output and expected failures. [Verification transcript](examples/VERIFY-REPORT.md) · [Checklist fixture](examples/token_escrow/checklist.toml) · [Native compiler](../libs/mars/README.md)

## Independent integration checks

- The escrow search produced 12 matrix cells. All four baseline properties held. The duplicated-lock mutant violated conservation and the conjunction. The missing-receipt mutant violated the receipt property and the conjunction.
- A depth-one check missed the escrow settlement witness. Depth two reached it. The bounded driver also accepted a numeric Quint instance parameter and rejected an unknown parameter. A seeded simulation reached the queue cancellation witness.
- The compiler replayed a two-state ITF counterexample and confirmed its final violation. The negative controls used an impossible transition and a legal trace with a false claim about the final state. Both failed replay. In a separate conformance run, an authorized local adapter reproduced a two-state transfer. A rejecting adapter caused the command to fail.
- A cross-module Lean fixture consumed a universally quantified hypothesis through a renamed subject. Removing that hypothesis from the nominated theorem caused a type mismatch.
- A second fixture projected the receipt flag from an escrow state. Its implementation theorem consumed the model theorem on the same reachable state. Lean checked an initial-state witness and a counterexample after removal of the reachability premise. The audit accepted the bound theorem and rejected both a mismatched theorem and an unpinned implementation source. This fixture exercised the refinement mechanism separately from the two shipped modules.
- The strict Lean audit rejected an indirect custom axiom, the wrong declaration type and a signature ending in a reducible alias for `True`. It accepted a substantive signature with `True` as a premise.
- Draft 2020-12 validation accepted all three schemas and both audited example graphs. The native search and ITF reports validated against the diagnostic schema. The core specification and compiler scan found zero project-specific names from the brief.

The compiled escrow IR has SHA-256 `b561d04a61758e3bb8c849ddbc5ac082b8063dcf53c299992078bf0ccb74f214`. The queue IR has SHA-256 `e9e3cefa7c4c0227a041dad2eed1e2d23f3c6f8d4fd76cf38bb3ea47776730ca`. The example modules pin the source and proof files separately. Reproduce the audit and search with the commands in the [README](README.md).
