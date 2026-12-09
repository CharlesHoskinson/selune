# Hearth states

## ADDED Requirements

### Requirement: HEB-219 Insert state overrides init state

When a state is inserted for a state type that was already initialized or inserted, the Hearth app shall use the last inserted value as the initial state.

Source: Bevy v0.20.1 `crates/bevy_state/src/app.rs:24`.

#### Scenario: Acceptance

- **GIVEN** an app that initializes state S with default A and then inserts S as B
- **WHEN** the app updates
- **THEN** the current state is B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-219
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-219 fails

### Requirement: HEB-220 Set if different

When NextState is set with set_if_different to the current state and no plain set to that state happened in the same frame, the Hearth state machine shall run no transition schedules.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/resources.rs:206`.

#### Scenario: Acceptance

- **GIVEN** current state A and an OnExit(A) system
- **WHEN** NextState is set to A with set_if_different and the transition runs
- **THEN** OnExit(A) does not run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-220
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-220 fails

### Requirement: HEB-221 Reset pending state

When the pending NextState is reset, the Hearth state machine shall apply no transition in the next transition run.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/resources.rs:213`.

#### Scenario: Acceptance

- **GIVEN** current state A with NextState set to B
- **WHEN** the pending state is reset and the transition runs
- **THEN** the current state is still A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-221
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-221 fails

### Requirement: HEB-222 State resources

The Hearth state machine shall expose the current state, the previous state and the pending next state as readable resources.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/resources.rs:58`, `crates/bevy_state/src/state/resources.rs:134`.

#### Scenario: Acceptance

- **GIVEN** a state that moved from A to B
- **WHEN** State, PreviousState and NextState are read
- **THEN** they hold B, A and no pending value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-222
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-222 fails

### Requirement: HEB-223 Sub-state existence

While the source state of a sub-state has a value outside the allowed source values, the Hearth state machine shall hold no value for that sub-state.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/sub_states.rs:148`.

#### Scenario: Acceptance

- **GIVEN** a sub-state allowed only while the source is InGame
- **WHEN** the source moves from InGame to Menu
- **THEN** the sub-state resource is absent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-223
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-223 fails

### Requirement: HEB-224 Multiple-source states

When any source state of a computed state or sub-state changes, the Hearth state machine shall recompute the dependent state from the current values of all its sources.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/computed_states.rs:68`.

#### Scenario: Acceptance

- **GIVEN** a computed state with sources S1 and S2
- **WHEN** only S2 changes
- **THEN** the computed state reflects the new S2 value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-224
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-224 fails

### Requirement: HEB-225 Same-state transitions propagate

When a same-state transition is applied to a source state, the Hearth state machine shall apply a same-state transition to its dependent sub-states and computed states.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/transitions.rs:68`.

#### Scenario: Acceptance

- **GIVEN** a source state S with a computed state C and an OnEnter(C) system
- **WHEN** NextState of S is set to its current value and the transition runs
- **THEN** OnEnter(C) runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-225
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-225 fails

### Requirement: HEB-226 Dependent transition order

When dependent states transition in one run, the Hearth state machine shall run the exit schedules from the most dependent state to the root state and the enter schedules from the root state to the most dependent state.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/transitions.rs:95`, `crates/bevy_state/src/state/transitions.rs:115`.

#### Scenario: Acceptance

- **GIVEN** a root state, a sub-state and a computed state that all change in one transition
- **WHEN** the transition runs
- **THEN** exits run computed, sub, root and enters run root, sub, computed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-226
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-226 fails

### Requirement: HEB-227 State conditions

When the state_exists or state_changed condition is evaluated, the Hearth state conditions shall report whether the state resource exists or whether it changed since the previous evaluation.

Source: Bevy v0.20.1 `crates/bevy_state/src/condition.rs:47`, `crates/bevy_state/src/condition.rs:165`.

#### Scenario: Acceptance

- **GIVEN** a state S that changed in this frame
- **WHEN** state_exists and state_changed are evaluated
- **THEN** both return true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-227
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-227 fails

### Requirement: HEB-228 Set state command

When a set-state command is applied, the Hearth state machine shall set the pending next state to the given value.

Source: Bevy v0.20.1 `crates/bevy_state/src/commands.rs:7`.

#### Scenario: Acceptance

- **GIVEN** current state A
- **WHEN** a set-state command for B is applied and the transition runs
- **THEN** the current state is B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-228
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-228 fails

### Requirement: HEB-229 Last transition

When the last transition of a state type is requested, the Hearth state machine shall return the most recent transition event of that type.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/transitions.rs:237`.

#### Scenario: Acceptance

- **GIVEN** transitions A to B and then B to C
- **WHEN** the last transition is requested
- **THEN** it reports B to C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-229
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-229 fails

### Requirement: HEB-230 Despawn on state exit or enter

When a state transition exits or enters the state named by an entity despawn marker, the Hearth state machine shall despawn that entity, including on a same-state transition.

Source: Bevy v0.20.1 `crates/bevy_state/src/state_scoped.rs:145`, `crates/bevy_state/src/state_scoped.rs:160`.

#### Scenario: Acceptance

- **GIVEN** an entity marked DespawnOnExit(InGame) while in InGame
- **WHEN** the state moves to Menu
- **THEN** the entity is despawned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-230
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-230 fails

### Requirement: HEB-231 Despawn by transition predicate

When a state transition event satisfies the predicate of an entity DespawnWhen marker, the Hearth state machine shall despawn that entity.

Source: Bevy v0.20.1 `crates/bevy_state/src/state_scoped.rs:65`, `crates/bevy_state/src/state_scoped.rs:84`.

#### Scenario: Acceptance

- **GIVEN** an entity with DespawnWhen whose predicate matches transitions into Paused
- **WHEN** the state moves to Paused
- **THEN** the entity is despawned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-231
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-231 fails

### Requirement: HEB-232 Disable and enable by state

When a state transition matches the state or predicate of an entity disable or enable marker, the Hearth state machine shall add or remove the disabled marker on that entity.

Source: Bevy v0.20.1 `crates/bevy_state/src/state_scoped.rs:380`, `crates/bevy_state/src/state_scoped.rs:700`.

#### Scenario: Acceptance

- **GIVEN** an entity with DisableOnExit(InGame) while in InGame
- **WHEN** the state moves to Menu
- **THEN** the entity holds the disabled marker and default queries skip it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-232
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-232 fails

### Requirement: HEB-233 State-scoped messages

When a state transition exits or enters the state that scopes a message type, the Hearth state machine shall clear every stored message of that type.

Source: Bevy v0.20.1 `crates/bevy_state/src/state_scoped_events.rs:128`.

#### Scenario: Acceptance

- **GIVEN** messages of type M scoped to exit from InGame and two stored M messages
- **WHEN** the state moves from InGame to Menu
- **THEN** no M message is readable

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-233
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-233 fails

### Requirement: HEB-234 Reflected state access

When a state is accessed through the type registry, the Hearth state machine shall read the current state and set the next state with the same effect as the typed calls.

Source: Bevy v0.20.1 `crates/bevy_state/src/reflect.rs:11`, `crates/bevy_state/src/reflect.rs:55`.

#### Scenario: Acceptance

- **GIVEN** a registered state S in A
- **WHEN** the next state is set to B through the registry and the transition runs
- **THEN** the current state read through the registry is B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-234
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-234 fails
