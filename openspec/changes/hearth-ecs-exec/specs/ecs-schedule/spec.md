# Hearth schedule building

## ADDED Requirements

### Requirement: HEB-139 Schedule creation on first use

When systems or sets are added to a schedule label that has no schedule, the Hearth schedule store shall create a schedule for that label and add the systems or sets to it.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:144`, `crates/bevy_ecs/src/schedule/schedule.rs:230`, `crates/bevy_ecs/src/schedule/schedule.rs:257`.

#### Scenario: Acceptance

- **GIVEN** a schedule store without label S
- **WHEN** a system is added to S
- **THEN** S exists and running it runs the system

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-139
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-139 fails

### Requirement: HEB-140 Temporarily removed schedules

When a schedule held in the store is removed temporarily, the Hearth schedule store shall report its label as temporarily removed until a schedule with that label is inserted or reinserted.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:98`, `crates/bevy_ecs/src/schedule/schedule.rs:83`, `crates/bevy_ecs/src/schedule/schedule.rs:102`.

#### Scenario: Acceptance

- **GIVEN** a schedule store holding S
- **WHEN** S is removed temporarily and later reinserted
- **THEN** between the two calls S is listed as temporarily removed and after reinsert S is present

#### Scenario: Absent label

- **GIVEN** a schedule store without label T
- **WHEN** T is removed temporarily
- **THEN** the call returns nothing, T is recorded as an empty label and T is not listed as temporarily removed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-140
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-140 fails

### Requirement: HEB-141 System removal keeps order

When systems are removed with a cleanup policy that keeps transitive order, the Hearth schedule builder shall order each predecessor of the removed nodes before each of their successors.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:1093`, `crates/bevy_ecs/src/schedule/schedule.rs:1105`, `crates/bevy_ecs/src/schedule/schedule.rs:1042`.

#### Scenario: Acceptance

- **GIVEN** systems A before B before C
- **WHEN** B is removed with the RemoveSetAndSystems policy
- **THEN** A still runs before C

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-141
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-141 fails

### Requirement: HEB-142 Schedule errors

If a set removal names a schedule label the store lacks, names a set the schedule lacks, or finds the schedule changed since its last initialization and the rebuild it then runs fails, then the Hearth schedule store shall return the schedule-not-found error, the set-not-found error or the wrapped schedule build error respectively.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:246`, `crates/bevy_ecs/src/schedule/schedule.rs:1028`, `crates/bevy_ecs/src/schedule/schedule.rs:479`.

#### Scenario: Acceptance

- **GIVEN** a schedule store without label S
- **WHEN** systems in a set of S are removed
- **THEN** a schedule-not-found error is returned

#### Scenario: Missing set

- **GIVEN** an initialized schedule S without set X
- **WHEN** systems in set X of S are removed
- **THEN** a set-not-found error is returned and S is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-142
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-142 fails

### Requirement: HEB-143 Ambiguity detection

Where ambiguity detection is set to error, the Hearth schedule builder shall reject a schedule that holds two systems with no order between them whose accesses conflict after ambiguity exemptions are applied.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:1367`, `crates/bevy_ecs/src/schedule/node.rs:605`, `crates/bevy_ecs/src/schedule/node.rs:615`.

#### Scenario: Acceptance

- **GIVEN** two systems that both write A with no ordering and ambiguity detection set to error
- **WHEN** the schedule is built
- **THEN** the build fails with an ambiguity error naming both systems

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-143
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-143 fails

### Requirement: HEB-144 Ambiguity exemptions

When a pair of systems is exempted by an ambiguity declaration between them or their sets, by an ambiguous-with-all declaration on either system, or by store-wide ignored components that cover every component they conflict on, the Hearth schedule builder shall report no ambiguity for that pair.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/node.rs:606`, `crates/bevy_ecs/src/schedule/node.rs:623`, `crates/bevy_ecs/src/schedule/schedule.rs:1353`.

#### Scenario: Acceptance

- **GIVEN** two unordered systems that both write A, declared ambiguous with each other, with ambiguity detection set to error
- **WHEN** the schedule is built
- **THEN** the build succeeds

#### Scenario: Ignored component does not cover exclusive access

- **GIVEN** an exclusive system and a system writing A, unordered, with A ignored store-wide and ambiguity detection set to error
- **WHEN** the schedule is built
- **THEN** the build fails with an ambiguity error for that pair

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-144
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-144 fails

### Requirement: HEB-145 Hierarchy redundancy detection

Where hierarchy redundancy detection is set to error, the Hearth schedule builder shall reject a schedule whose set hierarchy holds a membership edge implied by other membership edges.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:1243`, `crates/bevy_ecs/src/schedule/schedule.rs:1249`.

#### Scenario: Acceptance

- **GIVEN** set S1 in S2, S2 in S3 and S1 also in S3, with hierarchy detection set to error
- **WHEN** the schedule is built
- **THEN** the build fails with a hierarchy redundancy error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-145
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-145 fails

### Requirement: HEB-146 System type set ambiguity

If an ordering constraint or an ambiguity declaration names the system type set of a function that is added more than once to the schedule, then the Hearth schedule builder shall reject the schedule with a system type set ambiguity error.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/node.rs:884`, `crates/bevy_ecs/src/schedule/schedule.rs:1269`.

#### Scenario: Acceptance

- **GIVEN** function f added twice and a system ordered after f
- **WHEN** the schedule is built
- **THEN** the build fails with a system type set ambiguity error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-146
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-146 fails

### Requirement: HEB-147 Weak ordering

When systems or sets are ordered with a weak ordering, the Hearth schedule builder shall keep an ordering, direct or transitive, only between weakly ordered system pairs where one's access conflicts with the other's access or run-condition access, either is exclusive, the earlier has deferred buffers, or the pair is also ordered strictly.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:1411`, `crates/bevy_ecs/src/schedule/schedule.rs:1421`, `crates/bevy_ecs/src/schedule/schedule.rs:1521`.

#### Scenario: Acceptance

- **GIVEN** systems A and B that both write R and system C that reads only S, chained weakly as A, C, B
- **WHEN** the schedule is built
- **THEN** A runs before B and no edge links C with A or B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-147
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-147 fails

### Requirement: HEB-148 Ignore-deferred edges

When an ordering edge to a non-exclusive system is marked to ignore deferred buffers, the Hearth schedule builder shall add no sync distance for that edge and carry the source's pending buffers to the target's outgoing edges, though another path that raises the target's sync distance still puts a sync point on that edge.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/auto_insert_apply_deferred.rs:156`, `crates/bevy_ecs/src/schedule/auto_insert_apply_deferred.rs:165`, `crates/bevy_ecs/src/schedule/auto_insert_apply_deferred.rs:196`.

#### Scenario: Acceptance

- **GIVEN** system A with commands ordered before system B through an ignore-deferred edge
- **WHEN** the schedule is built
- **THEN** no apply-deferred system lies between A and B

#### Scenario: Another path raises the distance

- **GIVEN** system A with commands ordered before system B through an ignore-deferred edge and before system C through a plain edge, with C ordered before B
- **WHEN** the schedule is built
- **THEN** one apply-deferred system runs after A and before both C and B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-148
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-148 fails

### Requirement: HEB-149 Explicit sync point reuse

When an unconditional apply-deferred system already lies between two ordered systems, the Hearth schedule builder shall insert no additional apply-deferred point between them.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/auto_insert_apply_deferred.rs:201`, `crates/bevy_ecs/src/schedule/auto_insert_apply_deferred.rs:207`, `crates/bevy_ecs/src/schedule/auto_insert_apply_deferred.rs:111`.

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

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/executor/multi_threaded.rs:294`, `crates/bevy_ecs/src/schedule/executor/single_threaded.rs:165`, `crates/bevy_ecs/src/schedule/schedule.rs:566`.

#### Scenario: Acceptance

- **GIVEN** a schedule whose last system queues a spawn, with final apply-deferred enabled
- **WHEN** the schedule runs
- **THEN** the spawned entity exists after the run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-150
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-150 fails

### Requirement: HEB-151 Seeded shuffle

Where the debug feature is enabled and a shuffle seed is set, the Hearth schedule builder shall produce a system order that satisfies every ordering constraint and is the same for every build of the same schedule with that seed.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:1306`, `crates/bevy_ecs/src/schedule/schedule.rs:1312`.

#### Scenario: Acceptance

- **GIVEN** conflicting systems s0, s10, s11, s20 and s21 with s10 and s11 after s0 and s20 and s21 after s10, built with seed 100000001
- **WHEN** the schedule runs
- **THEN** the systems run in the order s0, s10, s20, s21, s11, and the same order results on every build with that seed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-151
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-151 fails

### Requirement: HEB-152 Schedule build passes

When build passes are added to a schedule, the Hearth schedule builder shall run each pass on the flattened dependency graph before the final topological sort in the order the pass types were first added, keeping for each pass type only the most recently added pass.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:1289`, `crates/bevy_ecs/src/schedule/schedule.rs:517`.

#### Scenario: Acceptance

- **GIVEN** two build passes P1 and P2 that record their calls
- **WHEN** the schedule is built
- **THEN** the record reads P1 then P2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-152
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-152 fails

### Requirement: HEB-153 Schedule graph inspection

While a schedule's executor is initialized, the Hearth schedule builder shall list each system of the schedule's last build with its key, its name and its access, and list the system keys of each set of a schedule unchanged since its last initialization.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:730`, `crates/bevy_ecs/src/schedule/schedule.rs:708`, `crates/bevy_ecs/src/schedule/schedule.rs:1022`.

#### Scenario: Acceptance

- **GIVEN** a schedule with systems a and b in set S and system c outside S
- **WHEN** the system keys of S are listed
- **THEN** the list holds exactly the keys of a and b

#### Scenario: Changed schedule

- **GIVEN** an initialized schedule to which a system was then added
- **WHEN** the system keys of a set are listed
- **THEN** an uninitialized error is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-153
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-153 fails

### Requirement: HEB-154 Schedule-wide settings

When build settings are configured for all schedules, the Hearth schedule store shall apply those settings to every schedule it holds at that time and not to schedules added later.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:188`.

#### Scenario: Acceptance

- **GIVEN** a store with schedules S1 and S2
- **WHEN** ambiguity detection is set to error for all schedules
- **THEN** both schedules report ambiguity detection as error

#### Scenario: Later schedule

- **GIVEN** a store with schedule S1 configured with ambiguity detection set to error
- **WHEN** schedule S3 is then added
- **THEN** S3 reports the default ambiguity detection ignore

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-154
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-154 fails

### Requirement: HEB-155 Chain configuration

When a group of systems or sets is configured as chained, the Hearth schedule builder shall add an ordering edge from each member to the next member of the group and no other edge for the chain.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/schedule.rs:940`, `crates/bevy_ecs/src/schedule/schedule.rs:924`.

#### Scenario: Acceptance

- **GIVEN** a group (a, b, c) configured as chained
- **WHEN** the schedule is built
- **THEN** edges a to b and b to c exist and the chain adds no edge from a to c

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-155
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-155 fails
