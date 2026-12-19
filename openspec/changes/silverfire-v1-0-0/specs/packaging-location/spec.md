# Packaging and location

## ADDED Requirements

### Requirement: Q06-01 Separate repository and namespace

The Silverfire core shall live in a separate repository under one namespace.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The Silverfire core module manifests in the standalone Silverfire repository
- **WHEN** The packaging audit inspects the repository root and module names
- **THEN** Every core module resides in the standalone repository under one shared namespace prefix

#### Scenario: Negative control

- **GIVEN** A core module placed inside a consumer repository or declared under a foreign namespace
- **WHEN** The packaging audit checks module locations and namespaces
- **THEN** The packaging audit rejects the misplaced module and reports failed

### Requirement: Q06-02 No domain or consumer imports

The Silverfire core shall not import crypto, cardano, or Selune packages.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** All moon.pkg and moon.mod manifests across the Silverfire core packages
- **WHEN** The import hygiene check scans every dependency and import declaration
- **THEN** Zero core packages import any crypto, cardano, or Selune package

#### Scenario: Negative control

- **GIVEN** A Silverfire core package manifest adding an import of a Selune crypto package
- **WHEN** The import hygiene check runs
- **THEN** The import hygiene check flags the forbidden import and reports failed

### Requirement: Q06-03 Standalone frozen core module build

The build runner shall compile each core module standalone from its moon.mod with --frozen and no sibling moon.work path.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** An isolated checkout of one Silverfire core module containing only its moon.mod and package sources
- **WHEN** The build runner executes moon build --frozen without any parent moon.work file
- **THEN** The module compiles cleanly and reports passed with zero sibling workspace path lookups

#### Scenario: Negative control

- **GIVEN** A core module whose moon.mod references a relative sibling path through moon.work
- **WHEN** The build runner executes moon build --frozen in an isolated directory
- **THEN** The standalone build fails due to the unresolved sibling path

### Requirement: Q06-04 Exact version and digest consumption

The Selune consumer shall consume Silverfire modules by exact version and digest.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The Selune dependency manifest pinning each Silverfire module with an exact version tag and digest
- **WHEN** The dependency checker validates the Selune consumer manifest
- **THEN** Every Silverfire dependency resolves strictly to the pinned version and matching digest

#### Scenario: Negative control

- **GIVEN** A Selune dependency entry specifying a floating version range or omitting the module digest
- **WHEN** The dependency checker validates the consumer manifest
- **THEN** The dependency checker rejects the unpinned entry and reports failed

### Requirement: Q06-05 Staged prefix CLI installation

The release builder shall install CLI binaries into a staged prefix.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A completed release build of the Silverfire CLI binaries
- **WHEN** The release builder installs the CLI binaries into the configured staged prefix
- **THEN** The installed CLI paths are standalone executable files rather than symlinks into a build directory

#### Scenario: Negative control

- **GIVEN** An installation step placing a symlink pointing into a mutable build output directory
- **WHEN** The release packaging check inspects the installed prefix
- **THEN** The packaging check rejects the build symlink and reports failed

### Requirement: Q06-06 Core independence from domain packs

The Silverfire core shall not depend on a domain pack.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The dependency graph of all Silverfire core modules
- **WHEN** The dependency checker traverses transitive dependencies of the core
- **THEN** No core module directly or transitively depends on any domain pack

#### Scenario: Negative control

- **GIVEN** A Silverfire core module adding a dependency on a crypto or product domain pack
- **WHEN** The dependency checker inspects the module graph
- **THEN** The dependency checker flags the disallowed domain pack dependency and reports failed

### Requirement: Q06-07 Single authoritative MarsAudit file

The Silverfire repository shall keep one MarsAudit.lean.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The complete source tree of the Silverfire repository
- **WHEN** The repository layout check searches for MarsAudit.lean files
- **THEN** Exactly one MarsAudit.lean file exists in the repository

#### Scenario: Negative control

- **GIVEN** A repository commit adding a second duplicate MarsAudit.lean under another package directory
- **WHEN** The repository layout check runs
- **THEN** The layout check detects duplicate MarsAudit.lean files and reports failed

### Requirement: Q06-08 External DBOS adapter module

The Silverfire repository shall host the DBOS adapter as a module outside the core library.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The Silverfire repository containing core library modules and a separate DBOS adapter module
- **WHEN** The build runner compiles the core library without enabling the DBOS adapter module
- **THEN** The DBOS adapter resides in the Silverfire repository while the core library builds with zero DBOS imports

#### Scenario: Negative control

- **GIVEN** A change embedding DBOS runtime types inside a core library module or moving the DBOS adapter out of the repository
- **WHEN** The packaging boundary check runs
- **THEN** The boundary check rejects the core coupling or external placement and reports failed

### Requirement: Q06-09 Core ReplayVerifier interface

The Silverfire core shall define a ReplayVerifier interface that the DBOS adapter implements.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** The Silverfire core library interface declarations and the DBOS adapter module
- **WHEN** The compiler type-checks the DBOS adapter against the core library
- **THEN** The core exports the ReplayVerifier interface and the DBOS adapter implements its contract

#### Scenario: Negative control

- **GIVEN** A DBOS adapter implementation omitting a required ReplayVerifier method or bypassing the core interface
- **WHEN** The compiler builds the DBOS adapter against the core library
- **THEN** Compilation fails with an unsatisfied ReplayVerifier interface error
