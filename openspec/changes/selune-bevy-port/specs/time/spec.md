# Hearth time, virtual clock, fixed timestep and timers

## ADDED Requirements

### Requirement: HRT-056 Default fixed timestep

The Hearth fixed clock shall use a default timestep of 15625 microseconds.

Source: Bevy v0.20.1 `crates/bevy_time/src/fixed.rs:24`, `crates/bevy_time/src/fixed.rs:76`.

#### Scenario: Acceptance

- **GIVEN** a new fixed clock
- **WHEN** its timestep is read
- **THEN** it equals 15625 microseconds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses a 60 Hz default
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-056 fails

### Requirement: HRT-057 Fixed step accumulation

When the fixed main loop runs, the Hearth fixed clock shall run FixedMain once for each whole timestep in the accumulated overstep and keep the remainder as overstep.

Source: Bevy v0.20.1 `crates/bevy_time/src/fixed.rs:216`, `crates/bevy_time/src/fixed.rs:243`, `crates/bevy_time/src/fixed.rs:251`.

#### Scenario: Acceptance

- **GIVEN** a timestep of 10 ms and an overstep of 5 ms
- **WHEN** a frame with a virtual delta of 27 ms runs
- **THEN** FixedMain runs three times and the overstep is 2 ms

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that runs FixedMain once per frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-057 fails

### Requirement: HRT-058 Time resource inside FixedMain

While FixedMain runs, the Hearth time resource shall hold the fixed clock value.

Source: Bevy v0.20.1 `crates/bevy_time/src/fixed.rs:252`.

#### Scenario: Acceptance

- **GIVEN** a FixedUpdate system that reads the delta of Time
- **WHEN** FixedMain runs
- **THEN** the delta equals the fixed timestep

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the virtual clock in Time
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-058 fails

### Requirement: HRT-059 Time resource after FixedMain

When the fixed main loop ends, the Hearth time resource shall hold the virtual clock value.

Source: Bevy v0.20.1 `crates/bevy_time/src/fixed.rs:257`.

#### Scenario: Acceptance

- **GIVEN** an Update system that reads the delta of Time
- **WHEN** a frame runs FixedMain twice
- **THEN** the delta equals the virtual delta

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the fixed clock in Time
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-059 fails

### Requirement: HRT-060 Virtual delta clamp

If a scaled frame delta exceeds the maximum delta, then the Hearth virtual clock shall advance by the maximum delta.

Source: Bevy v0.20.1 `crates/bevy_time/src/virt.rs:255`, `crates/bevy_time/src/virt.rs:261`.

#### Scenario: Acceptance

- **GIVEN** a maximum delta of 250 ms
- **WHEN** a real delta of 1 s is applied
- **THEN** the virtual clock advances by 250 ms

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that advances by the raw delta
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-060 fails

### Requirement: HRT-061 Default maximum delta

The Hearth virtual clock shall use a default maximum delta of 250 milliseconds.

Source: Bevy v0.20.1 `crates/bevy_time/src/virt.rs:86`.

#### Scenario: Acceptance

- **GIVEN** a new virtual clock
- **WHEN** its maximum delta is read
- **THEN** it equals 250 ms

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses no default clamp
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-061 fails

### Requirement: HRT-062 Paused virtual clock

While the virtual clock is paused, the Hearth virtual clock shall advance by zero on each update.

Source: Bevy v0.20.1 `crates/bevy_time/src/virt.rs:244`.

#### Scenario: Acceptance

- **GIVEN** a paused virtual clock
- **WHEN** a real delta of 16 ms is applied
- **THEN** the virtual delta is zero

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores pause
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-062 fails

### Requirement: HRT-063 Repeating timer

When a repeating timer ticks past its duration, the Hearth timer shall report the number of whole durations elapsed as finishes for that tick and keep the remainder as elapsed time.

Source: Bevy v0.20.1 `crates/bevy_time/src/timer.rs:298`, `crates/bevy_time/src/timer.rs:307`.

#### Scenario: Acceptance

- **GIVEN** a repeating timer of 1 s at 0.5 s elapsed
- **WHEN** a tick of 2.7 s runs
- **THEN** it reports 3 finishes and 0.2 s elapsed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports one finish per tick
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-063 fails

### Requirement: HRT-064 Once timer

When a once timer reaches its duration, the Hearth timer shall report one finish and clamp elapsed time to the duration.

Source: Bevy v0.20.1 `crates/bevy_time/src/timer.rs:312`, `crates/bevy_time/src/timer.rs:311`.

#### Scenario: Acceptance

- **GIVEN** a once timer of 1 s
- **WHEN** a tick of 3 s runs
- **THEN** it reports 1 finish and 1 s elapsed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lets elapsed time exceed the duration
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-064 fails

### Requirement: HRT-065 Finished once timer

When a finished once timer ticks again, the Hearth timer shall report zero finishes for that tick.

Source: Bevy v0.20.1 `crates/bevy_time/src/timer.rs:289`, `crates/bevy_time/src/timer.rs:290`.

#### Scenario: Acceptance

- **GIVEN** a finished once timer
- **WHEN** another tick runs
- **THEN** it reports zero finishes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports a finish on every later tick
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-065 fails

### Requirement: HRT-066 Paused timer

While a timer is paused, the Hearth timer shall report zero finishes on each tick.

Source: Bevy v0.20.1 `crates/bevy_time/src/timer.rs:281`, `crates/bevy_time/src/timer.rs:282`.

#### Scenario: Acceptance

- **GIVEN** a paused repeating timer of 1 s
- **WHEN** a tick of 5 s runs
- **THEN** it reports zero finishes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that counts time while paused
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRT-066 fails
