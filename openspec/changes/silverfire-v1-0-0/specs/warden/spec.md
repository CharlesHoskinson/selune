# Warden

## ADDED Requirements

### Requirement: Q09-01 Unified Warden check registry

The Warden shall load core checks and named packs through one registry.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A Warden run enabling core checks alongside named packs
- **WHEN** The Warden initializes its active check inventory
- **THEN** Core checks and named pack checks register and load through the single Warden registry

#### Scenario: Negative control

- **GIVEN** A pack check wired through a hard-coded side filter bypassing the Warden registry
- **WHEN** The registry audit inspects Warden check loading
- **THEN** The audit flags the bypassed check path and reports failed

### Requirement: Q09-02 Core checks immune to pack disable

The Warden registry shall not allow a pack to disable a core check.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A named pack configuration attempting to disable or suppress a core check id
- **WHEN** The Warden registry resolves the active check set
- **THEN** The Warden registry rejects the disable request and keeps the core check enabled

#### Scenario: Negative control

- **GIVEN** A named pack disabling one of its own non-core optional pack checks
- **WHEN** The Warden registry resolves the active check set
- **THEN** All core checks stay enabled while the optional pack check records a skip reason

### Requirement: Q09-03 Generated Markdown and JSON catalogs

The build pipeline shall generate the Markdown and JSON check catalogs from registered definitions.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Registered Warden check definitions carrying id, severity, scope, hold action, handler version, and fixture fields
- **WHEN** The build pipeline runs catalog generation
- **THEN** The build outputs synchronized Markdown and JSON catalog files generated directly from the registered definitions

#### Scenario: Negative control

- **GIVEN** A newly registered check omitted from a hand-edited catalog file
- **WHEN** The build pipeline regenerates the catalogs
- **THEN** The generated Markdown and JSON catalogs contain the new check and expose the mismatch against the hand-edited file

### Requirement: Q09-04 CI catalog drift failure

When a committed check catalog differs from the generated catalog, the CI workflow shall fail the build.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A commit whose committed Markdown or JSON check catalog diverges from the freshly generated catalog
- **WHEN** The CI workflow executes the catalog diff check
- **THEN** The CI workflow detects the catalog diff and reports failed

#### Scenario: Negative control

- **GIVEN** A commit whose committed Markdown and JSON catalogs match the freshly generated catalogs byte-for-byte
- **WHEN** The CI workflow executes the catalog diff check
- **THEN** The CI workflow reports passed

### Requirement: Q09-05 Gate-cited WD-SF native execution

When a release gate cites a WD-SF check, the Warden shall execute that check as native code over verified Receipt bytes.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A release gate citing a WD-SF check alongside a verified Receipt artifact
- **WHEN** The Warden executes the cited WD-SF check
- **THEN** A native handler reads the verified Receipt bytes directly and emits a concrete verdict

#### Scenario: Negative control

- **GIVEN** A release gate citing a WD-SF check backed only by an overlay record with no native handler
- **WHEN** The release gate validates its check bindings
- **THEN** The release gate rejects the unbacked check and reports failed

### Requirement: Q09-06 Unbacked overlay unknown L0 verdict

While an overlay record has no native handler, the Warden shall emit result unknown and level L0 for that record.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A registered WD-SF overlay record lacking a native handler
- **WHEN** The Warden evaluates the overlay record during a tick
- **THEN** The Warden emits result unknown and evidence level L0 with zero credited gate proof

#### Scenario: Negative control

- **GIVEN** An overlay record without a native handler reporting result passed or evidence level L1
- **WHEN** The receipt validator inspects the tick output
- **THEN** The receipt validator rejects the inflated overlay verdict and reports failed

### Requirement: Q09-07 Tick Receipt pack and check inventory

The tick Receipt shall list enabled packs, executed checks, and skipped checks.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A completed Warden tick executing core checks and configured packs
- **WHEN** The receipt validator parses the emitted tick Receipt
- **THEN** The tick Receipt lists all enabled packs, executed checks, and skipped checks

#### Scenario: Negative control

- **GIVEN** A tick Receipt omitting the skipped checks list or enabled packs list
- **WHEN** The receipt validator inspects the tick Receipt
- **THEN** The receipt validator rejects the incomplete tick Receipt and reports failed

### Requirement: Q09-08 Tick Receipt skipped check reasons

When a Warden tick skips a check, the tick Receipt shall record a reason for that skipped check.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A Warden tick in which one or more registered checks do not run
- **WHEN** The Warden writes the tick Receipt
- **THEN** Every skipped check entry includes a non-empty reason

#### Scenario: Negative control

- **GIVEN** A tick Receipt listing a skipped check with an empty or missing reason
- **WHEN** The receipt validator inspects the tick Receipt
- **THEN** The receipt validator rejects the unreasoned skip entry and reports failed
