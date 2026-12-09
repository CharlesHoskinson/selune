# Hearth system stepping

## ADDED Requirements

### Requirement: HEB-161 Stepping disabled

While stepping is disabled, the Hearth scheduler shall run every system of a stepped schedule, including systems marked never-run.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/stepping.rs:514`, `crates/bevy_ecs/src/schedule/stepping.rs:515`, `crates/bevy_ecs/src/schedule/schedule.rs:594`.

#### Scenario: Acceptance

- **GIVEN** a stepped schedule with systems a and b, a marked never-run, and stepping disabled
- **WHEN** the schedule runs
- **THEN** a and b run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-161
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-161 fails

### Requirement: HEB-162 Stepping waits

Where the bevy_debug_stepping feature is enabled, while stepping is enabled and no step or continue is pending, the Hearth scheduler shall run only the systems marked always-run in a stepped schedule.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/stepping.rs:756`, `crates/bevy_ecs/src/schedule/stepping.rs:749`.

#### Scenario: Acceptance

- **GIVEN** stepping enabled with system a marked always-run and system b unmarked
- **WHEN** the schedule runs without a step request
- **THEN** only a runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-162
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-162 fails

### Requirement: HEB-163 Step frame

Where the bevy_debug_stepping feature is enabled, while stepping is enabled, when a step is requested, the Hearth scheduler shall run in the next frame only the always-run systems and the steppable system at the stepping cursor, even if that system has a breakpoint, and move the cursor to the next steppable system, wrapping to the first one after the end of the frame.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/stepping.rs:763`, `crates/bevy_ecs/src/schedule/stepping.rs:765`, `crates/bevy_ecs/src/schedule/stepping.rs:562`.

#### Scenario: Acceptance

- **GIVEN** stepping enabled with steppable systems a and b, a breakpoint on b and the cursor at the start
- **WHEN** a step is requested before each of three frames
- **THEN** a runs alone in the first frame, b alone in the second and a alone in the third

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-163
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-163 fails

### Requirement: HEB-164 Continue frame

Where the bevy_debug_stepping feature is enabled, while stepping is enabled, when continue is requested, the Hearth scheduler shall run the steppable systems from the stepping cursor to the end of the frame, stopping before the first breakpoint system that is not under the cursor and running a breakpoint system that is under the cursor.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/stepping.rs:774`, `crates/bevy_ecs/src/schedule/stepping.rs:787`, `crates/bevy_ecs/src/schedule/stepping.rs:788`.

#### Scenario: Acceptance

- **GIVEN** steppable systems a, b and c with a breakpoint on c
- **WHEN** continue is requested and the schedule runs
- **THEN** a and b run and c does not

#### Scenario: Continue past breakpoint

- **GIVEN** the frame state after the acceptance scenario, with the cursor on c
- **WHEN** continue is requested again and the schedule runs
- **THEN** c runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-164
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-164 fails

### Requirement: HEB-165 Never-run systems

Where the bevy_debug_stepping feature is enabled, while stepping is enabled, the Hearth scheduler shall skip each system marked never-run in every run of a stepped schedule.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/stepping.rs:739`, `crates/bevy_ecs/src/schedule/stepping.rs:740`.

#### Scenario: Acceptance

- **GIVEN** stepping enabled with system b marked never-run
- **WHEN** the schedule runs while waiting, after a step request and after a continue request
- **THEN** b never runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-165
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-165 fails

### Requirement: HEB-166 Clearing stepping marks

Where the bevy_debug_stepping feature is enabled, when the stepping marks of a system or schedule are cleared, the Hearth scheduler shall treat the affected systems as plain steppable systems.

Source: Bevy v0.20.1 `crates/bevy_ecs/src/schedule/stepping.rs:639`, `crates/bevy_ecs/src/schedule/stepping.rs:650`, `crates/bevy_ecs/src/schedule/stepping.rs:668`.

#### Scenario: Acceptance

- **GIVEN** stepping enabled with systems a and b, a breakpoint on b and the cursor at the start of a frame
- **WHEN** the breakpoint on b is cleared and continue is requested
- **THEN** a and b both run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-166
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-166 fails
