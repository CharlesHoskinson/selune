# MARS project checklist verification

10/10 checklist steps passed. The graph covers 10 source identities. Veil verifies 3 invariants and their conjunction. The audit leaves 3 implementation obligations open.

## 1. Validate DrWatt identities and strict EARS

- ESC-001: ubiquitous
- ESC-002: ubiquitous
- ESC-003: event-driven
- ESC-004: ubiquitous
- ESC-005: event-driven
- ESC-006: event-driven
- ESC-007: ubiquitous
- ESC-008: event-driven
- ESC-009: event-driven
- ESC-010: event-driven
- Validated 10 requirements (0 defects, 0 warnings).

## 2. Explore the model, witness and mutants


Resolved graph SHA-256: `d628ca86f9048d15c9ddfc3b5a16225187e978d52eec67f1cd89870c96344096`.

## 3. Resolve the graph and cover every source statement


## 4. Audit the inductive model proofs


## 5. Edit one source statement


## 6. Remove a premise and weaken its drop certificate


In `EscrowFacts.lean`, replaced `theorem withdraw (amount : Nat) (funded : 0 < amount)` with `theorem withdraw (amount : Nat)`.

Updated input pin to `33387801809a4e685516a3b73fcf4ffd051d4577eeccbe94d7a43230f554f3a7`.

In `EscrowFacts.lean`, replaced `(¬ (0 < amount)) ∧ (¬ (amount - 1 < amount)) :=
  ⟨0, by decide, by decide⟩` with `(¬ (0 < amount)) :=
  ⟨0, by decide⟩`.

Updated input pin to `3f88612df87288c7841fdc94527b7d8805ebc76eea039dcf66e17f3f13a71489`.

## 7. Substitute a closed conclusion


In `obligations.mars`, replaced `THE `withdraw` SHALL PROVE `amount - 1 < amount`` with `THE `withdraw` SHALL PROVE `True``.

## 8. Weaken a WHERE premise


In `obligations.mars`, replaced `WHERE funded : `0 < amount`` with `WHERE funded : `0 ≤ amount``.

## 9. Audit a partial module with typed obligations


## 10. Run from a renamed project with no Python glue


The renamed project passed with its original Quint, Lean and DrWatt files and zero Python glue.
