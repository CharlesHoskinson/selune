# Hearth tooling: Plugin groups and platform glue

## ADDED Requirements

### Requirement: HXT-168 Default plugin order

When DefaultPlugins is added, the Hearth plugin group shall add, in Bevy order and under the same feature and target conditions, the panic handler, log, task pool, frame count, time, transform, diagnostics, input, input focus, input dispatch, the schedule runner without the window feature, window, accessibility, terminal Ctrl-C handler with std on Unix other than Horizon and on Windows, web asset with HTTP or HTTPS, asset, world serialisation, scene, winit, DLSS init with DLSS not force-disabled, render, image, mesh, camera, light, pipelined rendering with multi-threading outside wasm, core pipeline, post-processing, anti-aliasing, sprite, sprite render, clipboard, text, UI, UI render, glTF, PBR, audio, gilrs gamepad, animation, gizmo, gizmo render, states, CI testing, render debug overlay, hot patching, UI widgets, picking and ambiguity-ignoring plugins.

Source: Bevy v0.20.1 `crates/bevy_internal/src/default_plugins.rs:6`; `crates/bevy_internal/src/default_plugins.rs:19`; `crates/bevy_internal/src/default_plugins.rs:26`; `crates/bevy_internal/src/default_plugins.rs:30`; `crates/bevy_internal/src/default_plugins.rs:41`; `crates/bevy_internal/src/default_plugins.rs:56`; `crates/bevy_internal/src/default_plugins.rs:105`.

Bridge ops: OP-FRAME, OP-INPUT, OP-GL-LINES, OP-IO; bridge gaps: BG-06, BG-09 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app built with DefaultPlugins on wasm-gc with the default features
- **WHEN** the plugin list is read
- **THEN** it follows the Bevy order without pipelined rendering, the Ctrl-C handler and the web asset plugin

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds the animation plugin before the asset plugin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-168 fails

### Requirement: HXT-169 Minimal plugin order

When MinimalPlugins is added, the Hearth plugin group shall add the task pool, frame count, time and schedule runner plugins and, where the CI testing feature is on, the CI testing plugin, in that order.

Source: Bevy v0.20.1 `crates/bevy_internal/src/default_plugins.rs:164`; `crates/bevy_internal/src/default_plugins.rs:168`.

Bridge ops: OP-FRAME; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the MinimalPlugins group with the CI testing feature off
- **WHEN** its plugins are listed in build order
- **THEN** the list is the task pool, frame count, time and schedule runner plugins in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds the time plugin before the frame count plugin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-169 fails

### Requirement: HXT-170 Android application handle

Where the host is Android, the Hearth platform glue shall store the Android application handle once at the Android entry point in a process-wide set-once cell, ignoring a refused second set, as the single handle read by the windowing plugin and the asset reader, each of which panics on an empty cell.

Source: Bevy v0.20.1 `crates/bevy_android/src/lib.rs:9`; `crates/bevy_derive/src/bevy_main.rs:19`; `crates/bevy_winit/src/lib.rs:132`; `crates/bevy_asset/src/io/android.rs:23`; `crates/bevy_asset/src/io/android.rs:25`.

Bridge ops: none (host-free); bridge gaps: BG-10 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an Android activity start
- **WHEN** the windowing plugin and the asset reader read the application handle
- **THEN** both get the same handle and a second set is refused

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that creates a handle per plugin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-170 fails
