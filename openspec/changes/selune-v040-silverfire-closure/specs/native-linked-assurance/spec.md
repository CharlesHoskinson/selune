# Native linked assurance

See the [design](../../design.md) for the admission contract.

## ADDED Requirements

### Requirement: SFC-001 ARM64 point and field spill containment

While executing ARM64 secret point or field kernels, the native signer SHALL confine secret-derived stack writes to declared guarded frames with verified erasure.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** Both curves use approved ARM64 point and field kernels. The gate verifies the full linked stack-store and frame-clearing inventory.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A secret limb spills outside the declared frame or survives a frame wipe. The linked gate rejects the kernel.

### Requirement: SFC-002 Linked trace equivalence

When qualifying a native release ELF, the relational gate SHALL establish the registered trace relation for all admissible signing paths.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** Equal public inputs and authorized public decisions yield identical branch and address traces. No secret operand reaches a variable-latency divide.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A planted branch, indexed load or secret divide operand violates the relation. A path outside the recorded bound prevents admission.

### Requirement: SFC-003 Linked stack erasure

When a native signing attempt exits, the linked signer SHALL erase owned transient secret stack slots before releasing their frames.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** Every owned slot in every declared frame is zero on all modeled exits. The analyzer tracks the stack pointer and ABI save slots.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A missed spill slot or a premature frame release is rejected.

### Requirement: SFC-004 ARM64 DIT restoration

When an ARM64 signing path takes DIT ownership, the linked signer SHALL restore the entry DIT bit exactly before returning.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** For entry values 0 and 1, every returning ownership path restores its own bit after the in-scope wipe.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A linked test omits restoration or uses the wrong saved token. The linked gate rejects the path.

### Requirement: SFC-005 Authenticated relational log admission

When admitting a linked analysis bundle, the native release gate SHALL verify its signature and live artifact bindings.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** An externally approved runner key authenticates the canonical manifest, raw logs and every live input digest.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A stale replay, untrusted signing key, altered log or attempted permanent-row closure causes rejection.

### Requirement: SFC-023 Portable signing helper spill exclusion

While portable C signing helpers execute, the native signer SHALL keep secret-derived values out of ordinary stack slots.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The linked analysis covers both named C helpers on every shipped architecture and dispatch route.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** The gate detects the planted spill even when GCC stack scrubbing or register zeroing is enabled.

### Requirement: SFC-024 Linked analyzer qualification

When qualifying a linked analyzer build, the release gate SHALL require its pinned stage-zero control suite to pass.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** Both architectures detect every planted leak. Unknown instructions, unexplained DIT semantics, truncated exploration and nonproof outcomes refuse admission.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** The analyzer silently decodes an unknown system instruction, fails the DIT trap, misses a leak or times out. The tool is unqualified.

### Requirement: SFC-025 FEAT_DIT admission

When entering the hardened ARM64 signing profile, the signer SHALL verify active DIT before accessing secret material.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The capability check gates the instruction and readback verifies DIT = 1. Missing HWCAP_DIT returns typed Unsupported without a signature.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** Masked HWCAP_DIT or failed readback leaves all secret loads unreachable.

### Requirement: SFC-026 Native signal-frame admission

When qualifying a native secret region, the release gate SHALL enforce the approved signal-frame exposure policy.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The approved policy is part of the solver scope and runtime receipt. The signal fixture confirms the claimed behavior.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A handler runs with secret registers while the receipt claims deferred delivery. The gate rejects the receipt.

### Requirement: SFC-033 Peer architecture relational coverage

When closing JasminSf018, the release gate SHALL require completed linked analysis for both native architectures.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** Both independently authenticated bundles cover every declared subject and exit.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** One architecture is missing or its log is reused as the peer. Closure stays blocked.

### Requirement: SFC-034 Linked register erasure

When a native signing path returns, the linked signer SHALL clear owned transient secret registers under the declared ABI postcondition.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The analyzer checks general-purpose and vector registers, caller-state restoration and authorized outputs at every exit.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A secret survives in a claimed cleared register. The linked analyzer rejects the path.

### Requirement: SFC-035 Linked workspace erasure

When a native signing attempt retires transient workspace, the linked signer SHALL erase its owned secret buffers before reuse.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The arena and temporary buffer inventory shows literal zeros before reuse. Failed readback prevents output and quarantines the region.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A linked mutant skips a workspace wipe or lets a failed wipe release output. The analyzer rejects the path.
