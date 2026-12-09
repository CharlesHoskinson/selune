# Hearth change detection

## ADDED Requirements

### Requirement: HEB-094 Wrapping tick comparison

When two change ticks are compared against a current tick, the Hearth change detector shall order them by their wrapping distance back from the current tick.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/tick.rs:57`, `crates/bevy_ecs/src/change_detection/tick.rs:23`.

#### Scenario: Acceptance

- **GIVEN** a current tick just past the 32-bit wrap, a tick T1 before the wrap and a tick T2 after it
- **WHEN** T2 is compared with T1
- **THEN** T2 is reported newer than T1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-094
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-094 fails

### Requirement: HEB-095 Change-detecting references

When a change-detecting reference is inspected, the Hearth change detector shall report it as changed exactly in the case that its change tick is newer than the last-run tick of the inspecting system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/traits.rs:27`, `crates/bevy_ecs/src/change_detection/params.rs:752`.

#### Scenario: Acceptance

- **GIVEN** a component added at tick 3 and changed at tick 7, read by a system whose last run was tick 5
- **WHEN** is_added and is_changed are read
- **THEN** is_added is false and is_changed is true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-095
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-095 fails

### Requirement: HEB-096 Added detection

When a change-detecting reference is inspected, the Hearth change detector shall report it as added exactly in the case that its added tick is newer than the last-run tick of the inspecting system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/tick.rs:211`.

#### Scenario: Acceptance

- **GIVEN** a component added at tick 3 read by a system whose last run was tick 5, and a component added at tick 7
- **WHEN** is_added is read for both
- **THEN** the first reports false and the second reports true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-096
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-096 fails

### Requirement: HEB-097 Mutation marks changed

When a component is mutated through a change-detecting mutable reference, the Hearth change detector shall set its change tick to the tick of the current system run.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/traits.rs:127`, `crates/bevy_ecs/src/change_detection/params.rs:1018`.

#### Scenario: Acceptance

- **GIVEN** a component A unchanged since tick 2
- **WHEN** a system running at tick 8 writes A through a mutable reference
- **THEN** the change tick of A is 8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-097
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-097 fails

### Requirement: HEB-098 Bypass change detection

When a component is mutated through bypass_change_detection, the Hearth change detector shall leave its change tick unchanged.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/traits.rs:127`, `crates/bevy_ecs/src/change_detection/params.rs:1093`.

#### Scenario: Acceptance

- **GIVEN** a component A with change tick 2
- **WHEN** a system at tick 8 mutates A through bypass_change_detection
- **THEN** the change tick of A is still 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-098
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-098 fails

### Requirement: HEB-099 Mapped mutable references

When a mutable reference is mapped with map_unchanged, filter_map_unchanged or try_map_unchanged, the Hearth change detector shall mark the original component changed only when the mapped reference is mutated.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/traits.rs:565`, `crates/bevy_ecs/src/change_detection/traits.rs:576`.

#### Scenario: Acceptance

- **GIVEN** a mutable reference to A mapped to its field x
- **WHEN** the field is read and then written
- **THEN** the read leaves the change tick unchanged and the write sets it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-099
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-099 fails

### Requirement: HEB-100 Untyped mutable references

When an untyped mutable reference is converted to a typed reference or mutated, the Hearth change detector shall apply the same change tracking as a typed mutable reference.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/params.rs:1367`, `crates/bevy_ecs/src/change_detection/params.rs:1401`.

#### Scenario: Acceptance

- **GIVEN** an untyped mutable reference to A
- **WHEN** it is converted with with_type and mutated
- **THEN** the change tick of A is the current tick

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-100
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-100 fails

### Requirement: HEB-101 Change source locations

Where change-location tracking is enabled, the Hearth change detector shall record the source location of the most recent addition or mutation of each component and resource.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/maybe_location.rs:22`, `crates/bevy_ecs/src/change_detection/params.rs:143`.

#### Scenario: Acceptance

- **GIVEN** change-location tracking enabled and a mutation of A at source location L
- **WHEN** changed_by of A is read
- **THEN** it returns L

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-101
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-101 fails

### Requirement: HEB-102 Contiguous change ticks

When a contiguous query yields a column, the Hearth change detector shall expose the added and changed ticks of that column as slices aligned with the component slice, and mark every row changed on mark_all_as_changed.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/params.rs:1079`, `crates/bevy_ecs/src/change_detection/params.rs:471`.

#### Scenario: Acceptance

- **GIVEN** a table of four entities holding A read contiguously with mutable access
- **WHEN** mark_all_as_changed is called
- **THEN** the four changed ticks equal the current tick

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-102
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-102 fails

### Requirement: HEB-103 Summary ticks

Where a component enables summary ticks, the Hearth change detector shall report for each column whether any instance in that column changed after the previous run of the query, with no false negative.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/params.rs:234`.

#### Scenario: Acceptance

- **GIVEN** a component with summary ticks enabled in a table of 10 rows, one of which changed
- **WHEN** a query reads the summary tick of the column
- **THEN** the summary reports true, and false after a run with no change

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-103
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-103 fails
