# Auditor interface

## ADDED Requirements

### Requirement: Q04-01 Uniform Backend Interface Per Row

The Silverfire core shall expose one uniform Backend interface that returns one evidence Receipt per row, Backend and tree.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** Any registered formal or empirical plugin called for one row on one tree.
- **WHEN** The Silverfire core invokes the Backend interface.
- **THEN** The call returns one silverfire-evidence/2 evidence Receipt keyed by row, Backend and tree.

#### Scenario: Negative control

- **GIVEN** A plugin returning a bespoke verdict object or aggregating multiple rows into one unkeyed response.
- **WHEN** The core validates the Backend interface return value.
- **THEN** The core rejects the non-conforming response.

### Requirement: Q04-02 Plugin Manifest Maximum Evidence Level

The plugin manifest schema shall require every Backend plugin manifest to declare a maximum EvidenceLevel.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A Backend plugin manifest declaring maximum EvidenceLevel L2.
- **WHEN** The plugin registry validates the manifest.
- **THEN** Manifest validation passes and records the declared maximum level.

#### Scenario: Negative control

- **GIVEN** A Backend plugin manifest omitting the maximum EvidenceLevel field or supplying an invalid level.
- **WHEN** The plugin registry loads the manifest.
- **THEN** Registry validation rejects the plugin manifest.

### Requirement: Q04-03 Core Clamp Plugin Maximum To Backend Cap

The Silverfire core shall clamp every plugin manifest maximum EvidenceLevel to the Q02 cap of its declared Backend.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A Quint plugin manifest declaring maximum EvidenceLevel L3.
- **WHEN** The Silverfire core registers the plugin.
- **THEN** The core clamps the effective plugin maximum to the Q02 Quint cap of L1.

#### Scenario: Negative control

- **GIVEN** An empirical fuzz plugin manifest declaring maximum EvidenceLevel L2.
- **WHEN** A defective registry accepts L2 without clamping to L0.
- **THEN** The cap clamping check fails.

### Requirement: Q04-04 Coordinator Prove All Via Backend Interface

The master coordinator shall run prove-all through the uniform Backend interface once per required Backend.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A multi-Backend obligation set evaluated on one tree.
- **WHEN** The master coordinator runs prove-all.
- **THEN** It invokes the uniform Backend interface for each required Backend on that tree and gathers standard evidence Receipts without introducing a second verdict type.

#### Scenario: Negative control

- **GIVEN** A prove-all script running separate Backend commands across different trees and writing a custom aggregate verdict file.
- **WHEN** The stage Gate audits prove-all outputs.
- **THEN** The Gate rejects the custom verdict type.

### Requirement: Q04-05 Coordinator Reports Missing Run As NEEDS-RUN

When a required Backend run lacks a current evidence Receipt on the active tree, the master coordinator shall report NEEDS-RUN in its status report.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A required Backend obligation with no current evidence Receipt on the active tree.
- **WHEN** The master coordinator builds its status report.
- **THEN** The coordinator reports NEEDS-RUN in the status report and emits no Receipt carrying result word NEEDS-RUN.

#### Scenario: Negative control

- **GIVEN** A missing Backend run.
- **WHEN** A defective lane writes a Receipt with result word NEEDS-RUN or omits the unexecuted check from the status report.
- **THEN** Receipt validation and coordinator audit reject the output.

### Requirement: Q04-06 Gate Treats NEEDS-RUN As Not Passed

When a coordinator report lists NEEDS-RUN for any required check, the Gate shall treat that check as not passed.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A stage Gate receiving a coordinator report with status NEEDS-RUN on one required obligation.
- **WHEN** The Gate evaluates stage exit.
- **THEN** The Gate treats the NEEDS-RUN check as not passed and blocks stage exit.

#### Scenario: Negative control

- **GIVEN** A stage Gate evaluating a report containing NEEDS-RUN.
- **WHEN** A permissive Gate treats NEEDS-RUN as waived or passed.
- **THEN** The fail-closed Gate check fails.

### Requirement: Q04-07 Backend Interface Prohibits Gate Receipts

The Backend interface shall not issue a gate Receipt.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** Any Backend plugin run invoked through the Backend interface.
- **WHEN** The plugin returns its Receipt.
- **THEN** The Receipt carries kind evidence and never kind gate.

#### Scenario: Negative control

- **GIVEN** A misconfigured Backend plugin returning a Receipt with kind gate.
- **WHEN** The Silverfire core validates the returned Receipt.
- **THEN** The core rejects the Receipt immediately.

### Requirement: Q04-08 Release Gate Rejects Dirty Tree Receipts

When a Receipt records a dirty count above 0, the release Gate shall reject the Receipt.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A Receipt recorded on a clean repository tree with dirty count equal to 0.
- **WHEN** The release Gate checks tree cleanliness.
- **THEN** The cleanliness check passes.

#### Scenario: Negative control

- **GIVEN** A Receipt recording dirty count 1 or greater.
- **WHEN** Submitted to a release Gate.
- **THEN** The release Gate rejects the Receipt and blocks release.

### Requirement: Q04-09 Unified Quint Plugin Configuration

The unified Quint plugin shall replace separate Quint runners with one shared configuration of seeds, step bounds and silverfire-evidence/2 Receipts.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** Simulation and model-checking runs over a Quint specification.
- **WHEN** Invoked through the unified Quint plugin.
- **THEN** All runs use one canonical seed set, bound configuration and silverfire-evidence/2 Receipt format.

#### Scenario: Negative control

- **GIVEN** A workflow invoking legacy duplicate Quint runner scripts with divergent seed defaults or bespoke JSON outputs.
- **WHEN** Audited against the Backend interface contract.
- **THEN** The Gate rejects the legacy runner output.
