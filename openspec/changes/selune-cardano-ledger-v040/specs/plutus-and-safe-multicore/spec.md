# Plutus V1–V3 and isolated script evaluation

The CEK evaluator preserves the control, environment and continuation of each program. Bind jobs to immutable versioned inputs. Only the serial coordinator commits state.

## ADDED Requirements

### Requirement CL-REQ-030: Versioned Flat UPLC parser

When loading a Plutus program, the pure-MoonBit parser shall decode its Flat-encoded Untyped Plutus Core (UPLC) under the active version rules.

#### Scenario: Qualified case

- **GIVEN** versioned Flat programs covering syntax, limits and inactive constructs
- **WHEN** the pure MoonBit parser reads each program
- **THEN** terms or typed parse errors match upstream for that version

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a truncated program, noncanonical trailing encoding or inactive construct is accepted contrary to the reference
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-031: CEK outcome parity

When evaluating UPLC, the pure-MoonBit CEK machine shall reproduce the reference result, failure and execution units for Plutus V1, V2 and V3.

#### Scenario: Qualified case

- **GIVEN** V1, V2 and V3 programs with their exact parameters
- **WHEN** each reference and local CEK machine runs
- **THEN** values, failures, CPU and memory ExUnits match in every qualified cell

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a language-specific failure is reported as a value or consumes different ExUnits
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-032: Versioned ScriptContext

When a script purpose requires a context, the ledger shall translate inputs into the exact `ScriptContext` representation for the selected Plutus version.

#### Scenario: Qualified case

- **GIVEN** transactions exercising all active script purposes including reference inputs and governance purposes
- **WHEN** the context translator serializes each purpose and version
- **THEN** context bytes, arguments and translation errors equal upstream

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a purpose tag or language-specific field is supplied to the wrong version
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-033: Cost model and activation

When selecting a cost model, the evaluator shall use the parameter ordering and builtin semantics active at the transaction's protocol version.

#### Scenario: Qualified case

- **GIVEN** pinned cost vectors at adjacent protocol versions
- **WHEN** the evaluator resolves parameter order and builtin activation
- **THEN** its effective cost model and builtin result match upstream for the active version

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a newly activated builtin or parameter order is used before activation
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-034: ExUnits accounting and exhaustion

While evaluating CEK steps and builtins, the evaluator shall enforce the reference CPU and memory ExUnits accounting and exhaustion rules.

#### Scenario: Qualified case

- **GIVEN** CPU and memory cases at and across step, builtin, transaction and block limits
- **WHEN** evaluation debits the budgets
- **THEN** exhaustion position and remaining/accounted budgets match upstream, and the direct accounting contracts pass

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** one dimension is omitted or debited after exhaustion should occur
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

#### Scenario: Bit-vector debit qualification

- **GIVEN** a pinned machine-width debit kernel and the CPU and memory exhaustion predicates
- **WHEN** the assigned lean_bv_decide lane checks the exact bit-vector statement and a seeded boundary defect
- **THEN** the scoped outcome and premise controls are recorded. Classify any compiler-trust dependency before assigning credit

### Requirement CL-REQ-035: Immutable isolated script jobs

When executing phase 2 in parallel, the ledger shall send immutable, versioned script jobs to isolated `selune_mcw` workers.

#### Scenario: Qualified case

- **GIVEN** an isolated worker pool and a versioned job with complete input identity and canonical transaction position
- **WHEN** the ledger dispatches phase-2 work
- **THEN** only public immutable serialized jobs reach the workers and replies bind to the same identity

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a worker mutates a job or receives an unsupported job version
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

### Requirement CL-REQ-036: Serial commit parity

When committing a parallel result, the ledger shall reproduce the serial state and receipt bytes in canonical ledger order.

#### Scenario: Qualified case

- **GIVEN** a block with interdependent transactions, a serial reference and schedules for worker counts 1 through 16
- **WHEN** parallel verdicts arrive with differing completion orders
- **THEN** the coordinator rechecks the canonical pre-state and commits state and receipt bytes identical to serial

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a later verdict is used before its predecessor commits or from an outdated dependency view
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

#### Scenario: Completion-order and duplicate-commit controls

- **GIVEN** an interdependent block, two distinct completion orders and a duplicate reply fixture
- **WHEN** the bounded model exercises the completion-order commit mutant and the duplicate-commit mutant
- **THEN** both mutants produce reachable counterexamples to canonical serial receipt parity or once-only commit

### Requirement CL-REQ-037: Failed or stale worker verdicts

If worker execution fails, is cancelled or returns a stale verdict, then the ledger shall discard that verdict and retain the uncommitted state.

#### Scenario: Qualified case

- **GIVEN** in-flight work and injected worker loss, duplicate results, cancellation or changed input identity
- **WHEN** a reply is missing, duplicated or stale
- **THEN** the coordinator discards unusable replies, preserves uncommitted state and confirms exit before reusing shared resources

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a result with a stale sequence, digest or budget is accepted
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit

#### Scenario: Stale verdict and worker-fault controls

- **GIVEN** a stale result fixture and a worker infrastructure failure before commit
- **WHEN** the bounded model exercises the accept-stale-verdict mutant and the worker-fault-as-script-failure mutant
- **THEN** each mutant produces a reachable counterexample. Runtime replay confirms the infrastructure failure is kept distinct from phase-2 settlement

### Requirement CL-REQ-038: Plutus conformance matrix

The conformance runner shall compare serialized contexts, evaluator outcomes and ExUnits against pinned upstream Plutus for each active language and protocol version.

#### Scenario: Qualified case

- **GIVEN** an inventory of active language and version pairs with pinned upstream vectors
- **WHEN** the runner evaluates each row
- **THEN** serialized context, result and exact ExUnits are present and equal for every cell

#### Scenario: Negative control

- **GIVEN** the same pinned acceptance case and a separately identified test control
- **WHEN** a cost-model or language cell is omitted
- **THEN** the affected case records a rejection or a detected mismatch and cannot contribute release credit
