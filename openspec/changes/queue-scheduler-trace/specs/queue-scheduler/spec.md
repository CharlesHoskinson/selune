## ADDED Requirements

### Requirement: WAVE-001 Ordered wave capture

When a speculative queue wave runs with capture enabled, the queue recorder shall emit the completed scheduler actions in execution order with their arguments and post-action queue states.

#### Scenario: Ordered wave capture

- GIVEN the two queued candidates can publish together
- WHEN the real scheduler drains them
- THEN the capture records its evaluation and publication with the observed queue states.

### Requirement: WAVE-002 Model admission

When a scheduler capture is checked, the trace checker shall require one execution of the pinned commit queue model consistent with all recorded states and named actions.

#### Scenario: Model admission

- GIVEN a failed two-candidate batch is bisected
- WHEN the capture is checked
- THEN the witness includes bisection and the later publication of the passing prefix.

### Requirement: WAVE-003 First incompatible event

If a scheduler capture has no matching model execution, then the trace checker shall identify the earliest incompatible event by its zero-based index.

#### Scenario: First incompatible event

- GIVEN an observation contradicts the action
- WHEN the checker exhausts the reachable prefix
- THEN the first incompatible event is reported and the check fails.
