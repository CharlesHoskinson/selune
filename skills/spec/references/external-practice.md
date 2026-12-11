# Outside practice worth adopting

Each idea names its source and what it would change here. "Fit" is a judgement for this repo, not a measured result.

| Idea | Source | Fit for Selûne |
| --- | --- | --- |
| EARS clause order and the event-or-state test: `While` must hold over the whole state, `When` names one transition | https://alistairmavin.com/ears/ | Adopt in sentence review; carry `While` into a premise and `When` into a transition in the MARS row |
| One requirement, one `SHALL`; `MODIFIED` carries the full replacement with its scenarios; `REMOVED` carries a reason | https://github.com/Fission-AI/OpenSpec/blob/main/docs/writing-specs.md | Adopt if the repo moves beyond ADDED-only deltas; compare old and new scenario names when reviewing a `MODIFIED` block |
| "Not verified" when a check extracts no requirements | https://github.com/Fission-AI/OpenSpec/blob/main/skills/openspec-verify-change/SKILL.md | Adopted as the zero-count rule |
| Read-only cross-artifact analysis: requirements without tasks, tasks without requirements, contradictions | https://github.com/github/spec-kit/blob/main/templates/commands/analyze.md | Adopt as a pre-review step joined by `uid`: manifest record, heading, task line, MARS `covers` |
| Requirements analysis across the whole set before design: conflicts, ambiguity, competing constraints | the requirements-analysis step of current spec-driven tools | Adopt for changed ids and their neighbours; record competing readings (such as ECDSA-022) before re-pinning |
| Model-based testing and trace validation: generate ITF traces from the model, replay them against the code; check logged production traces against the model | https://quint.sh/docs/model-based-testing | Strong fit for `QueueImplementation` and `CellImplementation`: bind as `kind conformance` evidence until a refinement proof exists |
| Inductive invariant checks in three queries (init, step, implication) | https://apalache-mc.org/docs/apalache/running.html#checking-an-inductive-invariant | Use to find the strengthened invariant before writing the Veil proof |
| Bounded reachability assertions (`sat trace`, `unsat trace`) and counterexample-to-induction output | https://veil.dev/ | Add a `sat trace` per model as a kernel-side witness next to the MARS `witness` |
| Proof checking tiers: `#print axioms`, kernel replay of `.olean` files, comparator against a challenge file of expected statements | https://lean-lang.org/doc/reference/latest/ValidatingProofs/ | `ProofAudit` is at the first tier; emitting each row's expected statement as a challenge file would bind statements for model theorems too. Availability on Lean 4.35.0: NEEDS-RUN |
| Vacuity by mutation to `TRUE`: replace a checked invariant with `TRUE`, require the run to notice; count reachable states | https://arxiv.org/html/2607.23425 | Cheap control for model rows that have no mutants |
| Build provenance: output digests, parameters, resolved dependencies, builder identity | https://slsa.dev/spec/v1.2/build-provenance | Model for receipts: tree, IR, auditor and toolchain hashes in one record |
| Step linking: one step's products are the next step's inputs | https://in-toto.io/docs/getting-started/ | Link IR compile, kernel audit and release check so an old receipt cannot stand in for a new run |
| Formal validation of the requirements themselves: one satisfying scenario, one excluded behaviour | https://ntrs.nasa.gov/citations/20080022209 | Ask for both per requirement; use them to judge whether the witness and mutants distinguish the intended behaviour |
