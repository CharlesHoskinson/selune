# Hearth labels and interning

## ADDED Requirements

### Requirement: HEB-135 Label interning

When two equal labels are interned, the Hearth label interner shall return interned values that compare equal and refer to one stored instance.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/intern.rs:157`, `crates/bevy_ecs/src/intern.rs:169`, `crates/bevy_ecs/src/intern.rs:76`.

#### Scenario: Acceptance

- **GIVEN** two equal schedule labels built separately
- **WHEN** both are interned
- **THEN** the interned values are equal and share one instance

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-135
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-135 fails

### Requirement: HEB-136 Schedule and system set labels

The Hearth label model shall treat two schedule labels or two system set labels as the same label exactly in the case that their types and values are equal.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/label.rs:30`, `crates/bevy_ecs/src/label.rs:235`, `crates/bevy_ecs/src/schedule/set.rs:216`.

#### Scenario: Acceptance

- **GIVEN** set labels A(1), A(1) and A(2)
- **WHEN** they are compared after interning
- **THEN** the first two are equal and the third differs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-136
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-136 fails

### Requirement: HEB-137 System type sets

The Hearth label model shall place each function system, exclusive or not, in the system type set of its function and treat every system type set of one function as the same set, so that ordering against the function orders that system.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/system/function_system.rs:803`, `crates/bevy_ecs/src/schedule/set.rs:293`, `crates/bevy_ecs/src/schedule/set.rs:216`.

#### Scenario: Acceptance

- **GIVEN** a system made from function f and a system ordered after f
- **WHEN** the schedule runs
- **THEN** the second system runs after f

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-137
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-137 fails
