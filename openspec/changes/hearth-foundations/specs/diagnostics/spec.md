# Hearth diagnostics (bevy_diagnostic)

## ADDED Requirements

### Requirement: HFD-158 Diagnostic paths

The Hearth diagnostic path shall join components with slashes, compare by text with a precomputed FNV-1a hash, and in debug builds reject a path that is empty, starts or ends with a slash or has an empty component.

#### Scenario: Acceptance

- **GIVEN** the components "frame", "time"
- **WHEN** from_components is called and components is read
- **THEN** the path is "frame/time" and the components are "frame" and "time"

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that joins components with a dot
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-158 fails

Source: Bevy v0.20.1 `crates/bevy_diagnostic/src/diagnostic.rs:22`, `crates/bevy_diagnostic/src/diagnostic.rs:31`, `crates/bevy_diagnostic/src/diagnostic.rs:39`, `crates/bevy_diagnostic/src/diagnostic.rs:63`, `crates/bevy_diagnostic/src/diagnostic.rs:77`, `crates/bevy_diagnostic/src/diagnostic.rs:82`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-159 Diagnostic history and averages

When a measurement is added, the Hearth diagnostic shall append it to a history capped at the maximum length of 120 by default, keep a running sum of finite values for the average, update the exponential moving average with alpha equal to the elapsed seconds over the smoothing factor clamped to 1, and skip NaN values in both.

#### Scenario: Acceptance

- **GIVEN** a diagnostic with smoothing factor 2 over 21 and measurements of 5 at 1 second intervals
- **WHEN** ten measurements are added
- **THEN** average and smoothed are 5 within 0.1, history_len is 10, and a NaN measurement leaves average unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that adds NaN values to the sum
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-159 fails

Source: Bevy v0.20.1 `crates/bevy_diagnostic/src/diagnostic.rs:115`, `crates/bevy_diagnostic/src/diagnostic.rs:125`, `crates/bevy_diagnostic/src/diagnostic.rs:140`, `crates/bevy_diagnostic/src/diagnostic.rs:175`, `crates/bevy_diagnostic/src/diagnostic.rs:190`, `crates/bevy_diagnostic/src/diagnostic.rs:204`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-160 Diagnostics store and registration

The Hearth diagnostics store shall hold diagnostics by path, add, get and iterate them, return the latest measurement, register a diagnostic from an app, and record a measurement given through the diagnostics system parameter for existing enabled diagnostics alone, computing the value lazily.

#### Scenario: Acceptance

- **GIVEN** a store with an enabled fps diagnostic and a disabled one
- **WHEN** measurements are added through the system parameter for both and for an unregistered path
- **THEN** only the enabled diagnostic records a value and the value closure is not called for the others

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that records measurements for disabled diagnostics
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-160 fails

Source: Bevy v0.20.1 `crates/bevy_diagnostic/src/diagnostic.rs:305`, `crates/bevy_diagnostic/src/diagnostic.rs:313`, `crates/bevy_diagnostic/src/diagnostic.rs:318`, `crates/bevy_diagnostic/src/diagnostic.rs:323`, `crates/bevy_diagnostic/src/diagnostic.rs:328`, `crates/bevy_diagnostic/src/diagnostic.rs:336`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-161 Frame count

The Hearth frame count plugin shall increase the frame count resource by one with 32-bit wrapping at the end of every update and serialize the count as a plain number.

#### Scenario: Acceptance

- **GIVEN** the frame count at 4294967295
- **WHEN** one update runs
- **THEN** the frame count is 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stops at the largest value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-161 fails

Source: Bevy v0.20.1 `crates/bevy_diagnostic/src/frame_count.rs:21`, `crates/bevy_diagnostic/src/frame_count.rs:25`, `crates/bevy_diagnostic/src/frame_count.rs:37`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-162 Frame time diagnostics

The Hearth frame time diagnostics plugin shall record per update the frame time in milliseconds, the frames per second as the reciprocal of the delta, and the frame count, under the paths frame time, fps and frame count with the configured history length and smoothing factor.

#### Scenario: Acceptance

- **GIVEN** a virtual clock with a delta of 16 milliseconds
- **WHEN** one update runs
- **THEN** frame time is 16 ms and fps is 62.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that records frame time in seconds
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-162 fails

Source: Bevy v0.20.1 `crates/bevy_diagnostic/src/frame_time_diagnostics_plugin.rs:14`, `crates/bevy_diagnostic/src/frame_time_diagnostics_plugin.rs:30`, `crates/bevy_diagnostic/src/frame_time_diagnostics_plugin.rs:64`, `crates/bevy_diagnostic/src/frame_time_diagnostics_plugin.rs:67`, `crates/bevy_diagnostic/src/frame_time_diagnostics_plugin.rs:70`, `crates/bevy_diagnostic/src/frame_time_diagnostics_plugin.rs:73`.

Bridge ops: raf_request (frame timestamp) on wasm-gc; native uses the host monotonic clock.

### Requirement: HFD-163 Entity count diagnostics

The Hearth entity count diagnostics plugin shall record the number of entities in the world each update under the path entity count with the configured history length.

#### Scenario: Acceptance

- **GIVEN** a world with 3 entities
- **WHEN** one update runs
- **THEN** the entity count diagnostic value is 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that counts only entities with components
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-163 fails

Source: Bevy v0.20.1 `crates/bevy_diagnostic/src/entity_count_diagnostics_plugin.rs:13`, `crates/bevy_diagnostic/src/entity_count_diagnostics_plugin.rs:26`, `crates/bevy_diagnostic/src/entity_count_diagnostics_plugin.rs:42`, `crates/bevy_diagnostic/src/entity_count_diagnostics_plugin.rs:45`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-164 Logging diagnostics

While the logging diagnostics plugin is active, the Hearth diagnostics logger shall log each enabled diagnostic, restricted to the filter for an enabled filter, every wait duration of 1 second by default, with its smoothed value, suffix and average or with its debug form in debug mode, and accept filter and timer changes at run time.

#### Scenario: Acceptance

- **GIVEN** the logger with a filter holding only fps and two enabled diagnostics
- **WHEN** two seconds of updates run
- **THEN** two log lines are written and each names only fps

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that logs every diagnostic despite the filter
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-164 fails

Source: Bevy v0.20.1 `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:17`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:31`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:38`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:45`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:55`, `crates/bevy_diagnostic/src/log_diagnostics_plugin.rs:64`.

Bridge ops: none in ABI v3 for the wasm-gc console sink: console logging is a bridge gap (design.md).

### Requirement: HFD-165 System information diagnostics

The Hearth system information plugin shall record system and process CPU and memory usage at most once per host minimum refresh interval under the system and process paths on MoonBit native for Linux, Windows and macOS, and log one platform not supported warning on wasm-gc as Bevy does on the web.

#### Scenario: Acceptance

- **GIVEN** the plugin on MoonBit native and on wasm-gc
- **WHEN** one second of updates runs
- **THEN** native records values between 0 and 100 for the four paths and wasm-gc records none and logs one warning

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports zero usage on wasm-gc
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-165 fails

Source: Bevy v0.20.1 `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:23`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:32`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:34`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:36`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:38`, `crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs:48`.

Bridge ops: none: native uses a host extern for process and memory statistics; wasm-gc needs only the console sink gap.
