# Permanent evidence boundary preservation

See the [design](../../design.md) for the admission contract.

## ADDED Requirements

### Requirement SFC-021: Permanent owner ledger guard

If a release module or receipt claims to close or upgrade a permanent evidence boundary, then the admission gate SHALL reject that artifact.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The gate consumes CFP-022 and checks the frozen core manifest plus the additional owner-ledger inventory. Policy and row bytes remain pinned.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A closure names WasmSign048, a receipt claims an L0 timing upgrade, or a source row sets upgradable=true. The gate rejects the change.
