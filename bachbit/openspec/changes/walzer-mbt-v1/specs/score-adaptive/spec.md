# Score IR v3 and Adaptive Transitions

## ADDED Requirements

### Requirement: WM-005 In Place Hot Swap Boundary Partition

When the transport crosses a quantized hot-swap boundary frame, the score scheduler shall dispatch every active-generation event before the boundary and every replacement-generation event at or after the boundary without dropping or duplicating events.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** a live Score v3 generation 1 playing across cycle boundary frame B with generation 2 staged
- **WHEN** the transport advances across frame B in single-frame and multi-frame blocks
- **THEN** events with onset < B come exclusively from generation 1 and events with onset >= B come exclusively from generation 2

#### Scenario: Negative control

- **GIVEN** a defective scheduler fires boundary events from both generations at frame B
- **WHEN** the partition audit and Quint mutant check inspect dispatched events
- **THEN** the duplicate onset triggers a partition violation

### Requirement: WM-006 Score v3 Validation and Monotonic Automation

If a Score v3 payload contains a non-finite parameter value or non-monotonic automation timestamps, then the Score v3 validator shall reject the payload with a typed validation error.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** a valid Score v3 payload with monotonic automation curves, adaptive states, and pickup stingers
- **WHEN** the Score v3 validator checks all events, curves, stinger pickups, and transition rules
- **THEN** the validator accepts the payload and resolves lowest-priority matching transitions deterministically

#### Scenario: Negative control

- **GIVEN** a Score v3 payload embeds NaN in a breakpoint or reverses two curve timestamps
- **WHEN** the Score v3 validator inspects the payload
- **THEN** the validator returns a typed ScoreValidationError without activating the score

