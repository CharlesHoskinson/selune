# Hearth time

## ADDED Requirements

### Requirement: HEB-235 Clock advance

When a clock advances by a duration, the Hearth clock shall set its delta to that duration and add the duration to its elapsed time.

Source: Bevy v0.20.1 `crates/bevy_time/src/time.rs:224`, `crates/bevy_time/src/time.rs:227`.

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

The Hearth clock shall set its wrapped elapsed time on each advance to the elapsed time modulo the wrap period current at that advance, with a default wrap period of 3600 seconds.

Source: Bevy v0.20.1 `crates/bevy_time/src/time.rs:230`, `crates/bevy_time/src/time.rs:207`, `crates/bevy_time/src/time.rs:391`.

#### Scenario: Acceptance

- **GIVEN** a clock with the default wrap period and elapsed time 3605 seconds
- **WHEN** the wrapped elapsed time is read
- **THEN** it is 5 seconds

#### Scenario: Wrap period change takes effect on next advance

- **GIVEN** a clock with elapsed time 5 seconds and wrapped elapsed time 5 seconds
- **WHEN** its wrap period is set to 2 seconds and then it advances by 0 seconds
- **THEN** the wrapped elapsed time reads 5 seconds before the advance and 1 second after it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-237
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-237 fails

### Requirement: HEB-238 Real clock updates

When the real clock updates with an instant, the Hearth real clock shall set its delta to the time since the previous update, with a zero delta on the first update after startup.

Source: Bevy v0.20.1 `crates/bevy_time/src/real.rs:106`, `crates/bevy_time/src/real.rs:100`.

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

Source: Bevy v0.20.1 `crates/bevy_time/src/virt.rs:249`, `crates/bevy_time/src/virt.rs:255`, `crates/bevy_time/src/virt.rs:286`.

#### Scenario: Acceptance

- **GIVEN** a virtual clock with relative speed 2 and maximum delta 250 milliseconds
- **WHEN** the real clock advances by 100 milliseconds and then by 200 milliseconds
- **THEN** the virtual deltas are 200 and 250 milliseconds

#### Scenario: Paused clock

- **GIVEN** a paused virtual clock with relative speed 2
- **WHEN** the real clock advances by 100 milliseconds
- **THEN** the virtual delta is zero

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-239
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-239 fails

### Requirement: HEB-240 Virtual clock effective speed

The Hearth virtual clock shall report as its effective speed zero for an update in which it was paused, the maximum delta divided by the real delta for an update whose scaled delta exceeded the maximum delta, and its relative speed for any other update.

Source: Bevy v0.20.1 `crates/bevy_time/src/virt.rs:255`, `crates/bevy_time/src/virt.rs:261`, `crates/bevy_time/src/virt.rs:263`.

#### Scenario: Acceptance

- **GIVEN** a virtual clock with relative speed 2 whose scaled delta was clamped from 400 to 250 milliseconds
- **WHEN** the effective speed is read
- **THEN** it is 1.25

#### Scenario: Unclamped update

- **GIVEN** a virtual clock with relative speed 2 and maximum delta 250 milliseconds
- **WHEN** the real clock advances by 0 milliseconds
- **THEN** the effective speed is 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-240
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-240 fails

### Requirement: HEB-241 Virtual clock pause state

When the virtual clock is paused, unpaused or toggled, the Hearth virtual clock shall report the new pause state from is_paused at once and report from was_paused whether the clock was paused during its last update, false before any update.

Source: Bevy v0.20.1 `crates/bevy_time/src/virt.rs:238`, `crates/bevy_time/src/virt.rs:244`, `crates/bevy_time/src/virt.rs:214`.

Deviation from Bevy v0.20.1: Bevy's was_paused returns effective_speed == 0.0, so an unpaused clock with relative speed 0 reads as paused, contradicting its documentation "Returns true if the clock was paused at the start of this update"; Hearth reports the pause flag seen by the last update, citing `crates/bevy_time/src/virt.rs:235`.

#### Scenario: Acceptance

- **GIVEN** a running virtual clock with relative speed 1 that has updated once
- **WHEN** it is toggled, updated by 100 milliseconds of real time, toggled again and updated again
- **THEN** is_paused reads true, true, false, false and was_paused reads false, true, true, false after each step

#### Scenario: Zero relative speed

- **GIVEN** an unpaused virtual clock with relative speed 0
- **WHEN** it updates by 100 milliseconds of real time
- **THEN** is_paused is false, was_paused is false and the effective speed is 0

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

While a stopwatch is not paused, the Hearth stopwatch shall add each ticked duration to its elapsed time, saturating at the maximum duration.

Source: Bevy v0.20.1 `crates/bevy_time/src/stopwatch.rs:136`, `crates/bevy_time/src/stopwatch.rs:208`.

#### Scenario: Acceptance

- **GIVEN** a stopwatch ticked by 1 second, then paused and ticked by 1 second, then reset
- **WHEN** elapsed is read after each step
- **THEN** elapsed reads 1, 1 and 0 seconds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-245
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-245 fails

### Requirement: HEB-246 Timer progress queries

The Hearth timer shall report its fraction as elapsed divided by duration, or 1 for a zero duration, its fraction remaining as 1 minus the fraction, and its remaining time as duration minus elapsed saturating at zero.

Source: Bevy v0.20.1 `crates/bevy_time/src/timer.rs:414`, `crates/bevy_time/src/timer.rs:412`, `crates/bevy_time/src/timer.rs:430`, `crates/bevy_time/src/timer.rs:462`.

Deviation from Bevy v0.20.1: Bevy computes remaining as an unchecked Duration subtraction, which panics when elapsed exceeds duration after set_duration or set_elapsed (and so does finish, which calls it); Hearth saturates at zero, citing `crates/bevy_time/src/timer.rs:462`, `crates/bevy_time/src/timer.rs:191`.

#### Scenario: Acceptance

- **GIVEN** a timer of 4 seconds with 1 second elapsed
- **WHEN** fraction, fraction_remaining and remaining are read
- **THEN** they are 0.25, 0.75 and 3 seconds

#### Scenario: Zero duration

- **GIVEN** a timer of zero duration
- **WHEN** fraction and fraction_remaining are read
- **THEN** they are 1 and 0

#### Scenario: Duration shortened below elapsed

- **GIVEN** a once timer of 4 seconds with 3 seconds elapsed whose duration is then set to 2 seconds
- **WHEN** remaining is read
- **THEN** it is zero

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-246
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-246 fails

### Requirement: HEB-247 Timer finish and reset

When a timer is finished, almost finished or reset, the Hearth timer shall tick itself by its remaining time, tick an unfinished timer by its remaining time minus 1 nanosecond saturating at zero and leave a finished one unchanged, or set its elapsed time to zero and clear its finished state and finish count, respectively.

Source: Bevy v0.20.1 `crates/bevy_time/src/timer.rs:205`, `crates/bevy_time/src/timer.rs:226`, `crates/bevy_time/src/timer.rs:394`.

Deviation from Bevy v0.20.1: Bevy's almost_finish always ticks, so on a finished repeating timer it moves elapsed and clears the finished state (tick at `crates/bevy_time/src/timer.rs:283`, `crates/bevy_time/src/timer.rs:295`), contradicting its documentation "If the timer is already finished, this does nothing" at `crates/bevy_time/src/timer.rs:213`; Hearth does nothing for a finished timer.

#### Scenario: Acceptance

- **GIVEN** a repeating timer of 10 seconds
- **WHEN** almost_finish is called and then the timer ticks by 1 nanosecond
- **THEN** after almost_finish it is not finished with 1 nanosecond remaining and 0 finishes this tick, and after the tick it is finished with 1 finish this tick

#### Scenario: Finish on a paused timer

- **GIVEN** a paused once timer of 1 second with zero elapsed
- **WHEN** finish is called
- **THEN** elapsed stays zero and the timer is not finished

#### Scenario: Almost finish on a finished repeating timer

- **GIVEN** a repeating timer of 1 second ticked by 1.5 seconds, so it is finished with 0.5 seconds elapsed
- **WHEN** almost_finish is called
- **THEN** the timer is still finished and elapsed is still 0.5 seconds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-247
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-247 fails

### Requirement: HEB-248 Timer run conditions

When a time-based run condition is evaluated, the Hearth time conditions shall tick their timer by the default clock delta, or the real clock delta for real variants, returning true for on_timer on each evaluation whose tick finishes its repeating timer at least once, for once_after_delay only on the evaluation whose tick finishes its once timer, and for repeating_after_delay on every evaluation from the one that finishes the delay onward.

Source: Bevy v0.20.1 `crates/bevy_time/src/common_conditions.rs:39`, `crates/bevy_time/src/common_conditions.rs:40`, `crates/bevy_time/src/common_conditions.rs:110`, `crates/bevy_time/src/common_conditions.rs:170`, `crates/bevy_time/src/common_conditions.rs:79`.

#### Scenario: Acceptance

- **GIVEN** a system with on_timer of 1 second and a default clock delta of 0.4 seconds in every update
- **WHEN** the app updates five times
- **THEN** the system runs in the third and the fifth update and in no other update

#### Scenario: Repeating after delay

- **GIVEN** a system with repeating_after_delay of 1 second and a default clock delta of 0.4 seconds in every update
- **WHEN** the app updates five times
- **THEN** the system runs in the third, fourth and fifth update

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

Where the time update strategy is manual instant, manual duration or fixed timesteps, the Hearth time plugin shall update the real clock to the given instant, to its last update instant plus the given duration, or to its last update instant plus the fixed timestep times the given count, with a zero delta on the first update.

Source: Bevy v0.20.1 `crates/bevy_time/src/lib.rs:185`, `crates/bevy_time/src/lib.rs:186`, `crates/bevy_time/src/lib.rs:188`, `crates/bevy_time/src/real.rs:100`.

Known Bevy quirk: the FixedTimesteps documentation says each App::update runs the fixed loop exactly n times, but the first update only records the instant and runs it 0 times, as the Bevy test pins for ManualDuration at `crates/bevy_time/src/lib.rs:270`, `crates/bevy_time/src/lib.rs:127`.

#### Scenario: Acceptance

- **GIVEN** the strategy FixedTimesteps(3) with a fixed timestep of 15625 microseconds
- **WHEN** the app updates twice
- **THEN** FixedMain runs 0 times in the first update and exactly 3 times in the second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-251
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-251 fails

### Requirement: HEB-252 Automatic time source

Where the time update strategy is automatic, the Hearth time plugin shall update the real clock with the next queued instant from the time channel, which exists only with the std feature, falling back to the current host monotonic instant for an empty or absent channel.

Source: Bevy v0.20.1 `crates/bevy_time/src/lib.rs:180`, `crates/bevy_time/src/lib.rs:163`, `crates/bevy_time/src/lib.rs:183`.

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

Source: Bevy v0.20.1 `crates/bevy_time/src/delayed_commands.rs:153`, `crates/bevy_time/src/delayed_commands.rs:55`, `crates/bevy_time/src/lib.rs:88`.

Known Bevy quirk: the documentation says a queue runs when elapsed exceeds submit_at, but the check is inclusive (submit_at <= elapsed), so a zero delay runs at the next PreUpdate check, `crates/bevy_time/src/delayed_commands.rs:144`, `crates/bevy_time/src/delayed_commands.rs:153`.

#### Scenario: Acceptance

- **GIVEN** a startup system that spawns one entity at once and delays spawns by 0.1, 0.5 and 1.0 seconds, the last one three times, under ManualDuration of 0.2 seconds
- **WHEN** the app updates six times
- **THEN** the entity counts after each update are 1, 2, 2, 3, 3 and 6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that breaks HEB-253
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HEB-253 fails
