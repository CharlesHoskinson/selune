# Hearth schedule building

## ADDED Requirements

### Requirement: HEB-139 Schedule creation on first use

When systems or sets are added to a schedule label that has no schedule, the Hearth schedule store shall create a schedule for that label and add the systems or sets to it.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:51`, `crates/bevy_ecs/src/schedule/schedule.rs:225`.

#### Scenario: Acceptance

- **GIVEN** a schedule store without label S
- **WHEN** a system is added to S
- **THEN** S exists and running it runs the system

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-139
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-139 fails

### Requirement: HEB-140 Temporarily removed schedules

When a schedule is removed temporarily, the Hearth schedule store shall report its label as temporarily removed until the schedule is reinserted under the same label.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:94`, `crates/bevy_ecs/src/schedule/schedule.rs:82`.

#### Scenario: Acceptance

- **GIVEN** a schedule store holding S
- **WHEN** S is removed temporarily and later reinserted
- **THEN** between the two calls S is listed as temporarily removed and after reinsert S is present

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-140
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-140 fails

### Requirement: HEB-141 System removal keeps order

When systems are removed with a cleanup policy that keeps transitive order, the Hearth schedule builder shall order each predecessor of the removed nodes before each of their successors.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:238`, `crates/bevy_ecs/src/schedule/schedule.rs:1721`.

#### Scenario: Acceptance

- **GIVEN** systems A before B before C
- **WHEN** B is removed with the RemoveSetAndSystems policy
- **THEN** A still runs before C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-141
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-141 fails

### Requirement: HEB-142 Schedule errors

If a schedule operation needs an uninitialized schedule, a missing set or a missing schedule, then the Hearth schedule store shall return the matching schedule error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/error.rs:284`.

#### Scenario: Acceptance

- **GIVEN** a schedule store without label S
- **WHEN** systems in a set of S are removed
- **THEN** a schedule-not-found error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-142
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-142 fails

### Requirement: HEB-143 Ambiguity detection

Where ambiguity detection is set to error, the Hearth schedule builder shall reject a schedule that holds two systems with conflicting access and no order between them.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:1839`, `crates/bevy_ecs/src/schedule/node.rs:666`.

#### Scenario: Acceptance

- **GIVEN** two systems that both write A with no ordering and ambiguity detection set to error
- **WHEN** the schedule is built
- **THEN** the build fails with an ambiguity error naming both systems

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-143
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-143 fails

### Requirement: HEB-144 Ambiguity exemptions

When a system is declared ambiguous with another system, a set or a component, the Hearth schedule builder shall report no ambiguity for conflicts covered by that declaration.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:193`, `crates/bevy_ecs/src/schedule/schedule.rs:269`.

#### Scenario: Acceptance

- **GIVEN** two unordered systems that both write A, declared ambiguous with each other, with ambiguity detection set to error
- **WHEN** the schedule is built
- **THEN** the build succeeds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-144
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-144 fails

### Requirement: HEB-145 Hierarchy redundancy detection

Where hierarchy redundancy detection is set to error, the Hearth schedule builder shall reject a schedule whose set hierarchy holds a membership edge implied by other membership edges.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:1839`.

#### Scenario: Acceptance

- **GIVEN** set S1 in S2, S2 in S3 and S1 also in S3, with hierarchy detection set to error
- **WHEN** the schedule is built
- **THEN** the build fails with a hierarchy redundancy error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-145
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-145 fails

### Requirement: HEB-146 System type set ambiguity

If an ordering constraint names the system type set of a function that is added more than once to the schedule, then the Hearth schedule builder shall reject the schedule with a system type set ambiguity error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/node.rs:910`, `crates/bevy_ecs/src/schedule/node.rs:870`.

#### Scenario: Acceptance

- **GIVEN** function f added twice and a system ordered after f
- **WHEN** the schedule is built
- **THEN** the build fails with a system type set ambiguity error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-146
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-146 fails

### Requirement: HEB-147 Weak ordering

When two systems or sets are ordered with a weak ordering, the Hearth schedule builder shall add the ordering edge only between members whose accesses conflict.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/config.rs:357`.

#### Scenario: Acceptance

- **GIVEN** systems A and B that both write R and system C that reads only S, chained weakly as A, C, B
- **WHEN** the schedule is built
- **THEN** A runs before B and no edge links C with A or B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-147
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-147 fails

### Requirement: HEB-148 Ignore-deferred edges

When an ordering edge is marked to ignore deferred buffers, the Hearth schedule builder shall insert no apply-deferred point for that edge before a system that is not exclusive.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/auto_insert_apply_deferred.rs:34`.

#### Scenario: Acceptance

- **GIVEN** system A with commands ordered before system B through an ignore-deferred edge
- **WHEN** the schedule is built
- **THEN** no apply-deferred system lies between A and B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-148
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-148 fails

### Requirement: HEB-149 Explicit sync point reuse

When an unconditional apply-deferred system already lies between two ordered systems, the Hearth schedule builder shall insert no additional apply-deferred point between them.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/auto_insert_apply_deferred.rs:27`.

#### Scenario: Acceptance

- **GIVEN** system A with commands, an explicit apply-deferred system D and system B chained as A, D, B
- **WHEN** the schedule is built
- **THEN** D is the only apply-deferred point between A and B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-149
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-149 fails

### Requirement: HEB-150 Final apply-deferred

Where final apply-deferred is enabled for a schedule, the Hearth scheduler shall apply every pending deferred buffer at the end of each run of that schedule.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:565`, `crates/bevy_ecs/src/schedule/schedule.rs:694`.

#### Scenario: Acceptance

- **GIVEN** a schedule whose last system queues a spawn, with final apply-deferred enabled
- **WHEN** the schedule runs
- **THEN** the spawned entity exists after the run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-150
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-150 fails

### Requirement: HEB-151 Seeded shuffle

Where a shuffle seed is set, the Hearth schedule builder shall produce a system order that satisfies every ordering constraint and is the same for every build with that seed.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:1839`.

#### Scenario: Acceptance

- **GIVEN** a schedule with ten unordered systems and two ordering constraints, built twice with seed 7
- **WHEN** the two orders are compared
- **THEN** they are equal and both satisfy the constraints

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-151
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-151 fails

### Requirement: HEB-152 Schedule build passes

When build passes are added to a schedule, the Hearth schedule builder shall run each pass on the dependency graph before the topological sort in the order the passes were added.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/pass.rs:22`, `crates/bevy_ecs/src/schedule/schedule.rs:516`.

#### Scenario: Acceptance

- **GIVEN** two build passes P1 and P2 that record their calls
- **WHEN** the schedule is built
- **THEN** the record reads P1 then P2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-152
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-152 fails

### Requirement: HEB-153 Schedule graph inspection

When a schedule is initialized, the Hearth schedule builder shall list each system with a stable key, its name and its access, and list the system keys of each set.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:759`, `crates/bevy_ecs/src/schedule/schedule.rs:1018`.

#### Scenario: Acceptance

- **GIVEN** a schedule with systems a and b in set S and system c outside S
- **WHEN** the system keys of S are listed
- **THEN** the list holds exactly the keys of a and b

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-153
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-153 fails

### Requirement: HEB-154 Schedule-wide settings

When build settings are configured for all schedules, the Hearth schedule store shall apply those settings to every schedule it holds.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:186`.

#### Scenario: Acceptance

- **GIVEN** a store with schedules S1 and S2
- **WHEN** ambiguity detection is set to error for all schedules
- **THEN** both schedules report ambiguity detection as error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-154
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-154 fails

### Requirement: HEB-155 Chain configuration

When a group of systems is configured as chained, the Hearth schedule builder shall add an ordering edge from each member to the next member and no edge outside the group.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:293`, `crates/bevy_ecs/src/schedule/schedule.rs:304`.

#### Scenario: Acceptance

- **GIVEN** a group (a, b) chained and added after system x
- **WHEN** the schedule is built
- **THEN** edges a to b and x to a and x to b exist and no edge orders b before x

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-155
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-155 fails
