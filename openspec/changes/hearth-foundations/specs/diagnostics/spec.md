# Hearth diagnostics (bevy_diagnostic)

## ADDED Requirements

### Requirement: HFD-158 Diagnostic paths

The Hearth diagnostic path shall store its text with a precomputed 64-bit FNV-1a hash, join and split components on slashes, compare equal on matching hash and text, accept any text in the const constructor, and in debug builds alone reject from the runtime and component constructors an empty path, a leading or trailing slash or an empty component.

#### Scenario: Acceptance

- **GIVEN** the components "frame", "time"
- **WHEN** from_components is called and as_str and components are read
- **THEN** the path is "frame/time" and the components are "frame" and "time"

#### Scenario: Validation is debug only

- **GIVEN** the text "/bad"
- **WHEN** const_new and new are called in a debug build and in a release build
- **THEN** const_new returns the path "/bad" in both builds, new fails its debug assertion in the debug build and returns "/bad" in the release build

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that joins components with a dot
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-158 fails

Source: Bevy v0.20.1 `crates/bevy_diagnostic/src/diagnostic.rs:22`, `crates/bevy_diagnostic/src/diagnostic.rs:31`, `crates/bevy_diagnostic/src/diagnostic.rs:39`, `crates/bevy_diagnostic/src/diagnostic.rs:63`, `crates/bevy_diagnostic/src/diagnostic.rs:77`, `crates/bevy_diagnostic/src/diagnostic.rs:82`, `crates/bevy_diagnostic/src/diagnostic.rs:95`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-159 Diagnostic history and averages

When a measurement is added, the Hearth diagnostic shall append it to a history capped at the maximum length, 120 by default, or at one entry for a maximum of 1 or less, keep the sum of the finite values in the history for a maximum above 1 and of the single non-NaN value otherwise, average that sum over the history length, NaN entries included, and update the exponential moving average with alpha equal to the elapsed seconds over the smoothing factor, 2 over 21 by default, clamped to 0 to 1 and taken as 1 for a smoothing factor of 0, seeded by a non-NaN value added to an empty history and left unchanged by NaN, all reset by clearing.

#### Scenario: Acceptance

- **GIVEN** a diagnostic with the default smoothing factor 2 over 21 and measurements of 5 at 1 second intervals
- **WHEN** ten measurements are added and then a NaN measurement one second later
- **THEN** after ten, average and smoothed are 5 and history_len is 10; after the NaN, history_len is 11, value is NaN, average is 50/11 (about 4.545) and smoothed is still 5

#### Scenario: Infinity eviction and zero smoothing

- **GIVEN** a diagnostic with maximum history 2, and a second diagnostic with smoothing factor 0
- **WHEN** infinity, 1 and 3 are added to the first one second apart, and 5 and then 7 are added to the second at the same instant
- **THEN** the first has history 1 and 3 and average 2, and the second has smoothed value 7

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that adds NaN values to the sum
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-159 fails

Source: Bevy v0.20.1 `crates/bevy_diagnostic/src/diagnostic.rs:115`, `crates/bevy_diagnostic/src/diagnostic.rs:140`, `crates/bevy_diagnostic/src/diagnostic.rs:175`, `crates/bevy_diagnostic/src/diagnostic.rs:190`, `crates/bevy_diagnostic/src/diagnostic.rs:220`, `crates/bevy_diagnostic/src/diagnostic.rs:243`, `crates/bevy_diagnostic/src/diagnostic.rs:256`, `crates/bevy_diagnostic/src/diagnostic.rs:270`, `crates/bevy_diagnostic/src/diagnostic.rs:296`, `crates/bevy_diagnostic/src/lib.rs:51`, `crates/bevy_diagnostic/src/diagnostic.rs:218`.

Deviation from Bevy v0.20.1: eviction subtracts only finite values and a smoothing factor of 0 gives alpha 1, because Bevy adds only finite values but subtracts every non-NaN evicted value, so an evicted infinity leaves the average at minus infinity (diagnostic.rs:154), and computes 0/0 = NaN for zero elapsed time with factor 0, so the smoothed value becomes NaN for good although its doc says a factor of 0.0 disables smoothing, citing crates/bevy_diagnostic/src/diagnostic.rs:145.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-160 Diagnostics store and registration

The Hearth diagnostics store shall hold one diagnostic per path with replacing add, lookup, iteration and the latest measurement of enabled diagnostics, be created by the diagnostics plugin or by app registration, and through the diagnostics system parameter evaluate the value closure for registered enabled diagnostics alone, buffering the measurement until the deferred apply point with the last one per path winning, where the buffer is applied to paths still in the store and dropped in the absence of a store.

#### Scenario: Acceptance

- **GIVEN** a store with an enabled fps diagnostic and a disabled one
- **WHEN** measurements 1 and then 2 are added for fps, and one each for the disabled diagnostic and an unregistered path, through the system parameter in one system run
- **THEN** only fps records a value, that value is 2, and the value closure is not called for the others

#### Scenario: Clear history through the store

- **GIVEN** a diagnostic with maximum history 5 fetched mutably
- **WHEN** five measurements of 20 one second apart are added and clear_history is called, three times over
- **THEN** each time average and smoothed are 20 within 0.1 before the clear and the history is empty after it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that records measurements for disabled diagnostics
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-160 fails

Source: Bevy v0.20.1 `crates/bevy_diagnostic/src/diagnostic.rs:305`, `crates/bevy_diagnostic/src/diagnostic.rs:313`, `crates/bevy_diagnostic/src/diagnostic.rs:318`, `crates/bevy_diagnostic/src/diagnostic.rs:323`, `crates/bevy_diagnostic/src/diagnostic.rs:328`, `crates/bevy_diagnostic/src/diagnostic.rs:336`, `crates/bevy_diagnostic/src/diagnostic.rs:357`, `crates/bevy_diagnostic/src/diagnostic.rs:378`, `crates/bevy_diagnostic/src/diagnostic.rs:404`, `crates/bevy_diagnostic/src/lib.rs:39`, `crates/bevy_diagnostic/src/diagnostic.rs:384`, `crates/bevy_diagnostic/src/diagnostic.rs:433`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-161 Frame count

The Hearth frame count plugin shall initialise the frame count resource at 0 and increase it by one with 32-bit wrapping in the Last schedule of every update, so that it reads 0 during the first update and 1 after it, and where serialization is enabled serialize and deserialize the count as a plain unsigned 32-bit number.

#### Scenario: Acceptance

- **GIVEN** the frame count plugin, and separately the frame count at 4294967295
- **WHEN** one update runs in each case
- **THEN** the frame count is 1 in the first case and 0 in the second

#### Scenario: Plain number serialization

- **GIVEN** the frame count 100 with serialization enabled
- **WHEN** it is serialized and deserialized
- **THEN** the serialized form is the unsigned 32-bit number 100 and it deserializes back to 100

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stops at the largest value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-161 fails

Source: Bevy v0.20.1 `crates/bevy_diagnostic/src/frame_count.rs:21`, `crates/bevy_diagnostic/src/frame_count.rs:27`, `crates/bevy_diagnostic/src/frame_count.rs:37`, `crates/bevy_diagnostic/src/frame_count.rs:43`, `crates/bevy_diagnostic/src/frame_count.rs:50`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-162 Frame time diagnostics

The Hearth frame time diagnostics plugin shall register frame_time in ms and fps with the configured history length, 120 by default, and smoothing factor, 2 over the history length plus 1 by default, and frame_count with history and smoothing 0, and every update record the frame count plus, for a non-zero real-time delta, the frame time in milliseconds and fps as the reciprocal of the delta in seconds.

#### Scenario: Acceptance

- **GIVEN** a real-time clock with a delta of 16 milliseconds
- **WHEN** one update runs
- **THEN** frame_time is 16 ms, fps is 62.5 and frame_count holds the current frame count

#### Scenario: Zero delta

- **GIVEN** a real-time clock with a delta of 0
- **WHEN** one update runs
- **THEN** only frame_count records a measurement

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that records frame time in seconds
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-162 fails

Source: Bevy v0.20.1 `crates/bevy_diagnostic/src/frame_time_diagnostics_plugin.rs:14`, `crates/bevy_diagnostic/src/frame_time_diagnostics_plugin.rs:30`, `crates/bevy_diagnostic/src/frame_time_diagnostics_plugin.rs:38`, `crates/bevy_diagnostic/src/frame_time_diagnostics_plugin.rs:64`, `crates/bevy_diagnostic/src/frame_time_diagnostics_plugin.rs:67`, `crates/bevy_diagnostic/src/frame_time_diagnostics_plugin.rs:70`, `crates/bevy_diagnostic/src/frame_time_diagnostics_plugin.rs:73`, `crates/bevy_diagnostic/src/frame_time_diagnostics_plugin.rs:81`.

Bridge ops: raf_request (frame timestamp) on wasm-gc; native uses the host monotonic clock.

### Requirement: HFD-163 Entity count diagnostics

The Hearth entity count diagnostics plugin shall register the entity_count diagnostic with the configured history length, 120 by default, and in every update record the number of currently spawned entities, including entities with no components.

#### Scenario: Acceptance

- **GIVEN** a world with 3 spawned entities, one of them with no components
- **WHEN** one update runs
- **THEN** the entity count diagnostic value is 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that counts only entities with components
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-163 fails

Source: Bevy v0.20.1 `crates/bevy_diagnostic/src/entity_count_diagnostics_plugin.rs:13`, `crates/bevy_diagnostic/src/entity_count_diagnostics_plugin.rs:26`, `crates/bevy_diagnostic/src/entity_count_diagnostics_plugin.rs:31`, `crates/bevy_diagnostic/src/entity_count_diagnostics_plugin.rs:42`, `crates/bevy_diagnostic/src/entity_count_diagnostics_plugin.rs:45`, `crates/bevy_ecs/src/entity/mod.rs:1096`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-164 Logging diagnostics

When its repeating real-time timer finishes in PostUpdate, every 1 second by default and at most one logging pass per update, the Hearth diagnostics logger shall visit every enabled diagnostic, or only the enabled diagnostics named in the filter for a set filter, and log at info level with target bevy_diagnostic the smoothed value and suffix, plus the average for a maximum history above 1, of each visited diagnostic that has a history, or in debug mode log at debug level with the default module target the pretty debug form of every visited diagnostic, with or without history, with the timer duration, whose change resets the elapsed time, and the filter adjustable at run time through its state.

#### Scenario: Acceptance

- **GIVEN** the logger with a filter holding only fps and two enabled diagnostics with measurements
- **WHEN** four updates with a real-time delta of 0.5 seconds run
- **THEN** two logging passes occur and each writes one info line naming only fps

#### Scenario: Filter edits

- **GIVEN** a logger with no filter
- **WHEN** add_filter(fps) is called twice and remove_filter(fps) is called twice
- **THEN** the calls return true, false, true and false

#### Scenario: Debug mode without history

- **GIVEN** the logger in debug mode with no filter and one enabled diagnostic with no measurements
- **WHEN** one logging pass occurs
- **THEN** one debug line with the debug form of that diagnostic is written and no info line is written

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that logs every diagnostic despite the filter
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-164 fails

Source: Bevy v0.20.1 `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:17`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:31`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:38`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:45`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:55`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:64`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:73`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:80`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:85`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:90`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:117`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:124`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:146`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:188`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:198`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:203`.

Bridge ops: none in ABI v3 for the wasm-gc console sink: console logging is a bridge gap (design.md).

### Requirement: HFD-165 System information diagnostics

The Hearth system information plugin shall register on MoonBit native for Linux, Windows and macOS the CPU and memory usage diagnostics for system and process, in percent except process memory in GiB, refresh them on the first poll and then at most once per host minimum CPU refresh interval with process CPU divided by the CPU count and both process values 0 for a process that is not found, with the system information resource filled at diagnostics plugin build time, and on wasm-gc, as Bevy does on unsupported targets, register no diagnostics, log one platform not supported warning and fill that resource with Unknown.

#### Scenario: Acceptance

- **GIVEN** the diagnostics plugin and the system information plugin on MoonBit native and on wasm-gc
- **WHEN** one second of updates runs
- **THEN** native records the four paths with the three percent values between 0 and 100 and process/mem_usage as a non-negative GiB value, and wasm-gc records none, logs one warning and reports Unknown for every system information field

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports zero usage on wasm-gc
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-165 fails

Source: Bevy v0.20.1 `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:23`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:32`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:34`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:36`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:38`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:48`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:106`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:146`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:213`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:229`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:297`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:301`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:200`, `crates/bevy_diagnostic/src/lib.rs:46`.

Bridge ops: none: native uses a host extern for process and memory statistics; wasm-gc needs only the console sink gap.
