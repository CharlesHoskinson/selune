# Hearth states

## ADDED Requirements

### Requirement: HEB-219 Insert state overrides init state

When a state is inserted for a state type that was already initialized or inserted, the Hearth app shall use the last inserted value as the initial state.

Source: Bevy v0.20.1 `crates/bevy_state/src/app.rs:141`, `crates/bevy_state/src/app.rs:145`, `crates/bevy_state/src/app.rs:362`.

#### Scenario: Acceptance

- **GIVEN** an app that initializes state S with default A and then inserts S as B
- **WHEN** the StateTransition schedule runs
- **THEN** the current state is B and exactly one transition event exists, with no exited state and entered state B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-219
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-219 fails

### Requirement: HEB-220 Set if different

When NextState is set with set_if_different to the current state and no plain set to that value is pending, the Hearth state machine shall write one transition event and run the OnTransition schedule but skip the OnExit and OnEnter schedules.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/transitions.rs:267`, `crates/bevy_state/src/state/transitions.rs:250`, `crates/bevy_state/src/state/resources.rs:207`.

#### Scenario: Acceptance

- **GIVEN** current state A with one system each in OnExit(A), OnTransition(A to A) and OnEnter(A)
- **WHEN** NextState is set to A with set_if_different and the StateTransition schedule runs
- **THEN** the exit, transition and enter counters are 0, 1 and 0, one transition event exists and the state is still A

#### Scenario: Plain set wins

- **GIVEN** current state A and NextState already set to A with a plain set
- **WHEN** set_if_different(A) is called and the transition runs
- **THEN** OnExit(A) and OnEnter(A) each run once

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

The Hearth state machine shall expose the current state and the pending next state as readable resources, and the previous state as a readable resource once a transition has exited a state.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/transitions.rs:169`, `crates/bevy_state/src/state/transitions.rs:155`, `crates/bevy_state/src/state/resources.rs:223`.

#### Scenario: Acceptance

- **GIVEN** current state A with NextState set to B
- **WHEN** the transition runs and State, PreviousState and NextState are read
- **THEN** they hold B, A and Unchanged

#### Scenario: No previous state before a transition

- **GIVEN** a state inserted as A with no transition applied yet
- **WHEN** PreviousState is read
- **THEN** the PreviousState resource is absent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-222
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-222 fails

### Requirement: HEB-223 Sub-state existence

While the source state of a sub-state has a value outside the allowed source values, the Hearth state machine shall hold no value for that sub-state.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/state_set.rs:195`, `crates/bevy_state/src/state/transitions.rs:194`.

#### Scenario: Acceptance

- **GIVEN** a sub-state allowed only while the source is InGame
- **WHEN** the source moves from InGame to Menu
- **THEN** the sub-state resource is absent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-223
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-223 fails

### Requirement: HEB-224 Multiple-source states

When any source state of a computed state or sub-state writes a transition event, the Hearth state machine shall recompute the computed state, or re-evaluate whether the sub-state exists, from the current values of all its sources.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/state_set.rs:285`, `crates/bevy_state/src/state/state_set.rs:279`, `crates/bevy_state/src/state/state_set.rs:325`.

#### Scenario: Acceptance

- **GIVEN** a computed state with sources S1 and S2
- **WHEN** only S2 changes
- **THEN** the computed state reflects the new S2 value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-224
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-224 fails

### Requirement: HEB-225 Same-state transitions propagate

When a same-state transition is applied to a source state, the Hearth state machine shall write a same-state transition event for each dependent sub-state and computed state that still exists.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/state_set.rs:184`, `crates/bevy_state/src/state/state_set.rs:122`, `crates/bevy_state/src/state/transitions.rs:160`.

#### Scenario: Acceptance

- **GIVEN** source state S in B(true) with a sub-state of S
- **WHEN** NextState of S is set with a plain set to B(true) and the transition runs
- **THEN** exactly one transition event of S and one of the sub-state exist

#### Scenario: Single-source computed state reruns OnEnter

- **GIVEN** a source state S with a single-source computed state C whose same-state transitions are allowed by default and an OnEnter(C) system
- **WHEN** NextState of S is set with a plain set to its current value and the transition runs
- **THEN** OnEnter(C) runs once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-225
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-225 fails

### Requirement: HEB-226 Dependent transition order

When dependent states transition in one run, the Hearth state machine shall run the exit schedules from the most dependent state to the root state and the enter schedules from the root state to the most dependent state.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/state_set.rs:132`, `crates/bevy_state/src/state/state_set.rs:136`, `crates/bevy_state/src/state/transitions.rs:230`.

#### Scenario: Acceptance

- **GIVEN** a root state R, a sub-state of R and a computed state derived from that sub-state, all changing in one transition
- **WHEN** the transition runs
- **THEN** exits run computed, sub, root and enters run root, sub, computed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-226
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-226 fails

### Requirement: HEB-227 State conditions

When the state_exists or state_changed condition is evaluated, the Hearth state conditions shall report whether the state resource exists, or whether it exists and was inserted or had its value replaced since the condition last ran.

Source: Bevy v0.20.1 `crates/bevy_state/src/condition.rs:48`, `crates/bevy_state/src/condition.rs:169`, `crates/bevy_state/src/state/transitions.rs:153`.

#### Scenario: Acceptance

- **GIVEN** a state S that changed in this frame
- **WHEN** state_exists and state_changed are evaluated
- **THEN** both return true

#### Scenario: Absent state is not changed

- **GIVEN** no State resource for S
- **WHEN** state_changed is evaluated
- **THEN** it returns false

#### Scenario: Same-state transition is not a change

- **GIVEN** current state A, state_changed already evaluated after A was set, and NextState set to A with a plain set
- **WHEN** the transition runs and state_changed is evaluated
- **THEN** it returns false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-227
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-227 fails

### Requirement: HEB-228 Set state command

When a set-state command is applied, the Hearth state machine shall set the pending next state to the given value.

Source: Bevy v0.20.1 `crates/bevy_state/src/commands.rs:29`, `crates/bevy_state/src/commands.rs:34`.

#### Scenario: Acceptance

- **GIVEN** current state A
- **WHEN** a set-state command for B is applied and the transition runs
- **THEN** the current state is B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-228
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-228 fails

### Requirement: HEB-229 Last transition

When the last transition of a state type is requested, the Hearth state machine shall return the most recent transition event of that type that the caller has not yet read, or none in the absence of such an event.

Source: Bevy v0.20.1 `crates/bevy_state/src/state/transitions.rs:240`.

#### Scenario: Acceptance

- **GIVEN** transitions A to B and then B to C
- **WHEN** the last transition is requested
- **THEN** it reports B to C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-229
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-229 fails

### Requirement: HEB-230 Despawn on state exit or enter

When a state transition that is not a disallowed same-state transition exits or enters the state named by an entity despawn marker, the Hearth state machine shall despawn that entity, including a disabled entity.

Source: Bevy v0.20.1 `crates/bevy_state/src/state_scoped.rs:177`, `crates/bevy_state/src/state_scoped.rs:251`, `crates/bevy_state/src/state_scoped.rs:170`.

#### Scenario: Acceptance

- **GIVEN** an entity marked DespawnOnExit(InGame) while in InGame
- **WHEN** the state moves to Menu
- **THEN** the entity is despawned

#### Scenario: Same-state transition

- **GIVEN** an entity marked DespawnOnExit(On) while in On
- **WHEN** the state is set to On with a plain set, and later a second such entity sees set_if_different(On)
- **THEN** the first entity is despawned and the second entity remains

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-230
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-230 fails

### Requirement: HEB-231 Despawn by transition predicate

When a state transition event that is not a disallowed same-state transition satisfies the predicate of an entity DespawnWhen marker, the Hearth state machine shall despawn that entity.

Source: Bevy v0.20.1 `crates/bevy_state/src/state_scoped.rs:100`, `crates/bevy_state/src/state_scoped.rs:95`.

#### Scenario: Acceptance

- **GIVEN** an entity with DespawnWhen whose predicate matches transitions into Paused
- **WHEN** the state moves to Paused
- **THEN** the entity is despawned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-231
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-231 fails

### Requirement: HEB-232 Disable and enable by state

When a state transition that is not a disallowed same-state transition matches the state or predicate of an entity disable or enable marker, the Hearth state machine shall add or remove the disabled marker on that entity and all its descendants.

Source: Bevy v0.20.1 `crates/bevy_state/src/state_scoped.rs:414`, `crates/bevy_state/src/state_scoped.rs:655`, `crates/bevy_state/src/state_scoped.rs:731`.

#### Scenario: Acceptance

- **GIVEN** an entity with one child and DisableOnExit(InGame) while in InGame
- **WHEN** the state moves to Menu
- **THEN** the entity and its child hold the disabled marker and default queries skip both

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-232
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-232 fails

### Requirement: HEB-233 State-scoped messages

When a state transition exits or enters the state that scopes a message type, the Hearth state machine shall clear every stored message of that type.

Source: Bevy v0.20.1 `crates/bevy_state/src/state_scoped_events.rs:17`, `crates/bevy_state/src/state_scoped_events.rs:83`, `crates/bevy_state/src/state_scoped_events.rs:122`.

#### Scenario: Acceptance

- **GIVEN** messages of type M scoped to exit from InGame and two stored M messages
- **WHEN** the state moves from InGame to Menu
- **THEN** no M message is readable

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-233
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-233 fails

### Requirement: HEB-234 Reflected state access

Where the bevy_reflect feature is enabled, when a registered state is accessed through the type registry, the Hearth state machine shall read the current state and set the next state with the same effect as the typed calls.

Source: Bevy v0.20.1 `crates/bevy_state/src/reflect.rs:44`, `crates/bevy_state/src/reflect.rs:103`, `crates/bevy_state/src/reflect.rs:113`.

#### Scenario: Acceptance

- **GIVEN** a registered state S in A
- **WHEN** the next state is set to B through the registry and the transition runs
- **THEN** the current state read through the registry is B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-234
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-234 fails
