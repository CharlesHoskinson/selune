# Known gaps, 2026-12-04

A static review at commit `fe4b742` (tree `b0752fee`), followed the same day by runs on odin once the toolchain was installed (`mars self-test`, `check --fresh` on all 18 ledgers, `mars audit` on the escrow example). Items marked FIXED are fixed on branch `fix/spec-audit-2026-12-04`, not yet committed; see the last section. Each item was found by at least two independent reviews or checked directly against the source cited. Line numbers are for that commit. Treat this file as a dated worklist, not as rules.

## High

1. **FIXED.** **The Veil audit checks the named invariant, not the row's `THE` object.** The emitter returns early for Veil rows (`libs/mars/src/emit/lean_emit.mbt:710-725`); the audit builds its expected type as `holds% <invariant>` from the `proof veil` line (`libs/mars/cmd/backends.mbt:2946-2975,4987-5016`). A row whose `THE` names a different proposition may pass. Follow-up: add a regression that changes `THE` and must be rejected. Effect on existing rows: NEEDS-RUN.
2. **The alternate witness module is chosen without a correspondence check.** `x-witness.main` selects another Quint module for the witness by substring tests (`libs/mars/cmd/backends.mbt:1728-1795`; used at `spec/SELUNE.mars:143,165`). Nothing checks that the module is an instance of the proof model under the same constraints.
3. **Sentences in `spec.md` and in the manifest disagree.** 52 of 544 change-manifest statements are not word for word in their linked `spec.md`; with the root manifest the count is 70 of 578. Some are only `shall` against `SHALL`. Others change the contract: ECDSA-022 says eight mutants in JSON and sixteen in Markdown, ECDSA-023 says mathlib against Std (`openspec/changes/selune-ecdsa/requirements.json:145-163`, `specs/ecdsa/spec.md:73-80`). Anchors ECDSA-021..023 point at old heading text.
4. **The change manifests fail DrWatt.** All 13 omit `check` and `timeout`, and most use `SHALL` without `the`; `drwatt validate` rejects them. The root manifest passes. Owner ruling needed (see the EARS reference).
5. **FIXED (headings).** **Linters can report success on zero requirements.** The id-first heading `### Requirement <ID>:` used in 7 changes is skipped by the OpenSpec linters; without `--require-ids` the run exits 0.

## Medium

6. **FIXED.** **The two auditor copies differ.** `libs/mars/lean/MarsAudit.lean` (resolved first, `libs/mars/cmd/backends.mbt:2500-2558`) lets a polymorphic declaration match a monomorphic expectation by setting extra universe levels to zero; `mars-next/lean/MarsAudit.lean` and the spec require equal arity. `docs/MARS.md` called them byte-identical.
7. **`check --fresh` does not recompile the IR or typecheck mutants.** Those run under `--exercise` and `audit` (`libs/mars/cmd/main.mbt:1571-1645`). The binding spec asks for recompilation during freshness checks.
8. **Measured receipts are not tied to the current tree.** The checker compares the row's tree with the receipt only (`libs/mars/src/checker/checker.mbt:2219-2246`). The three measured platform receipts record tree `5d689fee`. No script in the repo writes a `TREE` line; `verify_lean.sh` and `run_quint_controls.sh` write JSON with `git_tree_sha`.
9. **The current Lean build receipt is from a dirty tree.** `spec/receipts/lean-build-receipt.json` records `--allow-dirty`, aarch64, HEAD `5d328640`; ECDSA and Wasm ledgers pin it as `derived`.
10. **`gap-waiver` relaxes checking but is not in the grammar.** It suppresses the unbacked implementation MUST error (`libs/mars/src/checker/checker.mbt:2024-2055,3292-3371`). The spec says extensions may not relax core policy.
11. **Implementation rows have no typed link to their models.** `QueueImplementation` and `CellImplementation` name model rows only in notes (`spec/SELUNE.mars:538-559`). `specifications/selune-platform.md` attributes an unbounded-parameter result to the concrete `commit_queue_proofs.lean`; the parametric proof is `commit_queue_param_proofs.lean`.
12. **The platform ledger has no mutants**, and `all_invariants` has a `models` row but no `conjunction` line. Its four `quint` blocks use `mode simulation` with 100 samples and 4 or 6 steps, against 2,000 samples and 20 steps in `spec/run_quint_controls.sh`.
13. **The controls receipt can pair a commit with working-tree bytes.** `spec/run_quint_controls.sh` takes its tree from `--head` but hashes and runs the checkout's files.
14. **Assumptions with `proposition \`True\``.** The emitter turns them into opaque premises and dependents stay conditional, but the assumed content exists only in prose (`openspec/changes/selune-cardano-ledger/obligations.mars:126-169`).

## Doc drift

- `specifications/README.md` lint commands: FIXED.
- `docs/MARS.md` gives the Lean build as 31/31 theorems and 1,302 jobs; `ProofAudit.lean` lists 215 theorems and the receipt records 1,329 jobs. 31 is the count of `proof veil` rows in `spec/SELUNE.mars`.
- CI (`.github/workflows/ci.yml`) runs `mars check` and `mars audit` on some ledgers only, and runs no DrWatt or EARS lint.

## Follow-ups for the owner, ranked

1. Decide the canonical auditor copy and the universe rule; enforce `cmp` or delete the mirror.
2. Make the Veil audit compare `THE`, `models` and the bound theorem together; add the regression.
3. Rule on casing and on `check`/`timeout` in change manifests; then fix the 52 mismatched sentences with their owners.
4. Make the receipt scripts write a `TREE` line and refuse a passing status on a dirty tree.
5. Add the EARS sync check and `--require-ids` lint to CI, with portable commands.
6. Add mutants and `conjunction` lines to `spec/SELUNE.mars`, and `USES` edges to the implementation rows.
7. Put `gap-waiver` and `x-witness.main` in the grammar with their semantics, or remove their effect on checking.

## Fixed on branch fix/spec-audit-2026-12-04 (not yet committed)

- Item 1: `mars check` now rejects a Veil row whose `THE` is not `holds% <proved invariant>`, or whose invariant `models` maps to another row (`MARS-E068`, `libs/mars/src/checker/checker.mbt`, regression test in `checker_wbtest.mbt`). Before the fix, a copy of the escrow ledger with `Conservation` stating `holds% inv_nonnegative` audited as `CHECKED`; after it, `check` fails with `MARS-E068`. All 18 ledgers in the repo still pass.
- Item 5: all 293 id-first headings in 29 files now read `### Requirement: <ID> <Title>` (no slug changed); the six SeluneCraft headings with a trailing `(SC-00n)` were moved to the same form (no references to their old anchors). The ECDSA and Cardano specs had numbered `## 1. ...` group headings that ended the ADDED section; they are now HTML comments, and ECDSA got its `## ADDED Requirements` line. Every change now lints its full requirement count, except ECDSA (26 against 24: ECDSA-010 and ECDSA-018 each hold two sentences, see item 3).
- Item 6: the mirror `mars-next/lean/MarsAudit.lean` was stale (it lacked the implementation-lane audit and the `bv_decide` rule). It is now a copy of the bundled auditor, and CI checks `cmp`. The universe rule (a polymorphic proof instantiated at level zero for a monomorphic expectation) is the bundled behaviour; it specializes a stronger theorem and does not weaken the check.
- `scripts/doctor.sh` asked `lean --version` in the repo root, so it reported the elan default instead of `spec/lean-toolchain`, and it called `drwatt --version` (no such flag). Both fixed.
- `libs/mars/cmd/assurance_cmd_wbtest.mbt` ran on wasm-gc, where `host_mkdtemp` always fails; it is now native-only. `moon test`: 860/860 default target, 886/886 native.
- `specifications/README.md` lint commands used another machine's paths and the retired Python MARS compiler; they now use `drwatt` on PATH, `$SOFTWARE_FACTORY`, and `./bin/selune mars`.
