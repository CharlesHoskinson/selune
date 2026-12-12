# Command loop, receipts, gate and report

## The loop

Run each heavy step in a capped scope, for example `systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- <command>`. Do not start heavy work while the disk governor's STOP flag exists; `spec-build` and `verify_lean.sh` refuse to start then. Run `./bin/selune doctor` first: Tier 2 reads `READY`, `NEEDS SETUP` or `BLOCKED (Tier 1)`, and a `lean-on-path` warning means a Lean run outside `spec/` is not the pinned one. Keep the Warden on its default scope on the Selune tree (`--scope project --root <downstream-root>` is for downstream projects only and is refused here).

| Command | What a pass establishes | What it does not |
| --- | --- | --- |
| `drwatt --root <dir> validate` | The manifest's records, keys and anchors are well formed | Anything about MARS or proofs |
| `drwatt --root <dir> ears --strict` | Each sentence fits an accepted EARS form | That the sentence is correct |
| `./bin/selune mars check FILE --fresh --format json` | Every pinned file, IR, receipt TREE, code pin and EARS digest matches the bytes on disk | Proof credit; it also does not recompile IR or rerun Quint |
| `./bin/selune mars check FILE --exercise --format json` | Invariants hold at the declared bounds, the witness is reached, each mutant breaks its declared invariants, ITF replays succeed | Anything beyond those bounds (L1 only). Add `--strict-mutants` to require the exact kill set |
| `./bin/selune mars prove FILE --format json` | `x-moonprove` rows agree with a live `moon prove` run | Lean proofs |
| `./bin/selune mars audit FILE` | Kernel-checked declarations, axioms within the trust budget, witness and drop controls | Source fidelity; the reviewer checks that |
| `./bin/selune mars status FILE --audit --json` | Computed closure per row (L0-L3), blockers, `release_ready` | Review sidecars and their freshness, which are listed separately |
| `./bin/selune spec-build` | `spec/` builds and `import Veil` resolves through `spec/`; writes `spec/.lake/selune-formal-bootstrap.json` for the doctor | Proof credit or `ProofAudit`; it is a bootstrap record |
| `(cd spec && ./verify_lean.sh)` | The Lean targets build and `ProofAudit` passes | MARS credit; it is a build record |
| `./bin/selune mars apply BASE DELTA > OUT`, `mars diff BASE OUT` | The delta applies and its rulings match | Anything about proofs |

Only `audit` and `status --audit` grant proof credit.

## Receipts

- `label measured` needs `receipt "<path>" sha256 "<hex>" tree "<oid>"`, and the receipt holds exactly one `TREE <oid>` line with the same oid.
- The checker compares the row's tree with the receipt, not with your checkout. Before citing a receipt, compare its `TREE` with `git rev-parse 'HEAD^{tree}'`. If they differ, call the result historical for this tree.
- Never write a `TREE`, `HEAD`, `PASS` or status line for a run you did not execute in that job.
- Never use `--allow-dirty` or `--include-dirty` for a receipt that a gate will consume.

## Stale source

`check --fresh` prints `stale-source [Row] Changed requirement <ID>` when a sentence changed. Then:

1. Read the old and new sentence.
2. Decide whether the Quint invariant, the Lean proposition or the verb changes. A change to `THE` needs a delta and a ruling.
3. Update the model and proof, and re-audit.
4. Update the manifest digest and each `covers` line last.

Re-pinning the digest without steps 1-3 is forbidden.

## Reviewer gate, before anyone writes "proved"

1. `git status` is clean. Record HEAD and `HEAD^{tree}`.
2. The DrWatt checks and the sync check (EARS reference) pass for every changed id.
3. `check --fresh`, `check --exercise --strict-mutants`, `audit` and `status --audit --json` exit 0 on that tree.
4. Each cited receipt's `TREE` equals that tree.
5. You read the EARS sentence and the Lean statement side by side: the subjects, the trigger, the response and every premise match, and `THE` names the invariant that `models` maps to the row.
6. Every `WHERE` premise has a `drop`, and the witness is a different declaration from the proof.
7. `cmp libs/mars/lean/MarsAudit.lean mars-next/lean/MarsAudit.lean` exits 0 (CI also checks it).
8. The diff touches nothing under `held_out_tests/` and no computed status field in a `.mars` file outside a delta.
9. Rows with `gap-waiver`, `trivial`, `x-witness.main`, a receipt-only L3 lane, or a `GIVEN` on an assumption whose proposition is `True` are listed separately.

## Report format

For each row: id, scope, declared status, computed closure tag, the command that produced it, the tree, and the outstanding dependencies. Then:

- result words only from: `proved`, `passed`, `failed`, `disproved`, `counterexample`, `timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`;
- NEEDS-RUN for anything whose tool did not run on this tree;
- the open implementation row for every model-only result;
- counts copied from a clean-tree receipt, never retyped from a doc.
