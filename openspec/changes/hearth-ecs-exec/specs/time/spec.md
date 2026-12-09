# Hearth time

## ADDED Requirements

### Requirement: HEB-235 Clock advance

When a clock advances by a duration, the Hearth clock shall set its delta to that duration and add the duration to its elapsed time.

Source: Bevy v0.20.1 `crates/bevy_time/src/time.rs:223`, `crates/bevy_time/src/time.rs:192`.

#### Scenario: Acceptance

- **GIVEN** a new clock with zero elapsed time
- **WHEN** it advances by 250 milliseconds twice
- **THEN** delta is 250 milliseconds and elapsed is 500 milliseconds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-235
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-235 fails

### Requirement: HEB-236 Clock advance backwards

If a clock is advanced to a time earlier than its elapsed time, then the Hearth clock shall reject the advance.

Source: Bevy v0.20.1 `crates/bevy_time/src/time.rs:244`.

#### Scenario: Acceptance

- **GIVEN** a clock with elapsed time 2 seconds
- **WHEN** it is advanced to 1 second
- **THEN** the advance is rejected and elapsed stays 2 seconds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-236
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-236 fails

### Requirement: HEB-237 Wrapped elapsed time

The Hearth clock shall report its wrapped elapsed time as the elapsed time modulo the wrap period, with a default wrap period of 3600 seconds.

Source: Bevy v0.20.1 `crates/bevy_time/src/time.rs:256`, `crates/bevy_time/src/time.rs:319`.

#### Scenario: Acceptance

- **GIVEN** a clock with the default wrap period and elapsed time 3605 seconds
- **WHEN** the wrapped elapsed time is read
- **THEN** it is 5 seconds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-237
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-237 fails

### Requirement: HEB-238 Real clock updates

When the real clock updates with an instant, the Hearth real clock shall set its delta to the time since the previous update, with a zero delta on the first update after startup.

Source: Bevy v0.20.1 `crates/bevy_time/src/real.rs:45`, `crates/bevy_time/src/real.rs:99`.

#### Scenario: Acceptance

- **GIVEN** a real clock started at instant T0
- **WHEN** it updates at T0 plus 1 second and then at T0 plus 3 seconds
- **THEN** the deltas are 0 then 2 seconds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-238
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-238 fails

### Requirement: HEB-239 Virtual clock speed

While the virtual clock is not paused, the Hearth virtual clock shall advance by the real delta multiplied by its relative speed, clamped to its maximum delta.

Source: Bevy v0.20.1 `crates/bevy_time/src/virt.rs:192`, `crates/bevy_time/src/virt.rs:284`.

#### Scenario: Acceptance

- **GIVEN** a virtual clock with relative speed 2 and maximum delta 250 milliseconds
- **WHEN** the real clock advances by 100 milliseconds and then by 200 milliseconds
- **THEN** the virtual deltas are 200 and 250 milliseconds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-239
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-239 fails

### Requirement: HEB-240 Virtual clock effective speed

The Hearth virtual clock shall report as its effective speed the ratio of its last delta to the real delta, which is zero for an update in which the clock was paused.

Source: Bevy v0.20.1 `crates/bevy_time/src/virt.rs:167`.

#### Scenario: Acceptance

- **GIVEN** a virtual clock with relative speed 2 whose scaled delta was clamped from 400 to 250 milliseconds
- **WHEN** the effective speed is read
- **THEN** it is 1.25

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-240
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-240 fails

### Requirement: HEB-241 Virtual clock pause state

When the virtual clock is paused, unpaused or toggled, the Hearth virtual clock shall report the new pause state from is_paused and the state of the previous update from was_paused.

Source: Bevy v0.20.1 `crates/bevy_time/src/virt.rs:213`, `crates/bevy_time/src/virt.rs:237`.

#### Scenario: Acceptance

- **GIVEN** a running virtual clock
- **WHEN** it is toggled and updated, then toggled again
- **THEN** is_paused reads true then false and was_paused follows one update behind

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-241
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-241 fails

### Requirement: HEB-242 Zero fixed timestep

If a fixed timestep of zero is set, then the Hearth fixed clock shall reject the timestep.

Source: Bevy v0.20.1 `crates/bevy_time/src/fixed.rs:128`.

#### Scenario: Acceptance

- **GIVEN** a fixed clock
- **WHEN** its timestep is set to zero
- **THEN** the call is rejected and the timestep is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-242
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-242 fails

### Requirement: HEB-243 Fixed overstep fraction

The Hearth fixed clock shall report its overstep fraction as the accumulated overstep divided by the timestep.

Source: Bevy v0.20.1 `crates/bevy_time/src/fixed.rs:205`.

#### Scenario: Acceptance

- **GIVEN** a fixed clock with timestep 20 milliseconds and overstep 5 milliseconds
- **WHEN** the overstep fraction is read
- **THEN** it is 0.25

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-243
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-243 fails

### Requirement: HEB-244 Discard fixed overstep

When overstep is discarded from the fixed clock, the Hearth fixed clock shall reduce the overstep by the discarded amount and not below zero.

Source: Bevy v0.20.1 `crates/bevy_time/src/fixed.rs:197`.

#### Scenario: Acceptance

- **GIVEN** a fixed clock with overstep 5 milliseconds
- **WHEN** 8 milliseconds are discarded
- **THEN** the overstep is zero

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-244
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-244 fails

### Requirement: HEB-245 Stopwatch

While a stopwatch is not paused, the Hearth stopwatch shall add each ticked duration to its elapsed time.

Source: Bevy v0.20.1 `crates/bevy_time/src/stopwatch.rs:34`, `crates/bevy_time/src/stopwatch.rs:134`.

#### Scenario: Acceptance

- **GIVEN** a stopwatch ticked by 1 second, then paused and ticked by 1 second, then reset
- **WHEN** elapsed is read after each step
- **THEN** elapsed reads 1, 1 and 0 seconds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-245
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-245 fails

### Requirement: HEB-246 Timer progress queries

The Hearth timer shall report its fraction as elapsed divided by duration and its remaining time as duration minus elapsed.

Source: Bevy v0.20.1 `crates/bevy_time/src/timer.rs:410`, `crates/bevy_time/src/timer.rs:461`.

#### Scenario: Acceptance

- **GIVEN** a timer of 4 seconds with 1 second elapsed
- **WHEN** fraction, fraction_remaining and remaining are read
- **THEN** they are 0.25, 0.75 and 3 seconds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-246
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-246 fails

### Requirement: HEB-247 Timer finish and reset

When a timer is finished, almost finished or reset, the Hearth timer shall set its elapsed time to the duration, to the duration minus 1 nanosecond, or to zero.

Source: Bevy v0.20.1 `crates/bevy_time/src/timer.rs:204`, `crates/bevy_time/src/timer.rs:225`.

#### Scenario: Acceptance

- **GIVEN** a timer of 1.5 seconds
- **WHEN** almost_finish is called and the timer ticks by 1 nanosecond
- **THEN** the timer reports just finished

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-247
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-247 fails

### Requirement: HEB-248 Timer run conditions

When a time-based run condition is evaluated, the Hearth time conditions shall return true on the updates where its internal timer finishes, ticking the timer by virtual time or by real time for the real variants.

Source: Bevy v0.20.1 `crates/bevy_time/src/common_conditions.rs:36`, `crates/bevy_time/src/common_conditions.rs:106`.

#### Scenario: Acceptance

- **GIVEN** a system with on_timer of 1 second and virtual updates of 0.4 seconds
- **WHEN** the app updates five times
- **THEN** the system runs in the third and the fifth update and in no other update

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-248
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-248 fails

### Requirement: HEB-249 Paused condition

While the virtual clock is paused, the Hearth paused condition shall return true.

Source: Bevy v0.20.1 `crates/bevy_time/src/common_conditions.rs:234`.

#### Scenario: Acceptance

- **GIVEN** a paused virtual clock
- **WHEN** the paused condition is evaluated
- **THEN** it returns true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-249
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-249 fails

### Requirement: HEB-250 Paused condition while running

While the virtual clock is not paused, the Hearth paused condition shall return false.

Source: Bevy v0.20.1 `crates/bevy_time/src/common_conditions.rs:234`.

#### Scenario: Acceptance

- **GIVEN** a running virtual clock
- **WHEN** the paused condition is evaluated
- **THEN** it returns false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-250
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-250 fails

### Requirement: HEB-251 Manual time update strategies

Where the time update strategy is manual duration or fixed timesteps, the Hearth time plugin shall advance the real clock by the given duration, or by the fixed timestep times the given count, on each update.

Source: Bevy v0.20.1 `crates/bevy_time/src/lib.rs:113`, `crates/bevy_time/src/lib.rs:152`.

#### Scenario: Acceptance

- **GIVEN** the strategy FixedTimesteps(3) with a fixed timestep of 15625 microseconds
- **WHEN** the app updates once
- **THEN** FixedMain runs exactly 3 times

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-251
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-251 fails

### Requirement: HEB-252 Automatic time source

Where the time update strategy is automatic, the Hearth time plugin shall advance the real clock to the latest instant received from the time channel, or to the host monotonic clock in the absence of a received instant.

Source: Bevy v0.20.1 `crates/bevy_time/src/lib.rs:134`, `crates/bevy_time/src/lib.rs:143`.

#### Scenario: Acceptance

- **GIVEN** an automatic strategy and one instant sent through the time channel
- **WHEN** the app updates
- **THEN** the real clock last update equals the sent instant

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-252
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-252 fails

### Requirement: HEB-253 Delayed commands

When the elapsed time of the default clock reaches the submit time of a delayed command queue, the Hearth delayed command system shall append the queued commands to the world commands and despawn the queue entity.

Source: Bevy v0.20.1 `crates/bevy_time/src/delayed_commands.rs:146`, `crates/bevy_time/src/delayed_commands.rs:15`.

#### Scenario: Acceptance

- **GIVEN** a command that spawns an entity, delayed by 1 second
- **WHEN** the clock passes 0.5 and then 1.0 seconds
- **THEN** the entity exists only after the second update

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-253
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-253 fails
