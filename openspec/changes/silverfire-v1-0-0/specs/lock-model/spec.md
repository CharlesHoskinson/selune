# Lock model

## ADDED Requirements

### Requirement: Q05-01 ToolchainDigest over core and lane locks

The toolchain manager shall compute one ToolchainDigest from the core lock and each referenced lane lock.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A core lock file that binds two lane lock files by path and sha256
- **WHEN** The toolchain manager computes the ToolchainDigest for the core lock and both referenced lane locks
- **THEN** The toolchain manager emits one deterministic sha256 digest over the sorted length-prefixed list of the core lock and both lane locks

#### Scenario: Negative control

- **GIVEN** A core lock file and two referenced lane lock files where one byte changes inside a lane lock
- **WHEN** The toolchain manager recomputes the ToolchainDigest
- **THEN** The new ToolchainDigest differs from the prior digest and fails equality against the stale digest

### Requirement: Q05-02 Core lock pin registry ownership

The core lock shall own the pin registry.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A toolchain configuration with a core lock defining default shared tool pins and a lane lock referencing those tools
- **WHEN** The lock validator resolves default pins for shared tools
- **THEN** Every un-overridden shared tool pin resolves from the core lock pin registry

#### Scenario: Negative control

- **GIVEN** A lane lock declaring a shared tool pin that does not exist in the core lock pin registry
- **WHEN** The lock validator checks the lock set
- **THEN** The lock validator rejects the lock set and reports failed

### Requirement: Q05-03 Scoped lane lock pin overrides

The lane lock shall override a pin only through a scoped entry that the core lock records.

Priority MUST.

Evidence ceiling L3.

#### Scenario: Acceptance

- **GIVEN** A core lock containing a recorded scoped override entry for a named lane and a lane lock selecting that scoped entry
- **WHEN** The lock resolver builds the resolved lock for that lane
- **THEN** The lock resolver binds the lane to the recorded scoped pin and includes both lock files in the ToolchainDigest

#### Scenario: Negative control

- **GIVEN** A lane lock declaring a custom solver pin without a matching scoped entry recorded in the core lock
- **WHEN** The lock resolver validates the lane lock
- **THEN** The lock resolver rejects the unrecorded override and reports failed

### Requirement: Q05-04 Doctor binary sha256 verification

The doctor command shall verify each tool by binary sha256 for the active architecture.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A resolved lock pinning a tool binary sha256 for the host architecture and an installed binary matching that sha256
- **WHEN** The doctor command inspects the toolchain environment
- **THEN** The doctor command hashes the installed binary for the active architecture and reports passed

#### Scenario: Negative control

- **GIVEN** An installed binary that prints the expected version label but carries a different sha256 for the active architecture
- **WHEN** The doctor command inspects the toolchain environment
- **THEN** The doctor command detects the sha256 mismatch and reports failed

### Requirement: Q05-05 Backend pre-execution sha256 check

When invoking a tool, the backend shall verify its tool binary sha256 for the active architecture first.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A backend configured with a resolved lock entry matching the local tool binary sha256 for the active architecture
- **WHEN** The backend receives a tool execution request
- **THEN** The backend verifies the binary sha256 for the active architecture first and executes the tool

#### Scenario: Negative control

- **GIVEN** A local tool binary replaced by a modified executable whose sha256 differs from the locked hash
- **WHEN** The backend receives a tool execution request
- **THEN** The backend aborts without running the tool binary and reports tool-error

### Requirement: Q05-06 Release gate NEEDS-RUN rejection

When a tool that a release gate runs carries hash NEEDS-RUN, the release gate shall reject that pin.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A resolved lock containing a NEEDS-RUN hash for a tool required by the active release gate
- **WHEN** The release gate evaluates the resolved lock
- **THEN** The release gate rejects the NEEDS-RUN pin and exits with failed

#### Scenario: Negative control

- **GIVEN** A resolved lock where every tool executed by the active release gate has a concrete sha256 hash while an unused tool carries NEEDS-RUN
- **WHEN** The release gate evaluates the resolved lock
- **THEN** The release gate accepts the lock for the tools it runs and reports passed

### Requirement: Q05-07 CI installation from resolved lock

The CI workflow shall install tools only from the resolved lock.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A resolved toolchain lock specifying exact tool artifacts and binary sha256 digests
- **WHEN** The CI workflow provisions tools for a job
- **THEN** The CI workflow installs exclusively the pinned tools from the resolved lock with zero unpinned package fetches

#### Scenario: Negative control

- **GIVEN** A CI workflow step installing an unpinned upstream tool outside the resolved lock
- **WHEN** The CI lock compliance check inspects the workflow
- **THEN** The compliance check rejects the unpinned installation step and reports failed

### Requirement: Q05-08 Container build installation from lock

The container build shall install tools only from the resolved lock.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A container image build context containing the resolved toolchain lock
- **WHEN** The container build installs verification tools into the image
- **THEN** Every installed tool binary inside the container matches a pinned entry in the resolved lock

#### Scenario: Negative control

- **GIVEN** A container build script fetching an unpinned tool version absent from the resolved lock
- **WHEN** The container build lock check runs
- **THEN** The container build refuses the unpinned installation and reports failed

### Requirement: Q05-09 Installer checksum verification

When preparing a tool binary for installation, the installer shall verify the tool sha256 checksum.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A fetched tool artifact whose sha256 matches the resolved lock entry
- **WHEN** The installer prepares the tool binary for installation
- **THEN** The installer verifies the matching sha256 checksum and writes the binary into the target prefix

#### Scenario: Negative control

- **GIVEN** A corrupted tool artifact whose sha256 differs from the resolved lock entry
- **WHEN** The installer prepares the tool binary for installation
- **THEN** The installer detects the checksum mismatch, leaves the target prefix unchanged, and reports failed
