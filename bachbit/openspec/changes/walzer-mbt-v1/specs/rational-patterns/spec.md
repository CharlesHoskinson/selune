# Rational Time and Pattern Algebra

## ADDED Requirements

### Requirement: WM-001 Exact Rational Floor and Normalization

When the rational time kernel evaluates floor or cycle position on any reduced fraction, the rational time kernel shall return an exact integer quotient and a cycle remainder in the half-open interval from 0 to 1 with strictly positive coprime denominator.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** rational values including negative fractions and 64-bit boundary products
- **WHEN** the rational time kernel computes floor, cycle position, and normalized reduction
- **THEN** the denominator remains strictly positive, numerator and denominator stay coprime, and cycle position stays in [0, 1)

#### Scenario: Negative control

- **GIVEN** a test harness injects an unreduced or float-rounded fraction near 2^53
- **WHEN** the negative-control check compares exact integer reduction against float rounding
- **THEN** the float-rounded variant fails the exact rational invariant test

### Requirement: WM-002 Bounded Mini Notation and Euclidean Determinism

If a mini-notation input exceeds configured nesting depth, replication factor, or non-positive weight limits, then the mini-notation parser shall return a typed diagnostic error carrying exact byte offsets without allocating unbounded sequences.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** valid mini-notation strings with Euclidean pulses and bounded nested brackets
- **WHEN** the mini-notation parser compiles the pattern and evaluates haps across split query spans
- **THEN** Bjorklund pulse placement matches exact Euclid counts and split queries yield identical onset multisets

#### Scenario: Negative control

- **GIVEN** an adversarial mini-notation input requests replication 999999 or nesting depth 128
- **WHEN** the parser validates resource limits before building the pattern tree
- **THEN** the parser returns a typed bounds diagnostic naming the offending offset

