# Jasmin build reproducibility

See the [design](../../design.md) for the admission contract.

## ADDED Requirements

### Requirement SFC-012: Pinned raw assembly parity

When both hosts regenerate the locked Jasmin inventory, the reproducibility gate SHALL require byte-identical raw assembly for every target.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** Both hosts match two rebuilds, their peer and the published manifest for all nine baseline targets and new ARM64 outputs.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A host-specific exception, divergent environment or normalization-only match is rejected.

### Requirement SFC-013: Matched huginn full-wire verification

When qualifying a Jasmin release candidate, the release SHALL require a matched full-wire P-256 verification check on huginn.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The frozen and candidate runs share the wire boundary. Both median and p95 meet the approved regression budget.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A preparsed result or a full-wire regression is rejected even when assembly bytes match.
