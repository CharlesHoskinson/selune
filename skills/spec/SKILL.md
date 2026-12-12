---
name: spec
description: Use when you write, change, review or audit a Selûne requirement chain - EARS sentences in a DrWatt requirements.json, OpenSpec change folders (proposal, design, tasks, specs/<capability>/spec.md), MARS obligation ledgers (obligations.mars, spec/SELUNE.mars), and the Quint models, compiled IR, mutants and Lean 4 / Veil proofs that back MARS rows. Also use when mars check reports stale-source, when a digest, uid or anchor must change, when drwatt rejects a manifest, when you report what is proved, or before you mark a lint, check or proof task done.
---

# Spec: EARS, OpenSpec and MARS, with Quint and Lean

Selûne states each requirement in four layers, and each layer has one job.

| Layer | File | Job |
| --- | --- | --- |
| EARS sentence | `requirements.json` (DrWatt manifest v1) | The authoritative words: one `id`, one sentence; on native records also a `uid` and a `statement_digest` |
| OpenSpec change | `openspec/changes/<change>/` | Why, scope, tasks and GIVEN/WHEN/THEN scenarios around the same sentence |
| MARS row | `obligations.mars`, `spec/SELUNE.mars` | The typed obligation, bound to its source: `source drwatt` rows by `uid` and digest, `source markdown` rows by label. Read the ledger's `source` line before you write `covers` |
| Quint and Lean | `spec/*.qnt`, `spec/ir/*.ir.json`, `spec/*_proofs.lean` | The model, its mutants and the kernel-checked proofs that a MARS audit can credit |

Rule labels: **MUST** is required now. **SHOULD** is the target practice; some ledgers in the repo do not meet it yet, so report the gap but do not fail other work on it. **OPEN** needs an owner ruling.

The native compiler accepts MARS 1.0 and 1.1. Preserve the declared dialect of existing modules. The software-factory toolkit also ships MARS v0.3, a different grammar with a different audit. Never run a v0.3 tool on a Selûne ledger, never copy v0.3 syntax into one, and never report a v0.3 result as a MARS 1.0 status.

## Order of work

Do the steps in this order. A change to the sentence starts again at step 1.

1. **Write the sentence** ([references/ears-openspec.md](references/ears-openspec.md)). One line, one `shall`, one named system, one observable response, final period.
2. **Put it in the change.** The manifest record and, byte for byte, the paragraph under `### Requirement: <ID> <Title>` in `specs/<cap>/spec.md`, with at least one `#### Scenario:`. Add the task line to `tasks.md`.
3. **Lint the change** and compare the requirement count with the manifest length. Zero requirements is `failed`, whatever the exit code.
4. **Load the sibling [mars-drafting skill](../mars-drafting/SKILL.md) to draft or revise the MARS contract.** Add the MARS row with `status open` and its `covers` line ([references/mars-rows.md](references/mars-rows.md)). Move to `status signature` once `THE` and `conclusion` are typed Lean terms, and review the proposition against the sentence at that point.
5. **Model it in Quint** when the requirement is about protocol behaviour: state invariants, a reachability witness, mutants. Compile and pin the IR ([references/quint-lean.md](references/quint-lean.md)).
6. **Prove it in Lean** (`quint_module` and `#gen_steps` for a model invariant, a plain theorem otherwise), register the module, then set `status stubbed` with `proof`, `witness` and one `drop` per premise.
7. **Run the loop** and report only what it established ([references/gates-and-reporting.md](references/gates-and-reporting.md)).

## Rules

### Sentences and changes
- MUST: one id per sentence. A new native record gets a lowercase UUIDv4 `uid` minted once and never changed, and a `statement_digest` computed by the recipe in the EARS reference, never typed. Command `drwatt sets snapshot` proposes a new random uid on every run for a record that has none: take one, write it, do not run it again for a second opinion.
- MUST: the sentence in `spec.md` equals the manifest `statement` byte for byte, with no Markdown inside it. A digest match proves only that the manifest bytes did not change.
- MUST: heading `### Requirement: <ID> <Title>` under `## ADDED Requirements`, with no other `##` heading between them (a `## 1. Group` heading ends the section for the linter; use an HTML comment for grouping). All changes use this form since 2026-12-04; moving the colon did not change any DrWatt slug.
- MUST: the `specification` anchor is the DrWatt slug of the heading. If an edit changes the slug, update the manifest, every MARS `trace` and every task link in the same change. Keep slugs unique per file and use ASCII words in requirement titles.
- SHOULD for a new change manifest: write records DrWatt 0.3.0 accepts, using exact keys `id`, `statement`, `specification`, `check` (a real argv), `timeout` (seconds), plus `uid` and `statement_digest`. Format sentences as `The <system> shall ...`, `When/While/Where ..., the <system> shall ...`, or `If ..., then the <system> shall ...` with lowercase `shall`.
- OPEN: existing change manifests. DrWatt 0.3.0 rejects all of them (no `check`/`timeout`, `SHALL`, subjects without `the`), and no DrWatt subcommand reads them; `--allow-outdated-project` does not waive it. MARS reads them fine. Until the owner rules, keep their wording, lint them with the factory EARS linter, report `drwatt validate: failed` with the first reason, and do not mass-rewrite: every rewrite changes a digest and stales every covering row.
- SHOULD: the repo practices `ADDED` only. A changed requirement gets a new id unless a ruling authorizes `MODIFIED` with `authorized-by`.

### MARS rows
- MUST: you write only the source status (`open`, `signature`, `stubbed`, `blocked`). Computed status (`owed`, `stale-source`, `model-proved`, `implementation-proved`, ...) comes from `audit`; never write it by hand. Never touch `held_out_tests/`.
- MUST: the guard hook covers only files named `obligations.mars`. The same rules apply to `spec/SELUNE.mars` without the hook. The hook can also deny an edit whose text contains `proved`, `passed` or `assumed`: reword the note, do not bypass the hook.
- MUST: choose the verb from the EARS response. Use `PROVE` for plain, `When`, `While` and `Where` sentences and for an `If ..., then` sentence that recovers, reports or changes state. Use `REFUSE` for "shall not" and for an `If ..., then` sentence that rejects the input. Use `ACCEPT` for an allowed input. Add an `evidence` block when the source asks for a record or measurement.
- MUST for new rows bound to a native DrWatt source: `covers "<uid>" digest "<digest>"`. Ledger `spec/SELUNE.mars` covers `source markdown` ids by label; leave that until a ruling.
- MUST on `stubbed` rows: each `WHERE p` has its own `drop p`, and the `witness` is a different declaration from the proof (or a reasoned `trivial`).
- MUST: every numeric literal in a proposition comes from a `constants` block.
- MUST: `scope model` for `holds%` rows. A model proof never closes an implementation row.
- SHOULD (no ledger does this yet): an implementation row names its model row with `USES`, pins the code with `code_pin`, and is proved by a theorem relating code steps to model steps. Until then it stays `open` with `role gap` and an `owner`.
- SHOULD: no new `assumption` with `proposition \`True\``; state the assumed proposition. List the `GIVEN` consumers of existing ones in every report.
- SHOULD: a `gap-waiver` or an `x-` field that changes checking names the ruling that allows it in the row's `note`.

### Quint and Lean
- MUST: `checks` in the `quint` block, the `--invariant` list of the IR compile and the `invariants := [...]` list of `quint_module` are the same names in the same order.
- MUST: a `checks` entry is a parameter-free Boolean state predicate. An event sentence becomes one only when it can be stated over one state (`trigger implies response`); a sentence about the result of a transition needs a Lean row over the operation.
- MUST: pin the source, the IR and the proof file by sha256, and recompile the IR after any model edit.
- SHOULD: at least one mutant per invariant with `expect violates`, run with `--strict-mutants`, and a `conjunction` line for each aggregate. The platform ledger has no mutants yet.
- MUST: no `sorry`, no new axiom, no `native_decide`. Files `spec/ProofAudit.lean` and `spec/EcdsaProofAudit.lean` accept only `propext`, `Classical.choice` and `Quot.sound`. The MARS auditor also accepts a compiler allowance declared in a `trust` block; list every such row in the report.
- MUST: `spec/` builds with the Lean in `spec/lean-toolchain` (4.35.0). On 2026-12-04 a trial build on Lean 4.36.0 failed in the pinned Batteries, Veil, Lentil and lean-auto, and upstream Veil, the Quint embedding and Lentil were still on 4.35.0. The machine's elan default may be newer. The command `./bin/selune doctor` reports both: `lean` is the Lean that `spec/` resolves, and `lean-on-path` is the Lean on your own `PATH` at the repo root, which any tool run outside `spec/` gets (PATH Lean hazard: a pass there is not a 4.35.0 result). Run Lean from `spec/` or through `lake env`. Bump the pin only with a full `spec/` build on the new Lean.
- MUST: bootstrap the formal tier with `./bin/selune spec-build` (12G capped scope, refuses while the disk governor's STOP flag exists). After a passing build it runs a Veil import smoke through `spec/` and writes `spec/.lake/selune-formal-bootstrap.json` (`selune-formal-bootstrap/2`: Lean version, `lean-toolchain`, `lake-manifest.json` and `Veil.olean` sha256, `veil_import`; a build with a `sorry` warning or a failed write exits non-zero and publishes no passing receipt). The doctor's `quint-veil` is ready only when that receipt matches the current files; `quint veil status` alone is not readiness.
- MUST: never set or rely on an ambient `LEAN_PATH`. The command `mars audit` finds Lake dependencies by walking from each pinned `lean-import` file up to the nearest directory with a lakefile **and** `.lake/`, bounded at the repo root, and records `LAKE-ROOT` with the manifest and toolchain digests. On `No directory 'X'`, build a Lake project at or above the import; do not export `LEAN_PATH`.
- MUST: a `trust` budget names exact flag rows from a named, versioned catalog. Reuse `mars-next/lib/LeanRuntime-v4.35.0.mars` (Lean 4.35.0 only) by `import ... sha256`. A row whose proof imports Mathlib needs its own versioned closure catalog generated from the auditor's denied list for that Mathlib revision, never a module wildcard.

### Claims
- MUST: tool results use only `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`; `timeout`, `unknown`, `unsupported`, `cancelled` and `tool-error` are never a pass. Quote a row's computed MARS status verbatim.
- MUST: a tool that did not run on this tree gives NEEDS-RUN, not a verdict taken from a doc, a receipt or a note.
- MUST: only `./bin/selune mars audit` (or `status --audit`) grants proof credit. Command `check --fresh` proves byte equality of pins. Command `check --exercise` and model checking give bounded evidence. Command `drwatt validate` checks shape, wording, anchors and digests and runs no check. Script `spec/verify_lean.sh` is a build record.
- MUST: exit 0 from `status` is not release readiness. Read `check_ok`, `release_ready`, `blockers`, `stale_sources` and `uncovered_sources` (the last is not folded into `release_ready`).
- MUST: a `label measured` receipt counts for a tree only when its `TREE` line equals `git rev-parse 'HEAD^{tree}'`; otherwise call it historical.
- MUST: on `stale-source`, read the changed sentence, decide whether the invariant or proposition changes, fix them, re-audit, and re-pin the digest last. Re-pinning alone is forbidden.
- MUST: record `drwatt version` and the auditor that ran. CI checks that `mars-next/lean/MarsAudit.lean` is byte-identical with the bundled `libs/mars/lean/MarsAudit.lean`.
- MUST: counts in docs come from a receipt made on a clean tree, never from memory or an older doc.
- MUST: run the Warden on the Selune tree with the default scope. The command `./bin/selune warden tick --scope project --root <downstream-root>` is opt-in for a downstream project only, drops only Selune-product checks, and is refused on a tree that contains `libs/warden`. The RAM-scratch probe path comes from `SELUNE_WARDEN_SCRATCH_DIR` (default `/mnt/ai-scratch`); its 80% cap and `WD-HOST-STOP` always apply.

## References

- [references/ears-openspec.md](references/ears-openspec.md): sentence forms, DrWatt schema and grammar, digest and uid, anchors, legacy identities, change folder, scenarios, linters.
- [references/mars-rows.md](references/mars-rows.md): block kinds, status ladder, verbs, premises, non-vacuity, evidence, extensions, deltas, MARS 1.0 against v0.3, templates.
- [references/quint-lean.md](references/quint-lean.md): sentence to invariant to theorem, the `quint` block, IR compile, mutants, proof files, lakefile, auditors, L0-L3.
- [references/gates-and-reporting.md](references/gates-and-reporting.md): the command loop, what each command establishes, receipts, the reviewer gate, report format.
- [references/known-gaps-2026-12-04.md](references/known-gaps-2026-12-04.md): dated defects with ranked follow-ups.
- [references/external-practice.md](references/external-practice.md): outside practice worth adopting, with sources.

Normative sources: `mars-next/spec/MARS-1.0-SPEC.md`, `mars-next/spec/GRAMMAR.ebnf`, `mars-next/spec/DRWATT-OPENSPEC-INTEROP.md`, `mars-next/spec/QUINT-VEIL-LEAN-BINDING.md`, `mars-next/spec/MARS-TRUST-MODEL.md`, `docs/MARS.md`. When this skill and a normative source disagree, the source wins; report the difference.
