# Packaging and location

## ADDED Requirements

### Requirement: Q06-01 Selune repository placement and Apache-2.0 license

The Silverfire core packages shall ship inside the Selune repository under libs/ and the Apache-2.0 license.

Priority MUST.

Evidence ceiling L0.

Owner ruling OWNER-2026-12-19.

#### Scenario: Acceptance Selune libs layout

- **GIVEN** The Silverfire v1.0.0 core package manifests inside the Selune repository
- **WHEN** The packaging audit inspects package locations under the Selune repository root
- **THEN** Every Silverfire core package resides under libs/ inside the Selune repository

#### Scenario: Acceptance Apache-2.0 license

- **GIVEN** The Selune repository LICENSE file and every Silverfire core moon.mod manifest under libs/
- **WHEN** The license audit inspects the governing license
- **THEN** Every Silverfire core package ships under the Apache-2.0 license matching the Selune repository LICENSE

#### Scenario: Negative control

- **GIVEN** A Silverfire core package placed outside the Selune repository libs/ layout or declaring a license other than Apache-2.0
- **WHEN** The packaging and license audit runs
- **THEN** The audit rejects the misplaced or non-Apache-2.0 package and reports failed

### Requirement: Q06-02 No crypto, cardano, or Selune consumer imports

The Silverfire core packages shall not import crypto, cardano, or Selune consumer packages outside the Silverfire core.

Priority MUST.

Evidence ceiling L0.

Owner ruling OWNER-2026-12-19.

#### Scenario: Acceptance

- **GIVEN** All moon.pkg and moon.mod manifests across the Silverfire core packages under libs/ including core-to-core imports
- **WHEN** The import hygiene check scans every dependency and import declaration
- **THEN** Core-to-core imports pass and zero core packages import any crypto, cardano, or Selune consumer package outside the Silverfire core

#### Scenario: Negative control

- **GIVEN** A Silverfire core package manifest under libs/ adding an import of an ordinary Selune consumer package outside the Silverfire core
- **WHEN** The import hygiene check runs
- **THEN** The import hygiene check flags the forbidden consumer import and reports failed

### Requirement: Q06-03 Frozen core module builds under Selune libs

The build runner shall compile each Silverfire core module under libs/ from its moon.mod with --frozen.

Priority MUST.

Evidence ceiling L0.

Owner ruling OWNER-2026-12-19.

#### Scenario: Acceptance

- **GIVEN** A Silverfire core module directory under Selune libs/ with its moon.mod and Selune workspace files
- **WHEN** The build runner executes moon build --frozen on that module using the pinned MoonBit toolchain
- **THEN** The module compiles cleanly with result passed and performs zero lock mutations or network fetches

#### Scenario: Negative control

- **GIVEN** A Silverfire core module under libs/ whose build fails under --frozen or requires mutating lock files
- **WHEN** The build runner executes moon build --frozen
- **THEN** The frozen build fails and blocks release

### Requirement: Q06-04 Exact version and digest consumption under Selune libs

The Selune consumer shall identify each Silverfire module it uses under libs/ by exact version and digest.

Priority MUST.

Evidence ceiling L0.

Owner ruling OWNER-2026-12-19.

#### Scenario: Acceptance

- **GIVEN** A Selune consumer manifest identifying each Silverfire module it uses under libs/ with an exact version and digest
- **WHEN** The dependency checker validates the Selune consumer manifest
- **THEN** Every referenced Silverfire module under libs/ resolves strictly to its pinned version and matching digest

#### Scenario: Negative control

- **GIVEN** A Selune consumer manifest referencing a Silverfire module under libs/ with a floating version range or missing digest
- **WHEN** The dependency checker validates the consumer manifest
- **THEN** The dependency checker rejects the unpinned reference and reports failed

### Requirement: Q06-05 Staged prefix CLI installation

The release builder shall install CLI binaries into a staged prefix.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A completed release build of the Silverfire CLI binaries
- **WHEN** The release builder installs the CLI binaries into the configured staged prefix
- **THEN** The installed CLI paths are staged executable files rather than symlinks into a build directory

#### Scenario: Negative control

- **GIVEN** An installation step placing a symlink pointing into a mutable build output directory
- **WHEN** The release packaging check inspects the installed prefix
- **THEN** The packaging check rejects the build symlink and reports failed

### Requirement: Q06-06 Core independence from domain packs

The Silverfire core shall not depend on a domain pack.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The dependency graph of all Silverfire core modules under libs/
- **WHEN** The dependency checker traverses transitive dependencies of the core
- **THEN** No core module directly or transitively depends on any domain pack

#### Scenario: Negative control

- **GIVEN** A Silverfire core module adding a dependency on a crypto or product domain pack
- **WHEN** The dependency checker inspects the module graph
- **THEN** The dependency checker flags the disallowed domain pack dependency and reports failed

### Requirement: Q06-07 Single authoritative MarsAudit file in Selune

The Selune repository shall keep one MarsAudit.lean.

Priority MUST.

Evidence ceiling L0.

Owner ruling OWNER-2026-12-19.

#### Scenario: Acceptance

- **GIVEN** The complete source tree of the Selune repository
- **WHEN** The repository layout check searches for MarsAudit.lean files
- **THEN** Exactly one MarsAudit.lean file exists in the Selune repository

#### Scenario: Negative control

- **GIVEN** A repository commit adding a second duplicate MarsAudit.lean under another package directory
- **WHEN** The repository layout check runs
- **THEN** The layout check detects duplicate MarsAudit.lean files and reports failed

### Requirement: Q06-08 In-tree DBOS adapter module outside core

The Selune repository shall host the DBOS adapter under libs/ outside the core library.

Priority MUST.

Evidence ceiling L0.

Owner ruling OWNER-2026-12-19.

#### Scenario: Acceptance

- **GIVEN** The Selune repository containing Silverfire core library modules and a distinct DBOS adapter module under libs/
- **WHEN** The build runner compiles the core library without enabling the DBOS adapter module
- **THEN** The DBOS adapter resides in the Selune repository under libs/ while the core library builds with zero DBOS imports

#### Scenario: Negative control

- **GIVEN** A change embedding DBOS runtime types inside a core library module or moving the DBOS adapter outside the Selune repository
- **WHEN** The packaging boundary check runs
- **THEN** The boundary check rejects the core coupling or external placement and reports failed

### Requirement: Q06-09 Core ReplayVerifier interface

The Silverfire core shall define a ReplayVerifier interface that the DBOS adapter implements.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** The Silverfire core library interface declarations and the DBOS adapter module under libs/
- **WHEN** The compiler type-checks the DBOS adapter against the core library
- **THEN** The core exports the ReplayVerifier interface and the DBOS adapter implements its contract

#### Scenario: Negative control

- **GIVEN** A DBOS adapter implementation omitting a required ReplayVerifier method or bypassing the core interface
- **WHEN** The compiler builds the DBOS adapter against the core library
- **THEN** Compilation fails with an unsatisfied ReplayVerifier interface error
