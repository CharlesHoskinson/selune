# Hearth states and transitions

## ADDED Requirements

### Requirement: HRT-046 Transition schedule order

When a state transition is applied, the Hearth state machine shall run its exit schedules before its transition schedules and its transition schedules before its enter schedules.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/transitions.rs:225`, `crates/bevy_state/src/state/transitions.rs:230`.

#### Scenario: Acceptance

- **GIVEN** OnExit A, OnTransition A to B and OnEnter B systems that log
- **WHEN** NextState is set to B from A
- **THEN** the log reads exit A, transition A to B, enter B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs OnEnter before OnExit
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-046 fails

### Requirement: HRT-047 Same-state guard

If a transition targets the current state while same-state transitions are disallowed, then the Hearth state machine shall skip the OnExit and OnEnter schedules.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/transitions.rs:250`, `crates/bevy_state/src/state/transitions.rs:267`.

#### Scenario: Acceptance

- **GIVEN** current state A and NextState set_if_different to A
- **WHEN** StateTransition runs
- **THEN** neither OnExit A nor OnEnter A runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs enter and exit for a same-state transition
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-047 fails

### Requirement: HRT-048 Set reenters the same state

When NextState is set to the current state through set, the Hearth state machine shall run the OnExit and OnEnter schedules of that state.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/resources.rs:198`, `crates/bevy_state/src/state/resources.rs:224`.

#### Scenario: Acceptance

- **GIVEN** current state A and NextState set to A
- **WHEN** StateTransition runs
- **THEN** OnExit A and then OnEnter A run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that treats set like set_if_different
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-048 fails

### Requirement: HRT-049 Transition event

When a state transition is applied, the Hearth state machine shall write one StateTransitionEvent, including for a transition to the same state.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/transitions.rs:158`, `crates/bevy_state/src/state/transitions.rs:160`.

#### Scenario: Acceptance

- **GIVEN** current state A
- **WHEN** a same-state transition to A is applied
- **THEN** one StateTransitionEvent with exited A and entered A is written

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips the event for same-state transitions
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-049 fails

### Requirement: HRT-050 Previous state

When a state transition exits a state, the Hearth state machine shall store the exited state as the previous state.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/transitions.rs:166`.

#### Scenario: Acceptance

- **GIVEN** current state A
- **WHEN** a transition to B is applied
- **THEN** PreviousState reads A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores the entered state
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-050 fails

### Requirement: HRT-051 In-state condition true

While the current state equals the argument of an in_state run condition, the Hearth in_state run condition shall return true.

Source: Bevy v0.20.1 `crates/bevy_state/src/condition.rs:103`.

#### Scenario: Acceptance

- **GIVEN** a system gated by in_state of B and current state B
- **WHEN** the schedule runs
- **THEN** the system runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns false for the matching state
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-051 fails

### Requirement: HRT-052 In-state condition false

While the current state differs from the argument of an in_state run condition, the Hearth in_state run condition shall return false.

Source: Bevy v0.20.1 `crates/bevy_state/src/condition.rs:103`.

#### Scenario: Acceptance

- **GIVEN** a system gated by in_state of B and current state A
- **WHEN** the schedule runs
- **THEN** the system does not run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns true for a non-matching state
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-052 fails

### Requirement: HRT-053 State transition placement

The Hearth app shall run the StateTransition schedule after PreUpdate in every frame and before PreStartup at startup.

Source: Bevy v0.20.1 `crates/bevy_state/src/app.rs:335`, `crates/bevy_state/src/app.rs:336`.

#### Scenario: Acceptance

- **GIVEN** logging systems in PreStartup, PreUpdate, StateTransition and RunFixedMainLoop
- **WHEN** the app runs one frame
- **THEN** StateTransition precedes PreStartup and follows PreUpdate

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that places StateTransition after Update
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-053 fails

### Requirement: HRT-054 Computed state value

When a source state change makes the compute function of a computed state return a value, the Hearth state machine shall set the computed state to that value.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/computed_states.rs:81`, `crates/bevy_state/src/state/computed_states.rs:85`.

#### Scenario: Acceptance

- **GIVEN** a computed state InGame derived from AppState
- **WHEN** AppState moves from Menu to Playing
- **THEN** InGame exists with the computed value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the stale computed value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-054 fails

### Requirement: HRT-055 Computed state removal

When a source state change makes the compute function of a computed state return none, the Hearth state machine shall remove the computed state.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/computed_states.rs:84`, `crates/bevy_state/src/state/computed_states.rs:85`.

#### Scenario: Acceptance

- **GIVEN** a computed state InGame that exists while AppState is Playing
- **WHEN** AppState moves from Playing to Menu
- **THEN** the InGame state resource is absent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the stale computed value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-055 fails
