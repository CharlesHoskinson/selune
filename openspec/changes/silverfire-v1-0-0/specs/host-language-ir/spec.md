# Host language and contract IR

## ADDED Requirements

### Requirement: Q07-01 MoonBit control plane implementation

The Silverfire platform shall implement its control plane in MoonBit.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The Silverfire control plane packages covering orchestration, validation, evidence, and toolchain management
- **WHEN** The build pipeline compiles the control plane from source
- **THEN** All control plane packages compile cleanly as MoonBit modules

#### Scenario: Negative control

- **GIVEN** A core control plane component implemented in a non-MoonBit host language
- **WHEN** The architecture compliance check inspects control plane sources
- **THEN** The compliance check flags the non-MoonBit implementation and reports failed

### Requirement: Q07-02 LanguageAdapter integration boundary

The Silverfire platform shall integrate each target language through a LanguageAdapter interface.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A target language backend registered with the Silverfire control plane
- **WHEN** The control plane invokes target analysis and contract projection
- **THEN** All target language calls dispatch strictly through the LanguageAdapter interface

#### Scenario: Negative control

- **GIVEN** A control plane module containing hard-coded target-language branches bypassing LanguageAdapter
- **WHEN** The interface boundary audit inspects the control plane
- **THEN** The audit rejects the direct language coupling and reports failed

### Requirement: Q07-03 Release MoonBit and Jasmin adapters

The v1.0.0 release shall ship the MoonBit and Jasmin adapters.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The packaged v1.0.0 Silverfire release
- **WHEN** The release verification suite queries registered language adapters
- **THEN** Both the MoonBit adapter and the Jasmin adapter load and report passed on adapter self-checks

#### Scenario: Negative control

- **GIVEN** A v1.0.0 release artifact missing either the MoonBit adapter or the Jasmin adapter
- **WHEN** The release verification suite inspects shipped adapters
- **THEN** The release verification suite detects the missing adapter and reports failed

### Requirement: Q07-04 Contract row identity fields

The contract IR row shall record target, row id, stable goal alias, interface digest, and contract digest.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A serialized contract IR row emitted by a language or prover adapter
- **WHEN** The contract IR schema validator parses the row
- **THEN** The row contains non-empty target, row id, stable goal alias, interface digest, and contract digest fields

#### Scenario: Negative control

- **GIVEN** A contract IR row omitting the interface digest or stable goal alias
- **WHEN** The contract IR schema validator checks the row
- **THEN** The schema validator rejects the incomplete row and reports failed

### Requirement: Q07-05 Contract row semantic fields

The contract IR row shall record scope, preconditions, guarantees, effects, dependencies, named assumptions, and semantic profile.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A projected contract IR row for a verification obligation
- **WHEN** The contract IR schema validator inspects its semantic metadata
- **THEN** The row records scope, preconditions, guarantees, effects, dependencies, named assumptions, and semantic profile

#### Scenario: Negative control

- **GIVEN** A projected contract IR row missing its semantic profile or named assumptions
- **WHEN** The contract IR schema validator inspects the row
- **THEN** The schema validator rejects the row and reports failed

### Requirement: Q07-06 Prover adapter goal projection

The contract projection layer shall project goals from the moon prove, MARS, Quint, Veil, and EasyCrypt adapters into contract IR rows.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** Native goals authored for moon prove, MARS, Quint, Veil, and EasyCrypt
- **WHEN** Each prover adapter projects its goals into the contract IR
- **THEN** Each adapter emits schema-conforming contract IR rows while keeping native prover syntax

#### Scenario: Negative control

- **GIVEN** A prover adapter returning raw prover text without emitting contract IR rows
- **WHEN** The contract intake pipeline validates adapter output
- **THEN** The intake pipeline rejects the unprojected output and reports failed

### Requirement: Q07-07 Per-definition translation check

The prover projection pipeline shall attach a per-definition translation check to each projected row.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A contract IR row projected from a native prover definition
- **WHEN** The projection validator inspects translation evidence for the row
- **THEN** The row carries a per-definition translation check linking the projected row to its source definition

#### Scenario: Negative control

- **GIVEN** A projected contract IR row lacking a per-definition translation check
- **WHEN** The projection validator evaluates the row
- **THEN** The projection validator rejects the unchecked projection and reports failed

### Requirement: Q07-08 Caller binding by interface digest

The contract binder shall bind each caller to callee row ids and interface digests rather than body digests.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A callee whose implementation body changes while its interface digest and contract row stay identical
- **WHEN** The contract binder checks caller dependency references
- **THEN** The caller binds strictly to callee row ids and interface digests and stays intact across body-only edits

#### Scenario: Negative control

- **GIVEN** A caller contract reference citing a callee BodyDigest instead of its InterfaceDigest
- **WHEN** The contract binder validates caller dependencies
- **THEN** The contract binder rejects the body digest citation and reports failed

### Requirement: Q07-09 No WhyML contract row format

The contract model shall not use WhyML as its row format.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** The contract IR schema and all rows produced by shipped adapters
- **WHEN** The contract format audit inspects the row serialization
- **THEN** Every row conforms to the language-neutral contract row format with zero WhyML format dependency

#### Scenario: Negative control

- **GIVEN** An adapter emitting WhyML expressions as the contract IR row format
- **WHEN** The contract IR validator parses the payload
- **THEN** The validator rejects the WhyML payload and reports failed
