# Hearth change detection

## ADDED Requirements

### Requirement: HEB-094 Wrapping tick comparison

When a tick is compared with a last-run tick relative to a current tick, the Hearth change detector shall order the two by their wrapping distance back from the current tick, each capped at the maximum change age, and report the tick newer only for a strictly smaller distance.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/tick.rs:66`, `crates/bevy_ecs/src/change_detection/tick.rs:63`, `crates/bevy_ecs/src/change_detection/tick.rs:64`.

#### Scenario: Acceptance

- **GIVEN** a current tick 5, a last-run tick 4294967290 before the 32-bit wrap and a tick 2 after it
- **WHEN** tick 2 and tick 4294967290 are each compared with the last-run tick
- **THEN** tick 2 is reported newer and tick 4294967290 is not, since equal distances are not newer

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-094
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-094 fails

### Requirement: HEB-095 Change-detecting references

When a change-detecting reference is inspected, the Hearth change detector shall report it as changed exactly in the case that its change tick is newer than the last-run tick of the inspecting system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/traits.rs:377`, `crates/bevy_ecs/src/change_detection/traits.rs:391`, `crates/bevy_ecs/src/change_detection/tick.rs:66`.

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

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/traits.rs:372`, `crates/bevy_ecs/src/change_detection/traits.rs:384`, `crates/bevy_ecs/src/change_detection/tick.rs:66`.

#### Scenario: Acceptance

- **GIVEN** a component added at tick 3 read by a system whose last run was tick 5, and a component added at tick 7
- **WHEN** is_added is read for both
- **THEN** the first reports false and the second reports true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-096
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-096 fails

### Requirement: HEB-097 Mutation marks changed

When a change-detecting mutable reference to a component or resource is mutably dereferenced or receives set_changed, the Hearth change detector shall set the change tick to the tick of the current system run, also for a dereference that writes no value.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/traits.rs:497`, `crates/bevy_ecs/src/change_detection/traits.rs:448`.

#### Scenario: Acceptance

- **GIVEN** a component A unchanged since tick 2
- **WHEN** a system running at tick 8 writes A through a mutable reference
- **THEN** the change tick of A is 8

#### Scenario: Dereference without write

- **GIVEN** a component A with change tick 2
- **WHEN** a system running at tick 8 mutably dereferences A without writing a value
- **THEN** the change tick of A is 8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-097
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-097 fails

### Requirement: HEB-098 Bypass change detection

When a component is mutated through bypass_change_detection, the Hearth change detector shall leave its change tick unchanged.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/traits.rs:489`, `crates/bevy_ecs/src/change_detection/params.rs:1545`, `crates/bevy_ecs/src/change_detection/params.rs:1094`.

#### Scenario: Acceptance

- **GIVEN** a component A with change tick 2
- **WHEN** a system at tick 8 mutates A through bypass_change_detection
- **THEN** the change tick of A is still 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-098
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-098 fails

### Requirement: HEB-099 Mapped mutable references

When a mutable reference is mapped with map_unchanged, filter_map_unchanged or try_map_unchanged, the Hearth change detector shall share the original ticks with the mapped reference, leave the change tick unchanged by the mapping, and set it to the current run tick on a mutable dereference of the mapped reference.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/traits.rs:568`, `crates/bevy_ecs/src/change_detection/traits.rs:567`, `crates/bevy_ecs/src/change_detection/traits.rs:592`.

#### Scenario: Acceptance

- **GIVEN** a mutable reference to A with change tick 2, mapped to its field x by a system running at tick 8
- **WHEN** the mapped field is read and then written through the mapped reference
- **THEN** the read leaves the change tick at 2 and the write sets it to 8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-099
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-099 fails

### Requirement: HEB-100 Untyped mutable references

When an untyped mutable reference is accessed with as_mut or set_changed, or a typed reference made from it by with_type or map_unchanged is mutably dereferenced, the Hearth change detector shall set the change tick of the component to the current run tick.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/params.rs:1410`, `crates/bevy_ecs/src/change_detection/params.rs:1515`, `crates/bevy_ecs/src/change_detection/params.rs:1457`.

#### Scenario: Acceptance

- **GIVEN** an untyped mutable reference to A
- **WHEN** it is converted with with_type and mutated
- **THEN** the change tick of A is the current tick

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-100
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-100 fails

### Requirement: HEB-101 Change source locations

Where the track_location cargo feature is enabled, the Hearth change detector shall record, for each component and resource, the caller location of its most recent insertion or tracked mutable access, including a mutable dereference without a write and excluding access through bypass_change_detection.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/traits.rs:498`, `crates/bevy_ecs/src/change_detection/traits.rs:449`, `crates/bevy_ecs/src/change_detection/traits.rs:489`, `crates/bevy_ecs/src/change_detection/maybe_location.rs:25`, `crates/bevy_ecs/src/change_detection/params.rs:476`.

Deviation from Bevy v0.20.1: contiguous mark_all_as_changed lacks #[track_caller] and records its own line, against the changed_by doc; Hearth records the caller, citing `crates/bevy_ecs/src/change_detection/params.rs:471`, `crates/bevy_ecs/src/change_detection/traits.rs:91`.

#### Scenario: Acceptance

- **GIVEN** change-location tracking enabled and a mutation of A at source location L
- **WHEN** changed_by of A is read
- **THEN** it returns L

#### Scenario: Dereference and bypass

- **GIVEN** change-location tracking enabled and a component A last changed at location L
- **WHEN** A is mutably dereferenced without a write at location L2 and then mutated through bypass_change_detection at location L3
- **THEN** changed_by of A returns L2

#### Scenario: Contiguous mark

- **GIVEN** the track_location feature enabled and a contiguous mutable column of A
- **WHEN** mark_all_as_changed is called at source location L4
- **THEN** changed_by of every row of the column returns L4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-101
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-101 fails

### Requirement: HEB-102 Contiguous change ticks

When a contiguous query yields a column, the Hearth change detector shall expose the added and changed ticks of that column as slices aligned with the component slice, and set every changed tick of the column to the current run tick on mark_all_as_changed or a mutable dereference of the component slice.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/params.rs:481`, `crates/bevy_ecs/src/change_detection/params.rs:1275`, `crates/bevy_ecs/src/change_detection/params.rs:1106`.

#### Scenario: Acceptance

- **GIVEN** a table of four entities holding A read contiguously with mutable access
- **WHEN** mark_all_as_changed is called
- **THEN** the four changed ticks equal the current tick

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-102
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-102 fails

### Requirement: HEB-103 Summary ticks

Where a table component enables summary ticks, the Hearth change detector shall set the summary tick of its column to the current run tick on every insertion, replacement and typed or untyped change-tick write to a row, including set_last_changed and set_last_added with an older row tick, raise it to the newer change tick of a row moved into the column, report for each column whether its summary tick is newer than the last-run tick of the query, and report no summary for other components.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/change_detection/params.rs:238`, `crates/bevy_ecs/src/change_detection/traits.rs:451`, `crates/bevy_ecs/src/change_detection/traits.rs:472`, `crates/bevy_ecs/src/storage/table/column.rs:203`, `crates/bevy_ecs/src/storage/table/column.rs:228`, `crates/bevy_ecs/src/storage/table/column.rs:268`.

Deviation from Bevy v0.20.1: MutUntyped tick writers skip the summary tick, against the column doc that it stores the latest change to any row; Hearth updates it, citing `crates/bevy_ecs/src/change_detection/params.rs:1514`, `crates/bevy_ecs/src/storage/table/column.rs:498`.

Known Bevy quirk: set_last_changed stamps the summary with the run tick, not the row tick, `crates/bevy_ecs/src/change_detection/traits.rs:468`.

#### Scenario: Acceptance

- **GIVEN** a component with summary ticks enabled in a table of 10 rows, one of which changed
- **WHEN** a query reads the summary tick of the column
- **THEN** the summary reports true, and false after a run with no change

#### Scenario: No summary tick

- **GIVEN** a table component without summary ticks read contiguously
- **WHEN** the summary tick of the column is read
- **THEN** no summary value is returned

#### Scenario: Manual tick setter

- **GIVEN** a component A with summary ticks enabled in a table, and a system running at tick 8
- **WHEN** the system calls set_last_changed with tick 3 on one row of A
- **THEN** the change tick of that row is 3 and the summary tick of the column is 8

#### Scenario: Untyped write

- **GIVEN** a component A with summary ticks enabled in a table whose summary tick is 2
- **WHEN** a system running at tick 8 calls set_changed on an untyped mutable reference to one row of A
- **THEN** the summary tick of the column is 8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-103
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-103 fails
