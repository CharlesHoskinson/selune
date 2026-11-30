# Selûne v0.3.0 OpenSpec audit

The bundle passed strict OpenSpec 2.2.0 validation. A disposable archive test produced six valid capability specs and preserved all 79 requirements, all 86 scenarios, all six purposes, and the five bounded-fixture scope clauses. [Change validation](../../../out/validation/selune-v030-openspec.json), [Archive smoke test](../../../out/validation/selune-v030-archive-smoke.json)

## Requirement fidelity

| Source | Audit result |
| --- | --- |
| Dreamscape X.509 | All 31 `DMT` statements and all original acceptance controls are present. The delta capitalizes `SHALL`. The full CA design and field observations travel with the change. |
| Crypto and execution | All 29 v0.3.0 `SCR` statements match the per-track sources, ranked release matrix, and current MARS intents byte for byte. Each source scenario remains intact. The nine v0.4.0 clauses retain their original release assignment. |
| Algebraic vocabulary | The four worked clauses and five generated signing-fixture clauses are present. Ten `ALG` clauses cover the vocabulary and the new interpretation and conformance rules. Each `pilot.*` clause names its bounded scope in the requirement body. |

The source index contains 79 unique IDs and the SHA-256 of each OpenSpec statement. It records original statement digests for exact or promoted clauses. The ten derived clauses link to the corresponding vocabulary and source review lines. [Source index](requirement-sources.tsv), [Coverage receipt](../../../out/validation/selune-v030-coverage.json)

## Integration checks

- Dreamscape authorization controls tenant effects and publication. The provider independently controls key use and durable nonce identity. The holder-transfer scenario combines both checks with an unresolved native request.
- The atomic cutover preserves verified legacy workspace identity. A newly provisioned tenant receives its own graph and genesis anchor. Post-cutover writes use the v0.3.0 authority.
- Graph publication, reader pinning, and SSD fallback use the same committed generation. Loss of the RAM projection after publication does not change the committed graph.
- The vocabulary fixture checks recovery without a live request handle. Full session acceptance exercises authenticated transport, multiple participants, and a real provider journal. Ledger and signing model results retain their documented bounds.
- The Agda, Passport, and Leios source review keeps current-view admission, trace conformance, contextual replacement, and privacy transfer as separate claims. Selûne's obligations bind those claims to its own profiles. [Source review](references/AGDA-CONTRACTDSL-LEIOS.md)

The specification bundle is ready for implementation review. All 79 requirements have fresh MARS bindings. Migration tests, production acceptance, and proof closure remain open tasks. [MARS checks and evidence](MARS.md), [Implementation and verification tasks](tasks.md)
