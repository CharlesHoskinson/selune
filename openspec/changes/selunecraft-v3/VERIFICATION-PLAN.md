# Verification plan: SelûneCraft v3

Follows skills/spec/SKILL.md (order of work, steps 4 to 7). All 77 rows start `status open` with `role gap`. Nothing here is a result.

## Row structure

- SC3-A-008, SC3-A-009, SC3-C-004, SC3-C-005 and SC3-C-007 each have two rows on the same source: `<ID>_model` (scope model) and `<ID>_impl` (scope implementation). A model proof closes only the model row. The implementation row needs a typed USES edge to the model row, code pins and a correspondence theorem.
- Pure-kernel lemmas (SC3-A-002: column noise purity; SC3-B-001: palette bit width; SC3-B-004: vertex pack and unpack round trip; SC3-C-001: tier order) are L3 for the named lemma only. Each lemma gets its own model row when it is stubbed. The runtime row stays open until a scoped implementation proof or refinement closes it.
- Manifest checks, replays and browser runs are recorded as L1 evidence. L2 is assigned only to separately verified implementation evidence in a lane that grants L2. None of them closes a row by itself.

## Quint models (model rows)

| Model | Invariants (order fixed in the IR) | Mutants and exact kill sets | Non-vacuity witnesses | Rows |
| --- | --- | --- | --- | --- |
| selunecraft_chunk_pipeline.qnt: small grid with an in-domain boundary, statuses 0..8, a residency generation per chunk, actions step, load, evict. Each chunk records its prior stage and a snapshot of neighbour stages at feature entry. | inv_next_stage_only, inv_features_entry_neighbours, inv_all | skip-noise: {inv_next_stage_only, inv_all}; reset-while-loaded: {inv_next_stage_only, inv_all}; features-without-check: {inv_features_entry_neighbours, inv_all} | a chunk reaches full; a feature entry happens after its neighbours reach carvers; an edge and a corner chunk reach features | SC3-A-008_model, SC3-A-009_model |
| selunecraft_lunar_conduit.qnt: a bounded line, a branch, a cycle and a cut, sources, a per-tick update queue | inv_range (0..8), inv_max_over_paths, inv_schedule_independent (the applied order for the same resolved edits is equal under different arrival orders), inv_all; settled means an empty update queue and stable strengths | no-decay copy: {inv_max_over_paths, inv_all}; settled overshoot above 8: {inv_range, inv_max_over_paths, inv_all} (a settled value above the strongest source also breaks the exact maximum; no transient-overshoot mutant is used); stale-after-cut: {inv_max_over_paths, inv_all}; insertion-order application: {inv_schedule_independent, inv_all}. Each set is the full observed kill set and must be declared before the run | a non-zero path exists; two competing changes land in one tick | SC3-C-004_model, SC3-C-005_model |
| Lean phase clock: phase(midnights) = midnights mod 8, one step per midnight crossing, save and load preserve the phase | phase_step, phase_period_8, phase_roundtrip | duplicate-transition-on-load: {phase_roundtrip} | a run crossing 16 midnights | SC3-C-007_model |

The conduit plan proves range, max-over-paths and schedule independence as three separate properties. One strength lemma does not establish determinism.

Steps: write each model from the sentences, not from code. Compile the IR with `quint compile --target json --flatten=false`, keeping the invariant order above. Add `quint_module` proofs with `#gen_steps` and register them in spec/lakefile.toml and spec/ProofAudit.lean. Add `quint` blocks with a `models` mapping and a row for each proved conjunction. Bind the chunk and conduit model rows with `proof veil` and `THE \`inv\` SHALL PROVE \`holds% inv\``; MARS-E068 checks that the two match. Bind the phase clock and the pure lemmas with `proof lean`. Map each aggregate invariant to its own row before any credit. Run every mutant against every invariant and require the exact kill set: `check --exercise --strict-mutants`. Finite exploration (Quint run or Apalache) is reported apart from the Lean model proof. Then `mars audit`.

## Lean lemmas (pure kernels)

| Id | Statement to prove |
| --- | --- |
| SC3-A-002 | The column noise function depends only on (seed, generator version, data-pack digest, x, y, z, parameter); equal inputs give equal outputs. Cross-target equality is a test result, not part of the lemma. |
| SC3-B-001 | For palette length n >= 2, bits(n) = ceil(log2 n); every index below n fits in bits(n); decode (encode s) = s for block id and metadata. |
| SC3-B-004 | unpack (pack v) = v for every in-range vertex of the written layout, and pack rejects out-of-range vertices. Blocked until the layout is written and approved. |
| SC3-C-001 | For the tier table, the drop relation is monotone in tool tier and each non-starter material needs the preceding tier. |

Each Lean row needs `subject`, `WHERE` premises, a `witness` and one `drop` per premise before `status stubbed`, and its numbers in a `constants` block.

## Implementation evidence

Every implementation row is checked by its manifest `check` (see design.md, Acceptance commands); a check fails when no test matched. Browser rows also need a harness run on the declared back ends: SC3-A-010, SC3-A-011, SC3-A-012, SC3-A-013, SC3-A-014, SC3-A-015, SC3-A-016, SC3-A-017, SC3-A-019, SC3-A-020, SC3-A-021, SC3-A-022, SC3-A-023, SC3-B-004, SC3-B-006, SC3-B-007, SC3-B-008, SC3-B-009, SC3-B-010, SC3-B-012, SC3-D-008, SC3-D-013, SC3-D-014. No browser harness exists yet.

## Gates before any claim

`drwatt version`, `drwatt validate`, the EARS linter with `--require-ids`, `./bin/selune mars check --fresh`, `./bin/selune mars audit`, `./bin/selune mars status --audit --json` (read check_ok, release_ready, blockers, uncovered_sources, stale_sources).
