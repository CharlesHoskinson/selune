# Open platform carry-overs

## ADDED Requirements

### Requirement: CFP-015 Queue implementation refinement

When preparing the candidate's queue assurance record, the release gate SHALL publish either exact audited production-transition refinement or an OWED record that excludes implementation refinement credit.

#### Scenario: Acceptance

- **GIVEN** the queue production transition and seven closed model proofs
- **WHEN** a candidate submits a code-bound refinement and its premise controls
- **THEN** the gate reports a separate implementation result and exact theorem scope

#### Scenario: Negative control

- **GIVEN** model-only evidence or an unapproved decision on gate timing
- **WHEN** the release record is prepared
- **THEN** implementation refinement remains OWED with the decision pending

#### Scenario: Candidate with an open item

- **GIVEN** a scoped refusal control with outstanding queue refinement
- **WHEN** the gate prepares the candidate evidence record
- **THEN** a successful refusal control and a published OWED entry satisfy the disclosure gate. The underlying open item retains its disposition

### Requirement: CFP-016 Escrow journal obligations

When preparing the candidate's token escrow assurance record, the release gate SHALL list each journal obligation separately and withhold closure for each obligation that lacks admitted evidence.

#### Scenario: Acceptance

- **GIVEN** the pinned escrow journal specification and three open obligation IDs
- **WHEN** the candidate presents checked witness and premise controls for all three
- **THEN** the gate records exact checked types and a decided milestone

#### Scenario: Negative control

- **GIVEN** an omitted journal obligation or evidence for the debit theorem alone
- **WHEN** the gate calculates closure
- **THEN** the missing journal obligations remain OWED

#### Scenario: Candidate with an open item

- **GIVEN** a scoped refusal control with outstanding escrow obligation closure
- **WHEN** the gate prepares the candidate evidence record
- **THEN** a successful refusal control and a published OWED entry satisfy the disclosure gate. The underlying open item retains its disposition

### Requirement: CFP-017 LedgerFlow posting arithmetic

When preparing the candidate's LedgerFlow assurance record, the release gate SHALL identify every public posting path and disclose each unresolved machine-integer overflow obligation as OWED.

#### Scenario: Acceptance

- **GIVEN** the posting entry-point inventory and the two unresolved machine-integer goals
- **WHEN** the candidate exercises checked wrappers and proves the reachable arithmetic claims
- **THEN** the report maps every public path to its result and discloses bound and tool outcomes

#### Scenario: Negative control

- **GIVEN** a reachable raw arithmetic path or a timed-out goal
- **WHEN** the gate evaluates closure
- **THEN** it retains the outstanding obligation and blocks the closure claim

#### Scenario: Candidate with an open item

- **GIVEN** a scoped refusal control with outstanding LedgerFlow arithmetic closure
- **WHEN** the gate prepares the candidate evidence record
- **THEN** a successful refusal control and a published OWED entry satisfy the disclosure gate. The underlying open item retains its disposition

### Requirement: CFP-018 Live fleet benchmarks

When preparing the fleet benchmark release record, the benchmark publisher SHALL bind each measured throughput or operating-cost claim to a live multi-host receipt or mark the unmeasured claim OWED.

#### Scenario: Acceptance

- **GIVEN** a real fleet run with immutable build, resource and workload identity
- **WHEN** the publisher derives throughput and declares the pricing basis
- **THEN** each metric is linked to recorded host observations and separate stated cost inputs

#### Scenario: Negative control

- **GIVEN** only the virtual deterministic schedule receipt is available
- **WHEN** the publisher builds the measurements table
- **THEN** the table retains the measured-fleet claim as OWED and labels simulation results separately

#### Scenario: Candidate with an open item

- **GIVEN** a scoped refusal control with outstanding measured fleet claims
- **WHEN** the gate prepares the candidate evidence record
- **THEN** a successful refusal control and a published OWED entry satisfy the disclosure gate. The underlying open item retains its disposition

### Requirement: CFP-019 Sandbox and external MCP qualification

When preparing the sandbox release record, the release gate SHALL require independent adversarial sandbox coverage for a sandbox coverage claim and disclose the missing scope as OWED.

#### Scenario: Acceptance

- **GIVEN** an authorized isolated sandbox suite and pinned configurations
- **WHEN** the candidate evaluates scoped sandbox controls and pins the results
- **THEN** the release records exact checks, scope and artifact digests

#### Scenario: Negative control

- **GIVEN** only benign isolation observations
- **WHEN** the gate prepares the candidate sandbox record
- **THEN** the gate withholds the adversarial coverage claim and publishes the missing scope as OWED

### Requirement: CFP-023 Independent MCP client conformance

When preparing the MCP release record, the release gate SHALL require an independent client conformance receipt for the pinned protocol revision or disclose the missing coverage as OWED.

#### Scenario: Acceptance

- **GIVEN** a pinned MCP protocol revision, candidate server and independent client test harness
- **WHEN** the candidate supplies the client results for the advertised operations
- **THEN** the release records its protocol pin, implementations, cases and exact scope

#### Scenario: Negative control

- **GIVEN** only the two-replica lookup test or a receipt for a different protocol revision
- **WHEN** the gate prepares the candidate conformance record
- **THEN** the gate withholds independent-client credit and publishes the missing coverage as OWED
