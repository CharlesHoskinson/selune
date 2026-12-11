# Quint models and Lean proofs behind MARS rows

Normative: `mars-next/spec/QUINT-VEIL-LEAN-BINDING.md` and `mars-next/spec/MARS-TRUST-MODEL.md`. Toolchain pins: `toolchain.lock` (Quint 0.35.0, Lean 4.35.0, Veil 2.0), `spec/lean-toolchain`, `spec/lakefile.toml` (`quint-lean` at a pinned revision).

## What each tool can establish

| Level | Tag | Comes from | Closes |
| --- | --- | --- | --- |
| L0 | `open` (evidence) | tests, ITF replays, lab runs, conformance traces | nothing |
| L1 | `bounded-verified` | Quint or Apalache runs at declared bounds, killed mutants, bounded model checks | nothing; evidence at those bounds |
| L2 | `implementation-verified(<lane>)` | `moon prove` on pinned code, or a verified receipt lane (cbmc, cryptoline, saw, ...) | implementation evidence at L2 |
| L3 | `model-proved` / `implementation-proved` | `proof veil` or `proof lean` passing `mars audit` | the row at its scope |

Lower levels never promote to higher ones. A 4,149,597-state exhaustive check is still L1. A model proof (`model-proved`) never closes an implementation row. Older comments in `spec/SELUNE.mars` use a different "Level 1/2/3" numbering from the binding spec; report L0-L3 tags only.

## From sentence to invariant to theorem

Choose the artifact from the meaning of the response.

| EARS sentence | Quint | Lean / MARS binding |
| --- | --- | --- |
| Ubiquitous or `While`, "in every state" | `val inv_x = <state predicate>` in `checks` | `theorem inv_x_holds : holds% inv_x`; row `THE \`inv_x\` SHALL PROVE \`holds% inv_x\``, `scope model`, `proof veil` |
| `When`, statable over one state | `val inv_x = trigger implies response` | as above |
| `When`, about the result of a transition | an action branch and a test `run`; not in `checks` | a row over the operation: `subject`, `WHERE trigger`, `PROVE`, `proof lean`, `witness`, `drop` |
| `If ..., then` refusal, or "shall not" | the guard is absent from the action; a mutant adds it | `REFUSE` |
| `If ..., then` recovery or report | as `When` | `PROVE`, trigger kept as a premise |
| `Where` (feature) | a model constant, one instance per configuration | a `WHERE` premise or a `subject` parameter |
| A run record or a measurement | none | an `evidence` row with receipt and `TREE` |

Worked chain, `mars-next/examples/token_escrow/`:

```text
requirements.json  ESC-001  "The escrow model shall conserve one token across the sender, escrow and recipient accounts."
token_escrow.qnt          val inv_conserved = sender + escrow + recipient == 1
token_escrow_proofs.lean  quint_module "token_escrow.qnt" (main := token_escrow)
                            (invariants := [inv_conserved, inv_nonnegative, inv_receipted, inv_all])
                          #gen_steps
                          theorem inv_conserved_holds : holds% inv_conserved := by ...
obligations.mars          checks inv_conserved, inv_nonnegative, inv_receipted, inv_all
                          models inv_conserved Conservation
                          requirement Conservation: ... proof veil `token_escrow.inv_conserved_holds` from quint Protocol invariant inv_conserved
```

ESC-003, "When the recipient holds a token, the escrow model shall retain a settlement receipt.", is an event sentence statable over one state: `val inv_receipted = (recipient > 0) implies receipt`. ESC-005 is about an operation, so it is the `Debit` Lean row, not an invariant. Write the model from the sentence and the spec, not from the implementation or an existing proof.

## 1. The Quint model

Write the state machine, its invariants as parameter-free Boolean state predicates, an aggregate invariant, and a reachability witness. State in a header comment what the model covers and what it does not (see the head of `spec/commit_queue.qnt`).

Mutants are separate files, each a deliberate bug that must break a named invariant: `mars-next/examples/token_escrow/mutants/duplicated.qnt` breaks `inv_conserved` and `inv_all`. A mutant file declares its own module name.

## 2. Compile and pin the IR

```sh
quint compile --target json --flatten=false --main token_escrow \
  --init init --step step \
  --invariant inv_conserved,inv_nonnegative,inv_receipted,inv_all \
  token_escrow.qnt > escrow.ir.json
sha256sum token_escrow.qnt escrow.ir.json token_escrow_proofs.lean
```

Hash the raw stdout bytes, final newline included. Reformatting the JSON changes its identity. Recompile after every model edit. The `--invariant` list is the `checks` list, in the same order.

## 3. The `quint` block

From `mars-next/examples/token_escrow/obligations.mars`:

```text
quint Protocol:
  file "token_escrow.qnt" sha256 "<64-hex>"
  main token_escrow
  version "0.35.0"
  checks inv_conserved, inv_nonnegative, inv_receipted, inv_all
  ir "escrow.ir.json" sha256 "<64-hex>"
  proofs "token_escrow_proofs.lean" sha256 "<64-hex>"
  witness wit_settled
  mode exhaustive
  mutant "Duplicated lock" file "mutants/duplicated.qnt" sha256 "<64-hex>" expect violates inv_conserved, inv_all
  mutant "Missing receipt" file "mutants/unreceipted.qnt" sha256 "<64-hex>" expect violates inv_receipted, inv_all
  models inv_conserved Conservation
  models inv_nonnegative NoOverdraft
  models inv_receipted DeliveryReceipt
  models inv_all CombinedSafety
  conjunction inv_all = inv_conserved, inv_nonnegative, inv_receipted
end
```

- `mode bounded` needs `bounds { max-steps = N }`; `exhaustive` needs a finite instance and no search limits; `simulation` needs `max-steps`, `max-samples` and `seed`. Other bound keys must name declared integer constants of the model.
- `models inv ROW` maps each invariant to one requirement row; `conjunction` declares each aggregate.
- SHOULD: one mutant per invariant. The four `quint` blocks in `spec/SELUNE.mars` have none yet.
- `check --exercise` counts a kill only when the mutant exits 1 with a `[violation]` on its declared invariants. An `error: [QNT` line is `tool-error`, never a kill. By default an extra violated invariant is tolerated; add `--strict-mutants` to require the exact set.

## 4. The proof file

From `mars-next/examples/token_escrow/token_escrow_proofs.lean`:

```lean
module
public import Quint

quint_module "token_escrow.qnt" (main := token_escrow)
  (invariants := [inv_conserved, inv_nonnegative, inv_receipted, inv_all])
#gen_steps

-- helper inductive and reachable_induction lemma ...

theorem inv_conserved_holds : holds% inv_conserved := by
  intro th s hr
  ...
```

- The `invariants := [...]` list equals `checks`, in order.
- Name each theorem `<invariant>_holds : holds% <invariant>`.
- Prove a strengthened invariant by `reachable_induction`, then derive each invariant from it.
- No `sorry`, no `axiom`, no `native_decide`, no `bv_decide` in an audited proof.

## 5. Register and build

Bootstrap once per machine and again after any change to `spec/lean-toolchain` or `spec/lake-manifest.json`: `./bin/selune spec-build`. It builds `spec/` in a 12G capped scope (it refuses while `$XDG_RUNTIME_DIR/disk-governor/STOP` exists), then runs `import Veil` through `lake env` from `spec/` and writes `spec/.lake/selune-formal-bootstrap.json`. `./bin/selune doctor` reads that receipt for `quint-veil` and reports `missing: run ./bin/selune spec-build` when it is absent, failed or stale. Lean run outside `spec/` resolves the elan default on your `PATH` (doctor check `lean-on-path`), not the pin.

1. Add a `[[lean_lib]]` entry and the module to `defaultTargets` in `spec/lakefile.toml`.
2. Add the theorem names to `auditedTheorems` in `spec/ProofAudit.lean`.
3. Build and audit in a capped scope:

```sh
(cd spec && ./verify_lean.sh)
```

It writes `spec/receipts/lean-build-receipt.json`. Run it on a clean tree; a receipt made with `--allow-dirty` is a working record, not gate evidence.

`spec/ProofAudit.lean` checks that each listed theorem exists and depends only on `propext`, `Classical.choice` and `Quot.sound`. For the Silverfire and ECDSA theorems it also checks the statement against `spec/SilverfireFieldBVStatements.lean`. For model theorems it does not check the statement; that is the job of `mars audit`.

## 6. Bind and audit the row

```text
requirement Conservation:
  trust LeanRuntime
  status stubbed
  scope model
  priority MUST
  THE `inv_conserved` SHALL PROVE `holds% inv_conserved`
  proof veil `token_escrow.inv_conserved_holds` from quint Protocol invariant inv_conserved
  covers "96e708c6-1190-4f00-b2f9-90f1dcf85f96" digest "sha256-ears-utf8-v1:a51aa484d29771291ffc32d175fc77ee086401e95f761b2f2b5fe2c608f02053"
end
```

Then `./bin/selune mars audit obligations.mars`. The auditor (`libs/mars/lean/MarsAudit.lean`; `mars-next/lean/MarsAudit.lean` is a byte-identical mirror) checks the declaration's type, its axioms against the row's `trust` catalog and `policy`, and the non-vacuity controls.

Lake root rule: when a pinned `lean-import` file needs Lake packages (Veil, Quint), the audit walks from that file's directory up to the nearest directory holding `lakefile.toml` or `lakefile.lean` and `.lake/`, stopping at the repo root, resolves its path with `lake env printenv LEAN_PATH` after clearing any inherited `LEAN_PATH`, keeps the staged modules first, and logs `LAKE-ROOT` with the `lake-manifest.json` and `lean-toolchain` sha256. Ambient `LEAN_PATH` is not read by the ordinary audit (the Veil-model `USES` branch still appends it; run that from a clean environment). On `No directory 'X'`, build a Lake project at or above the import.

Catalog rule: `trust LeanRuntime` must name exact flag rows. The reviewed Lean 4.35.0 catalog is `mars-next/lib/LeanRuntime-v4.35.0.mars`; import it by path and sha256 and replace it on a Lean bump. A proof that imports Mathlib needs a separate named, versioned closure catalog built from the auditor's denied list for that exact Mathlib revision, one row per hook. Never use a module wildcard: it would approve new `extern` or `unsafe` hooks after a bump.

MUST: the row's `THE` object is exactly `holds% <the invariant named in proof veil>`, and `models` maps that invariant to this row. `mars check` enforces both with `MARS-E068` (added 2026-12-04); before that, the audit built its expected type from the `proof veil` line only and accepted a mismatched `THE`.

## 7. From model to code

A model proof says nothing about `libs/queue` or `libs/cells`. To claim the code:

1. Write a separate `scope implementation` row that `USES` the model row.
2. Pin the code with `code_pin "<path>" sha256 "<hex>" symbol "<sym>"`.
3. State the representation relation, prove the initial states correspond, and prove that each code step preserves the relation.
4. For a MARS 1.1 module, use the [MARS drafting skill](../../mars-drafting/SKILL.md) for the pinned pairs inventory and two-mode adapter. The following single-trace adapter applies to MARS 1.0. Until then, keep the row `open` with `role gap` and an `owner`, and back it with conformance evidence (ITF traces replayed against the code through `kind conformance`, `conforms Q trace-dir "traces" runner "<name>"`, run by `check --exercise --adapter <name>=<path>`). Conformance traces are L0 evidence and do not replace the proof.
