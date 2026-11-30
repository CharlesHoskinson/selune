# Anti-rot enforcement hooks

## ADDED Requirements

### Requirement: SRC-028 Enforcement Mode Capabilities

When a CLI session registers, Selûne SHALL enable protected operations only if the trusted broker governs prompt and tool dispatch and observes or fences lifecycle changes.

#### Scenario: Supported supervised session

- **GIVEN** an adapter supplies trusted lifecycle events and mediated prompt and tool dispatch
- **WHEN** the session registers
- **THEN** the broker reports enforced mode and owns admission

#### Scenario: Incomplete hook coverage

- **GIVEN** a CLI lacks a needed lifecycle event or has unmanaged tool access
- **WHEN** the integration starts without a compensating broker boundary
- **THEN** it reports the exact unavailable guarantee and enables only advisory behavior

### Requirement: SRC-029 Precompact Checkpoint and Fence

When a PreCompact event arrives, Selûne SHALL revoke freshness before changing context and synchronize the pre-compaction checkpoint to SSD.

#### Scenario: Normal precompact

- **GIVEN** an active lease and a valid PreCompact event
- **WHEN** the adapter starts compaction
- **THEN** the old lease fails immediately and SSD commit precedes a successful checkpoint acknowledgement

#### Scenario: Failed precompact

- **GIVEN** the SSD transaction fails or the adapter cannot veto compaction
- **WHEN** the host proceeds or resumes
- **THEN** the broker retains the stale fence and reports the missing checkpoint

### Requirement: SRC-030 Lifecycle Rehydration

When SessionStart reports startup, resume, clear or compact, Selûne SHALL issue a deterministic preview and require a successful recall before granting freshness.

#### Scenario: Lifecycle matrix

- **GIVEN** one fixture for each native or normalized start reason, including an independently registered fork
- **WHEN** the adapter registers the event
- **THEN** the broker fences the old lease and emits the current authoritative packet preview without granting a lease

#### Scenario: Duplicate lifecycle delivery

- **GIVEN** two adapters deliver the same event identity and a late older event
- **WHEN** the event handler processes them
- **THEN** it applies a single ordered transition and never reopens an expired epoch

### Requirement: SRC-031 Authenticated Freshness Lease

When recall completes, Selûne SHALL issue a signed lease bound to its broker, workspace, session, scope, compaction epoch, authority revision and packet digest.

#### Scenario: Tamper and replay

- **GIVEN** a valid lease for one session and a modified or replayed copy
- **WHEN** the tool gate checks them in another scope, epoch or broker instance
- **THEN** the altered or mismatched lease is denied

#### Scenario: Stale delivery

- **GIVEN** authority changes after pack construction but before the host delivers it
- **WHEN** the broker completes recall
- **THEN** it revalidates delivery against current authority and requires recall again if the revision changed

### Requirement: SRC-032 Age Turn and Token Drift

When authoritative counters reach a configured age, turn or token threshold, Selûne SHALL revoke freshness and provide a typed recall-required reason.

#### Scenario: Boundary checks

- **GIVEN** a fresh lease with an injected boot-time clock and trusted counters
- **WHEN** usage reaches 30 completed owner turns, 64000 consumed tokens or 30 minutes in separate runs
- **THEN** access remains fresh below the limit and fails at the exact limit

#### Scenario: Unknown counter

- **GIVEN** usage or elapsed time cannot be verified in enforced mode
- **WHEN** the broker checks a protected dispatch
- **THEN** it fails closed with a typed cause and preserves the recall path

### Requirement: SRC-033 Prompt and Scope Gate

When UserPromptSubmit begins a managed turn, Selûne SHALL verify scope and freshness before delivering the protected prompt to the model.

#### Scenario: Scope change

- **GIVEN** the owner starts a newly registered task or an instruction has unknown scope
- **WHEN** prompt admission runs
- **THEN** the broker fences the prior scope and requires recall for the new scope before protected processing

#### Scenario: In scope prompt

- **GIVEN** the trusted broker confirms the current scope and the signed lease is fresh
- **WHEN** the owner submits a prompt
- **THEN** the broker delivers it and updates the appropriate trusted counters

### Requirement: SRC-034 Protected Tool Gate

When PreToolUse or the broker dispatches a protected operation, Selûne SHALL verify the current lease and admit that exact dispatch once under the current generation.

#### Scenario: Mutation denial

- **GIVEN** a stale session requests a file edit, write command or decision publication
- **WHEN** dispatch begins
- **THEN** the operation has no side effect and the broker gives the recall command and typed reason

#### Scenario: Check dispatch race

- **GIVEN** a compaction fence or authority change arrives while a dispatch is queued
- **WHEN** the broker serializes admission and lifecycle updates
- **THEN** uncommitted staged effects cannot publish with the old lease and a later operation requires recall

### Requirement: SRC-035 Loop Free Recovery

When a session lacks freshness, Selûne SHALL allow bounded inspection and the fixed recall operation without reentering protected dispatch.

#### Scenario: Recovery tools

- **GIVEN** a denied protected operation and a valid registered workspace
- **WHEN** the session runs selune context recall or reads scoped status
- **THEN** the broker uses its fixed handlers and a successful packet delivery permits a new lease

#### Scenario: Unrelated side effects

- **GIVEN** an unknown or compound command is presented as inspection
- **WHEN** the broker classifies it
- **THEN** the broker withholds it from the recovery surface and performs no protected side effect

### Requirement: SRC-036 Adapter Event and Failure Handling

When a registered adapter loses event continuity or required authority, Selûne SHALL fence protected dispatch until the broker reestablishes current state.

#### Scenario: Lost events

- **GIVEN** a tool starts after a disconnected adapter or broker restart
- **WHEN** the broker processes a protected request
- **THEN** it requires fresh authoritative context and rejects any obsolete signing instance

#### Scenario: Unsupported lifecycle

- **GIVEN** a vendor event is missing or has only advisory delivery semantics
- **WHEN** the broker configures the adapter
- **THEN** it uses a tested equivalent boundary or reports advisory-only mode

### Requirement: SRC-037 Stop and Session Cleanup

When a managed session stops or closes, Selûne SHALL record its final state, invalidate closed-session leases and bound any checkpoint retry.

#### Scenario: Stop and resume

- **GIVEN** an adapter emits Stop for a completed turn and later a distinct session-close event
- **WHEN** both events are delivered
- **THEN** the broker counts the turn once, closes the session on close and requires recall on a new session

#### Scenario: Failure without loop

- **GIVEN** a stop callback cannot write its checkpoint
- **WHEN** the hook reports the error
- **THEN** it records a typed incomplete checkpoint state without recursive retries or granting new authority
