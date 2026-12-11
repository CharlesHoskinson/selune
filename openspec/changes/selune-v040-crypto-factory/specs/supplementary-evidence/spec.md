# Supplementary evidence for v0.4.0 and later

## ADDED Requirements

### Requirement: CFP-011 Point loop safety

Where the pinned Jasmin toolchain supports the target safety analysis, the supplementary lane SHALL bind full-loop safety results to each qualified point export and record the checked bounds.

#### Scenario: Acceptance

- **GIVEN** the pinned analyzer and an inventory of supported x86-64 field and CT point exports
- **WHEN** the lane checks full loops and records its exact coverage
- **THEN** the expected export inventory is covered with zero alarms and explicit assumptions

#### Scenario: Negative control

- **GIVEN** a missed point export, unchecked bound or unsupported target
- **WHEN** the lane generates its receipt
- **THEN** it retains the gap and declares any narrower C11 safety backstop separately

### Requirement: CFP-012 Machine equivalence bindings

When evaluating a machine equivalence bridge, the supplementary lane SHALL bind its proposition, source and emitted artifact to the exact pinned toolchain.

#### Scenario: Acceptance

- **GIVEN** the four pinned native field kernels and the portable Fe9 multiplication paths for secp256k1 and P-256 with formal reference functions
- **WHEN** the lane checks each translation and functional equivalence claim
- **THEN** a result identifies its exact source, assembly or emitted C, checker, bounds and theorem scope

#### Scenario: Negative control

- **GIVEN** a stale emitted artifact or an arithmetic mutant with a dropped carry
- **WHEN** the checker audits the binding and evaluates the control
- **THEN** it refuses evidence for the altered artifact

### Requirement: CFP-013 Compiler preservation proposition

When a future compiler release supplies a machine-checked constant-time preservation proof linked to its extraction build, the supplementary lane SHALL record each admitted result under a new compiler-pinned proposition.

#### Scenario: Acceptance

- **GIVEN** a compiler version with a linked proof cone and exact object digests
- **WHEN** the pinned kernel validator checks the cone and extraction binding
- **THEN** the candidate gains a distinct scoped evidence row and the original permanent boundaries retain their status

#### Scenario: Negative control

- **GIVEN** an unlinked theorem or omitted proof dependency
- **WHEN** the lane evaluates admission
- **THEN** it publishes no evidence gain

### Requirement: CFP-014 Linear Wasm symbolic analysis

Where a profile enables supplementary linear Wasm analysis, the lane SHALL record the checked export set, module digest and trap and memory safety scope.

#### Scenario: Acceptance

- **GIVEN** a dedicated linear-memory module and bounded environment assumptions
- **WHEN** the symbolic engine enumerates the registered ABI entry points
- **THEN** it checks the declared trap, divisor and bounds properties with a pinned digest

#### Scenario: Negative control

- **GIVEN** an unmodeled export or a synthetic out-of-bounds control
- **WHEN** the engine evaluates the fixture
- **THEN** it rejects admission or produces the expected counterexample

### Requirement: CFP-022 Permanent boundary guard

When admitting supplementary evidence, the release gate SHALL keep the status, statement digest and admission policy of every registered permanent boundary row unchanged.

#### Scenario: Acceptance

- **GIVEN** a digest-pinned baseline inventory for JasminSf023/024, WasmSign030/047/048/049 and A1–A5 with exact owning row IDs
- **WHEN** the release compares candidate ledgers with the baseline
- **THEN** every protected record and its owner, scope and admission policy match and the native ceiling remains L2

#### Scenario: Negative control

- **GIVEN** a candidate upgrades, narrows, omits or moves a registered boundary or raises the native cap
- **WHEN** the release compares the rule and candidate inventories
- **THEN** the release rejects the candidate
