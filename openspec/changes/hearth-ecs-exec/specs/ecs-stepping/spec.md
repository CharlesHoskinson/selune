# Hearth system stepping

## ADDED Requirements

### Requirement: HEB-161 Stepping disabled

While stepping is disabled, the Hearth scheduler shall run every system of a stepped schedule, including systems marked never-run.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/stepping.rs:96`, `crates/bevy_ecs/src/schedule/stepping.rs:213`.

#### Scenario: Acceptance

- **GIVEN** a stepped schedule with systems a and b, a marked never-run, and stepping disabled
- **WHEN** the schedule runs
- **THEN** a and b run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-161
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-161 fails

### Requirement: HEB-162 Stepping waits

While stepping is enabled and no step or continue is pending, the Hearth scheduler shall run only the systems marked always-run in a stepped schedule.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/stepping.rs:201`, `crates/bevy_ecs/src/schedule/stepping.rs:244`.

#### Scenario: Acceptance

- **GIVEN** stepping enabled with system a marked always-run and system b unmarked
- **WHEN** the schedule runs without a step request
- **THEN** only a runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-162
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-162 fails

### Requirement: HEB-163 Step frame

When a step is requested, the Hearth scheduler shall run the next steppable system after the stepping cursor and advance the cursor to it.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/stepping.rs:226`, `crates/bevy_ecs/src/schedule/stepping.rs:167`.

#### Scenario: Acceptance

- **GIVEN** stepping enabled with steppable systems a and b and the cursor at the start
- **WHEN** one step is requested and the schedule runs
- **THEN** only a runs and the cursor points after a

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-163
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-163 fails

### Requirement: HEB-164 Continue frame

When continue is requested, the Hearth scheduler shall run the remaining steppable systems of the frame up to the next breakpoint.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/stepping.rs:235`, `crates/bevy_ecs/src/schedule/stepping.rs:296`.

#### Scenario: Acceptance

- **GIVEN** steppable systems a, b and c with a breakpoint on c
- **WHEN** continue is requested and the schedule runs
- **THEN** a and b run and c does not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-164
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-164 fails

### Requirement: HEB-165 Never-run systems

While stepping is enabled, the Hearth scheduler shall skip each system marked never-run in every run of a stepped schedule.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/stepping.rs:270`.

#### Scenario: Acceptance

- **GIVEN** stepping enabled with system b marked never-run
- **WHEN** the schedule runs while waiting, after a step request and after a continue request
- **THEN** b never runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-165
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-165 fails

### Requirement: HEB-166 Clearing stepping marks

When the stepping marks of a system or schedule are cleared, the Hearth scheduler shall treat the affected systems as plain steppable systems.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/stepping.rs:343`, `crates/bevy_ecs/src/schedule/stepping.rs:322`.

#### Scenario: Acceptance

- **GIVEN** system c with a breakpoint
- **WHEN** the breakpoint is cleared and continue is requested
- **THEN** c runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-166
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-166 fails
