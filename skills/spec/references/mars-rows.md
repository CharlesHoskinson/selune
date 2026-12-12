# MARS 1.0 rows

These examples use the MARS 1.0 dialect. For new requirements and MARS 1.1 production credit, use the [MARS drafting skill](../../mars-drafting/SKILL.md).

Normative: `mars-next/spec/MARS-1.0-SPEC.md` and `mars-next/spec/GRAMMAR.ebnf`. Guide: `docs/MARS.md`. This repo uses MARS 1.0 (native MoonBit compiler in `libs/mars`, run as `./bin/selune mars`). The software-factory toolkit also has a MARS v0.3 skill with a different syntax and a Python compiler; do not mix the two.

## MARS 1.0 here, MARS v0.3 in the software-factory toolkit

| | MARS 1.0 (this repo) | MARS v0.3 (software-factory `skills/mars`) |
| --- | --- | --- |
| First line | `mars 1.0` | `module ... version ...`, then `mathlib ...` |
| Compiler | `./bin/selune mars` (native MoonBit) | a Python compiler |
| Source binding | `source drwatt` + `covers "<uid>" digest "<digest>"`, or `source markdown ... ids` + `covers LABEL` | `source "<doc>" ids ...` + `covers LABEL` |
| Quint | `quint` block, IR and proof pins, mutants, `proof veil` | not read |
| Scope | `scope model` / `scope implementation`, computed `model-proved` / `implementation-proved` | none |
| Non-vacuity | `witness` and `drop` | `sanity` |
| Freeze | sha256 pins inside the ledger, checked by `check --fresh` | an external `MARS.sha256` |

Shared words (`status open`, `fidelity`, `PROVE`, `REFUSE`, `DEFINE`) do not make files portable. The toolkit's EARS formal-pipeline guide describes the v0.3 pipeline; its sentence-to-formal mapping is useful, its commands and row syntax are not valid here. An unmerged toolkit branch adds an optional MARS 1.0 gate script pinned to an older Selûne commit; it is not part of this repo's loop.

## Binding to the source

1. Read the ledger's `source` line. `source drwatt` means `covers "<uid>" digest "<digest>"`. `source markdown ... ids` means `covers LABEL` (`spec/SELUNE.mars` uses this because the root manifest predates uids).
2. A legacy manifest without uids can also be bound through a pinned `identities` companion.
3. One sentence may have a model row and an implementation row; both carry the same `covers`. Several rows may cover one sentence, and one row may cover several.
4. State the coverage denominator in reports: which source, how many ids selected, how many covered.

## File shape

```text
mars 1.0
module SeluneJasminSilverfire version 0.3.1
source drwatt "requirements.json"
lean-import JasminSilverfireProofAudit from "../../../spec/JasminSilverfireProofAudit.lean" sha256 "<64-hex>"
```

Directives come first: `import`, `lean-import`, `source drwatt` (optionally with `identities ... sha256`), `source markdown "spec.md" ids A-001..A-004`, `ruling ID from "path" sha256`. Every block is `<kind> <Id> ["title"]:`, one field per line, then `end`. `--` starts a comment, Lean terms go in backticks, indentation has no meaning.

## Block kinds

| Kind | Use |
| --- | --- |
| `requirement` | A normative obligation bound to source requirements |
| `statement` | A named lemma or claim used as a premise. In a `mars 1.1` module the written status is only `open`, `claimed` or `assumed`; `proved` and `refuted` are computed by the audit and are errors in source. A 1.1 proof binding carries a direction: `proof PROVE lean `D`` or `proof REFUTE lean `D``. A binding that fails the audit makes the row `failed`, never owed. `assumed` must be named in a trust catalog `admits` list |
| `assumption` | A published result: `cites`, `instantiation` (a requirement that relates it to the project) |
| `trust` | Allowed axioms and compiler hooks (`flag extern`, `flag implemented_by`, `flag unsafe`) |
| `constants` | Allowed numeric literals: `math 0, 1` or `extract NAME from "file:line" sha256` |
| `quint` | A pinned Quint model with IR, proofs, witness, mutants, invariant-to-row mapping |
| `evidence` | Tests, runs, model checks, traces. Never discharges a proof |
| `policy` | Module-wide bans: `THE MODULE SHALL NOT USE \`sorryAx\``, `... SHALL NOT DECLARE axioms` |

## The status ladder (author-owned)

| Status | Needs |
| --- | --- |
| `open` | A formal object, or a prose `THE ... SHALL PROVE "..."`, or only an `intent`. Pair with `role gap` and `owner` when it is a known gap |
| `signature` | A Lean `THE` and an identical typed `conclusion`. Reported as an OWED item |
| `stubbed` | The complete pinned proposition and a named `proof`; `witness` and one `drop` per `WHERE` |
| `blocked "<reason>"` | The impediment, an `owner` and a `due` (or `unset`) |

The computed status (`owed`, `stale-source`, `model-proved`, `implementation-proved`, `evidence`, `assumed`, `refuted`) comes from `mars status --audit`. Never write it by hand.

MARS 1.1 additions for drafters: `toolchain lean "leanprover/lean4:vX.Y.Z"` pins the Lean release; `universes u, v` declares level names on a requirement or statement; `sanity NAME : `prop` proof lean `Decl`` adds an author-chosen control that `trivial` never waives; `USES ANY A, B` says any one member discharges the dependency; a `GIVEN` premise may be instantiated with ``rebinds Parent.q to `term` "reason"``; `O(` and `≪` in a Lean term are errors — declare the constant with `FOR SOME`. In a 1.1 module, `x-moonprove.status` is never written: `x-moonprove.target` alone declares the target and the verdict is computed by a fresh prover run. Use `mars audit --complete` as the release gate and `mars freeze` / `mars check --frozen` to pin obligations before proof work. Migrate a 1.0 ledger with `mars migrate --to 1.1`.

## Choosing the verb

| EARS response | MARS |
| --- | --- |
| `The ... shall`, `When ... shall`, `While/Where ... shall` establish a property or result | `PROVE` |
| `shall not`, or `If ..., then ... shall reject/refuse` | `REFUSE` (`REFUSE ... ONLY` for an exact refusal set) |
| `shall accept` under stated conditions | `ACCEPT` |
| `If ..., then ... shall recover/report` | `PROVE` of the positive recovery |
| The source asks for a record, run or measurement | an `evidence` block |

`CERTIFY` needs a `BY KERNEL`, `BY COMPILER` or `BY CHECKER` binding. `DEFINE` declares a value, instance or structure with `FIELD` and `LAW` lines. Keep `When` as a transition and `While` as a premise that holds over the state.

## Subjects, premises and dependencies

- `subject amount : \`Nat\`` declares each quantified variable.
- `WHERE funded : \`0 < amount\`` adds a named premise.
- `USES Row` instantiates another requirement as a typed hypothesis, matching subjects by name and type; `rebinds Parent.old to new "reason"` renames one.
- `GIVEN Stmt` uses a statement or assumption as a premise. The row stays conditional until the premise closes.

## Non-vacuity (stubbed rows)

- `witness`: a declaration of type `∃ x, A₁ x ∧ ... ∧ Aₖ x` over the subjects and premises. Use a different declaration from the proof.
- `drop p`: for each `WHERE p`, a countermodel that keeps the other premises, falsifies `p` and falsifies the conclusion. For `WHERE funded : 0 < n` and `n - 1 < n` the type is `∃ n : Nat, ¬ (0 < n) ∧ ¬ (n - 1 < n)`, witnessed by `0`.
- The checker rejects conclusions that do not depend on a subject, that reduce to `True` or `x = x`, or that repeat a premise. `trivial "<reason>"` waives these checks for a deliberately closed fact.

## Templates from the repo

A Lean row with non-vacuity, `mars-next/examples/token_escrow/obligations.mars`:

```text
requirement Debit:
  trust LeanRuntime
  status stubbed
  scope implementation
  priority MUST
  subject amount : `Nat`
  WHERE funded : `0 < amount`
  THE `withdraw` SHALL PROVE `amount - 1 < amount`
  proof lean `Escrow.withdraw`
  witness `Escrow.fundedWitness`
  drop funded `Escrow.fundedDrop`
  fidelity exact
  covers "ddf5c076-b4ec-46f4-8caa-659763e00abe" digest "sha256-ears-utf8-v1:13bebbf8f378159baf4556d69aff02b8507f3c51e379d004d02565985bfbfaa8"
end
```

This lemma is standalone arithmetic: it has no `code_pin` and no `USES`, so it is not a refinement proof.

An open implementation gap, `spec/SELUNE.mars`:

```text
requirement QueueImplementation:
  status open
  scope implementation
  priority MUST
  role gap
  owner "Merge queue maintainers"
  trace "libs/queue/engine.mbt; libs/sim/dst_runner.mbt"
  THE `queueTransitions` SHALL PROVE "Each MoonBit libs/queue transition preserves the five invariants of the commit queue model."
  note "Model-level conjunctions are @row(CQ_CombinedSafety) and @row(CQP_CombinedSafety). Full code-level refinement remains open."
  covers SEL-005
end
```

SHOULD for new rows: add `USES CQ_CombinedSafety` instead of naming it only in the note.

A measured evidence row, `spec/SELUNE.mars`:

```text
evidence EV_VEIL_COMMIT_QUEUE "Veil 2.0 exhaustive explicit-state model check of commit_queue.qnt (4,149,597 states)":
  kind model-check
  label measured
  tool veil
  backs CQ_SafeRevision, CQ_ReadSetAtCommit, CQ_ClosureEvidence, CQ_AcceptedHistory, CQ_CancelledPublication, CQ_FiveInvariants, CQ_CombinedSafety
  receipt "receipts/veil-commit-queue-mc.receipt.txt" sha256 "<64-hex>" tree "<git tree oid>"
  trace "spec/commit_queue.qnt; shards/dst-quint/SHARD-REPORT.md"
end
```

`label`: `measured` (receipt, sha256 and tree required; the receipt has exactly one `TREE <oid>` line), `derived`, `design` (planned) or `historical` (no replay provenance).

## Code pins

`code_pin "<path>" sha256 "<64-hex>" symbol "<sym>"` checks the file hash and that `<sym>` is a real declaration (not a comment or string). A receipt that names a source digest must match the pin, so re-hashing alone cannot refresh a stale receipt.

## Extensions in use

These fields are not in the grammar but the checker reads them. Several change what checking does:

| Field | Effect |
| --- | --- |
| `gap-waiver "<text>"` | Suppresses the error for an implementation MUST row without evidence. Does not set the release waiver |
| `x-evidence.lane "<lane>"` | Selects the evidence lane; `NonUpgradableEvidence` caps the row |
| `x-witness.main "<module>"` | Selects a different Quint module for the witness search |
| `x-release.requirement "<id>"` | No consumer found; enters the row hash |

SHOULD: name the ruling that allows a `gap-waiver` or an `x-witness.main` in the row's `note`.

## Changing a row

Use a delta: `mars 1.0`, `delta Module:`, then `ADDED`, `MODIFIED`, `REMOVED` or `RENAMED` sections and `end`. A change to `THE` needs `authorized-by <ruling> sha256 "<hex>"` right after the replacement block. Run `./bin/selune mars apply BASE DELTA > OUT`, then `./bin/selune mars diff BASE OUT`.

## Release arithmetic

Every `MUST` must close. A `SHOULD` closes or carries a `waiver` naming a valid ruling. `MAY` rows are listed but excluded from the release count.
