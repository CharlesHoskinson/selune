# Guarded signing latency

See the [design](../../design.md) for the admission contract.

## ADDED Requirements

### Requirement SFC-006: Guarded signing cost attribution

When evaluating a guarded signing optimization, the benchmark SHALL report per-stage costs and an end-to-end residual for each native architecture and curve.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The receipt identifies exclusive intervals, residual and uncertainty. Test artifacts have distinct identities and comply with CFP-020.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A test build reuses a production identity, fails loader rejection or double counts stages. The receipt cannot qualify.

### Requirement SFC-007: Guarded latency budget

If a guarded signing candidate misses an approved latency budget, then the release gate SHALL withhold latency closure.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** All four cells meet the approved one-sided confidence limits with a paired and preregistered analysis.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** One cell exceeds its budget or has too few valid pairs. Closure remains owed.

### Requirement SFC-036: Guarded latency qualification invariants

When qualifying guarded signing latency, the release gate SHALL require the unchanged production protection suite on the measured artifact.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The measured ELF passes vault, SF-02, DIT, wipe-readback, stored-key verification, applicable CFP-003 and all four timing cells.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A faster test artifact bypasses any guard or omits one timing cell. Latency closure is refused.
