# Hearth run conditions

## ADDED Requirements

### Requirement: HEB-167 Run once condition

The Hearth run_once condition shall return true on its first evaluation and false on every later evaluation.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/condition.rs:649`, `crates/bevy_ecs/src/schedule/condition.rs:650`.

#### Scenario: Acceptance

- **GIVEN** a system with the run_once condition
- **WHEN** the schedule runs three times
- **THEN** the system runs only in the first run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-167
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-167 fails

### Requirement: HEB-168 Resource presence conditions

When a resource presence or value condition is evaluated, the Hearth resource conditions shall return whether the resource exists and, for value forms, whether it equals the value or satisfies the predicate, with exists-and forms returning false and resource_equals failing with a missing-resource error for an absent resource.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/condition.rs:692`, `crates/bevy_ecs/src/schedule/condition.rs:732`, `crates/bevy_ecs/src/schedule/condition.rs:775`, `crates/bevy_ecs/src/schedule/condition.rs:829`.

#### Scenario: Acceptance

- **GIVEN** a resource R(3) and the conditions resource_exists, resource_equals(R(3)) and resource_exists_and_equals(R(4))
- **WHEN** the conditions are evaluated
- **THEN** they return true, true and false

#### Scenario: Absent resource

- **GIVEN** no resource R
- **WHEN** resource_exists, resource_exists_and_equals(R(3)) and resource_exists_and with an always-true predicate are evaluated
- **THEN** all three return false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-168
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-168 fails

### Requirement: HEB-169 Resource change conditions

When a resource change condition is evaluated, the Hearth resource conditions shall report whether the resource was added, or added or mutably dereferenced, since the previous evaluation of that condition, or for resource_removed whether the resource is absent and was present at the previous evaluation of that condition, with resource_changed failing with a missing-resource error for an absent resource.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/condition.rs:925`, `crates/bevy_ecs/src/schedule/condition.rs:1099`, `crates/bevy_ecs/src/schedule/condition.rs:869`.

#### Scenario: Acceptance

- **GIVEN** a resource R changed between two evaluations of resource_changed
- **WHEN** the condition is evaluated a second time
- **THEN** it returns true, and false on a third evaluation without change

#### Scenario: Removal

- **GIVEN** a resource R present when resource_removed is first evaluated
- **WHEN** R is removed and resource_removed is evaluated twice more
- **THEN** the three evaluations return false, true and false

#### Scenario: Removal and reinsertion

- **GIVEN** a resource R present when resource_removed is first evaluated
- **WHEN** R is removed and inserted again before the second evaluation
- **THEN** the second evaluation returns false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-169
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-169 fails

### Requirement: HEB-170 Message condition

The Hearth on_message condition shall return true exactly in the case that a message of its type was written that the condition has not yet seen.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/condition.rs:1153`.

#### Scenario: Acceptance

- **GIVEN** a system with on_message of M and one M written
- **WHEN** the schedule runs twice
- **THEN** the system runs only in the first run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-170
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-170 fails

### Requirement: HEB-171 Entity conditions

When an entity condition is evaluated, the Hearth entity conditions shall return whether some entity holds the component, whether a component of the type was removed since the previous evaluation, or whether some entity matches the query filter.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/condition.rs:1196`, `crates/bevy_ecs/src/schedule/condition.rs:1207`, `crates/bevy_ecs/src/schedule/condition.rs:1219`.

#### Scenario: Acceptance

- **GIVEN** one entity holding A and none holding B
- **WHEN** any_with_component of A and of B are evaluated
- **THEN** they return true and false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-171
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-171 fails

### Requirement: HEB-172 Negated condition

The Hearth not condition shall return the negation of its inner condition.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/condition.rs:1392`, `crates/bevy_ecs/src/schedule/condition.rs:1258`.

#### Scenario: Acceptance

- **GIVEN** a condition that returns true
- **WHEN** it is wrapped with not and evaluated
- **THEN** the result is false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-172
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-172 fails

### Requirement: HEB-173 Condition edge detection

When a condition_changed or condition_changed_to wrapper is evaluated, the Hearth condition wrapper shall return true only when the inner condition result differs from its previous result, and for condition_changed_to only when the new result equals the target.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/condition.rs:1305`, `crates/bevy_ecs/src/schedule/condition.rs:1365`.

#### Scenario: Acceptance

- **GIVEN** an inner condition returning false, true, true across three evaluations
- **WHEN** condition_changed is evaluated three times
- **THEN** it returns false, true, false

#### Scenario: Changed to target

- **GIVEN** an inner condition returning true, true, false, true across four evaluations
- **WHEN** condition_changed_to with target true is evaluated four times
- **THEN** it returns true, false, false, true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-173
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-173 fails

### Requirement: HEB-174 Short-circuit combinators

When a short-circuit combined condition can decide its result from the first condition, the Hearth condition combinator shall return that result without running the second condition.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/condition.rs:1444`, `crates/bevy_ecs/src/schedule/condition.rs:1576`, `crates/bevy_ecs/src/schedule/condition.rs:1488`.

#### Scenario: Acceptance

- **GIVEN** an and-then combination whose first condition returns false and whose second condition counts its runs
- **WHEN** the combination is evaluated
- **THEN** it returns false and the second condition ran zero times

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-174
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-174 fails

### Requirement: HEB-175 Eager combinators

When an eager combined condition is evaluated, the Hearth condition combinator shall run both conditions and return the boolean operation of their results.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/condition.rs:1466`, `crates/bevy_ecs/src/schedule/condition.rs:1598`, `crates/bevy_ecs/src/schedule/condition.rs:1642`.

#### Scenario: Acceptance

- **GIVEN** an and-eager combination whose first condition returns false and whose second condition counts its runs
- **WHEN** the combination is evaluated
- **THEN** it returns false and the second condition ran once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-175
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-175 fails

### Requirement: HEB-176 Several run conditions

When a system has several run conditions, the Hearth scheduler shall evaluate every condition without short-circuit and run the system only when every condition returns true, counting a failed condition as false.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:271`, `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:842`, `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:244`.

#### Scenario: Acceptance

- **GIVEN** a system with a first condition returning false and a second condition returning true that counts its runs
- **WHEN** the schedule runs
- **THEN** the system does not run and the second condition ran once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-176
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-176 fails

### Requirement: HEB-177 Distributed run conditions

When a run condition is distributed over a group of systems, the Hearth scheduler shall evaluate a separate copy of the condition for each system of the group.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/config.rs:228`, `crates/bevy_ecs/src/schedule/config.rs:232`.

#### Scenario: Acceptance

- **GIVEN** run_once distributed over systems a and b
- **WHEN** the schedule runs
- **THEN** both a and b run once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-177
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-177 fails

### Requirement: HEB-178 Condition change ticks

When a run condition reads change detection, the Hearth scheduler shall compare changes against the last-run tick of that condition rather than of the system it guards.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/function_system.rs:741`, `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:244`, `crates/bevy_ecs/src/schedule/mod.rs:475`.

#### Scenario: Acceptance

- **GIVEN** a system guarded by a change condition on R1 and a change condition on R2, after a run in which neither resource changed
- **WHEN** R1 changes before one run and R2 changes before the next run
- **THEN** the system runs in neither run, because each condition consumed its own change in its own run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-178
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-178 fails
