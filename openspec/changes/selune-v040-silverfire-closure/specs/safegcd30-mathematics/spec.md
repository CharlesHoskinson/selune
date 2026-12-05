# SafeGCD30 mathematics and runtime guard

See the [design](../../design.md) for the admission contract.

## ADDED Requirements

### Requirement: SFC-017 Half-delta block refinement

When SafeGCD30 applies a 30-step matrix T from the half-delta recurrence initialized at zeta = -1, the resulting pair SHALL satisfy T·(f,g) = 2^30·(f′,g′).

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The kernel checks the recurrence, exact division and coefficient invariants for each reachable block.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A wrong shift, sign or update order falsifies a checked instance.

### Requirement: SFC-018 Fixed-schedule convergence

When SafeGCD30 receives a canonical input a for a pinned modulus m, the 600-step schedule SHALL reach g = 0 and |f| = gcd(m,a).

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** For nonzero a, |f| = 1. For zero, |f| = m. The proof covers all four moduli and the exact schedule.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A zero-block model fails on a = 1. If the full 600-step theorem is missing, P3 remains owed even with the runtime guard.

### Requirement: SFC-019 Signed limb and accumulator bounds

While SafeGCD30 executes a reachable block, its limb schedule SHALL preserve nine-limb storage with 30-bit lower limbs, signed Int32 and Int64 bounds, and matrix row norm at most 2^30.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** Lean proves the signed top-limb and intermediate ranges in the actual operation order with the intended unsigned wrap semantics.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A removed carry or invalid matrix bound causes a checked range failure.

### Requirement: SFC-020 Canonical modular inverse

When a canonical nonzero input reaches SafeGCD30 normalization, the mathematical result SHALL equal its canonical inverse for the selected pinned modulus.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** After convergence, the sign-corrected canonical inverse satisfies a·x ≡ 1 modulo each pinned modulus.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** Dropping nonzero admits a = 0. A checked negative-terminal-f fixture detects an omitted sign correction.

### Requirement: SFC-022 Fixed-schedule runtime convergence guard

When SafeGCD30 finishes its fixed schedule for a nonzero input, the inverter SHALL enforce g = 0 and |f| = 1 before releasing its result.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** The compiled guard computes a branch-free mask, gates output and returns failure with verified cleanup if the invariant fails.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A fault leaves g nonzero or f outside ±1. No dependent signature or inverse is released.

### Requirement: SFC-032 Explicit zero inverse convention

When SafeGCD30 receives canonical zero, its mathematical output SHALL equal zero for each pinned modulus.

#### Scenario: Admission

- **GIVEN** the registered candidate and pinned qualification inputs
- **WHEN** the scoped gate runs
- **THEN** A separate kernel theorem covers zero for all four domains. The mathematical convention remains distinct from a modular inverse.

#### Scenario: Negative control

- **GIVEN** the registered defect is present
- **WHEN** the same gate evaluates the control
- **THEN** A mutant returns one for zero and violates the theorem.
