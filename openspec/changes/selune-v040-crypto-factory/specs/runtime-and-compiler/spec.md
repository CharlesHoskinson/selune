# Runtime and compiler contracts

## ADDED Requirements

### Requirement: SCR-003 Native secret storage

When a secret allocation closes, its native storage owner SHALL erase it before reuse or release.

#### Scenario: Acceptance

- **GIVEN** a test-only secret allocation in the guarded native arena
- **WHEN** the owning scope closes
- **THEN** verified erase precedes release or reuse

#### Scenario: Negative control

- **GIVEN** a wipe readback failure in a test-only allocation
- **WHEN** the owner handles close
- **THEN** the region is neither reused nor returned to the allocator and the caller receives the documented failure status

The blinded native signing path also meets CFP-003 before release.

### Requirement: SCR-005 Fixed limb layout

The compiler SHALL preserve the specified unboxed layout of fixed-length limb values on supported targets.

#### Scenario: Acceptance

- **GIVEN** a target-specific limb schema and two ABI clients
- **WHEN** the candidate compiler emits both sides of the ABI
- **THEN** width, alignment, offsets and by-value convention match the registered schema

#### Scenario: Negative control

- **GIVEN** an emitted wrapper with unexpected boxing or padding
- **WHEN** the layout checker compares the linked wrapper with its manifest
- **THEN** qualification rejects the target

#### Scenario: Compiler layout control

- **GIVEN** the pinned compiler and target ABI with a compiled fixed-limb probe
- **WHEN** the release checks emitted object layout and boundary calls
- **THEN** missing unboxed layout or a changed size, alignment or offset rejects the candidate

### Requirement: SCR-006 Scalar and vector parity

Every enabled SIMD kernel SHALL return the same result as the scalar implementation for identical inputs.

#### Scenario: Acceptance

- **GIVEN** the scalar oracle and supported SIMD targets with common input vectors
- **WHEN** each active SIMD backend runs boundary and seeded random cases
- **THEN** each result byte string matches the scalar result

#### Scenario: Negative control

- **GIVEN** a vector lane swaps or drops a carry
- **WHEN** the differential test exercises cross-lane boundary inputs
- **THEN** the parity gate rejects the backend

### Requirement: SCR-011 Machine arithmetic conditions

The compiler SHALL generate verification conditions for the specified machine arithmetic operations.

#### Scenario: Acceptance

- **GIVEN** pinned machine arithmetic operations and exact expected goal IDs
- **WHEN** the pinned compiler runs under the default and machine-integer preludes
- **THEN** the emitted goal set is identical to the pinned manifest and each required goal is discharged

#### Scenario: Negative control

- **GIVEN** a missing, unproved, timed-out or tool-errored goal or a changed goal set
- **WHEN** the release evaluates the compiler claims
- **THEN** the release rejects the candidate for that scope

### Requirement: SCR-012 Bounded parser conditions

The compiler SHALL expose slice, endian and loop semantics needed to verify bounded byte parsers.

#### Scenario: Acceptance

- **GIVEN** pinned slice, endian and loop contracts with exact expected goal IDs
- **WHEN** the pinned compiler runs under the default and machine-integer preludes
- **THEN** the emitted goal set is identical to the pinned manifest and each required goal is discharged

#### Scenario: Negative control

- **GIVEN** a missing, unproved, timed-out or tool-errored goal or a changed goal set
- **WHEN** the release evaluates the compiler claims
- **THEN** the release rejects the candidate for that scope

