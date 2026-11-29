# Spec Delta: SeluneCraft v2 Verified Kernel and Selune Framework Coverage

## Purpose
The verified integer survival kernel in `games/selunecraft/src/survival/kernel/`, the Quint model `games/selunecraft/spec/survival_crafting.qnt` with its 2 mutants, the MARS 1.0 ledger `games/selunecraft/obligations.mars`, and the `libs/policy` guard on the held-out suite `games/selunecraft/held_out_tests/`.

## ADDED Requirements

### Requirement: Verified survival kernel and Selune framework coverage (SC2-016)
The SeluneCraft v2 survival kernel SHALL pass Quint simulation of `survival_crafting.qnt` with no invariant violation, cause each of the 2 declared mutants to violate its expected invariants, and discharge each open MARS 1.0 implementation obligation with `moon prove` before the release gate accepts the kernel.

#### Scenario: The model passes simulation and reaches its witness
- **GIVEN** `games/selunecraft/spec/survival_crafting.qnt`
- **WHEN** the Level 1 gate runs Quint simulation with the invariant `inv_all`
- **THEN** no trace violates `inv_items_conserved`, `inv_vitals_bounded`, `inv_durability_monotone`, `inv_chest_conserved`, `inv_furnace_bounded` or `inv_capacity`
- **AND** a separate run finds a trace that reaches `wit_crafted_and_smelted`

#### Scenario: Each mutant violates its expected invariant
- **GIVEN** the mutants `games/selunecraft/spec/mutants/unclamped_damage.qnt` and `games/selunecraft/spec/mutants/duplicating_chest.qnt`
- **WHEN** the Level 1 gate runs Quint simulation on each mutant
- **THEN** `unclamped_damage.qnt` violates `inv_vitals_bounded` and `duplicating_chest.qnt` violates `inv_items_conserved`

#### Scenario: The release gate refuses an open obligation
- **GIVEN** `games/selunecraft/obligations.mars` with 1 Level 3 obligation for `merge_stacks` at `status open`
- **WHEN** the release gate checks the kernel
- **THEN** the gate refuses the kernel and names the open obligation

### Requirement: Kernel contracts as Level 3 obligations (SC2-016)
The SeluneCraft v2 survival kernel SHALL carry `moon prove` pre- and postconditions on `clamp_vital`, `apply_damage`, `apply_food`, `merge_stacks`, `split_stack`, `wear_tool`, `furnace_tick`, and `transfer`, and keep each matching Level 3 obligation in `obligations.mars` at status open until `moon prove` discharges it.

#### Scenario: A proved contract closes its obligation
- **GIVEN** the kernel function `clamp_vital` with the postcondition `0 <= result && result <= 20`
- **WHEN** `moon prove` discharges the postcondition
- **THEN** the evidence record for the obligation has status `proved` and the ledger entry for `clamp_vital` leaves status open

#### Scenario: A failed proof keeps the obligation open
- **GIVEN** a kernel change that lets `merge_stacks` return a first stack above `max`
- **WHEN** `moon prove` runs on `merge_stacks`
- **THEN** the evidence record has status `failed` or `counterexample` and the ledger entry stays at status open

### Requirement: Policy guard on the held-out acceptance suite (SC2-016)
If an implementation lane proposes an edit plan that changes a file under `games/selunecraft/held_out_tests/`, then the `libs/policy` guard SHALL reject the plan before validation and record the rejection as evidence.

#### Scenario: An edit to a held-out test is rejected
- **GIVEN** an EditPlan from an implementation cell with a `ReplaceFileRegion` operation on `games/selunecraft/held_out_tests/survival/vitals_test.mbt`
- **WHEN** the lane runs `agentic propose --base <rev> --plan <file>`
- **THEN** the policy guard rejects the plan and no validation runs for the candidate

#### Scenario: Held-out tests stay out of context packs
- **GIVEN** a context pack built with `agentic context build` for a survival implementation task
- **WHEN** the lane reads the pack
- **THEN** the pack lists `games/selunecraft/held_out_tests/` under `excluded` and holds no held-out test source
