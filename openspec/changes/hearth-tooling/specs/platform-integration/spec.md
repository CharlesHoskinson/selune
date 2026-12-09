# Hearth tooling: Plugin groups and platform glue

## ADDED Requirements

### Requirement: HXT-168 Default plugin order

When DefaultPlugins is added, the Hearth plugin group shall add, in Bevy order and under the same feature and target conditions, the panic handler, log, task pool, frame count, time, transform, diagnostics, input, input focus, the schedule runner for an app without a window plugin, window, accessibility, terminal Ctrl-C handler on Unix and Windows, web asset, asset, world serialisation, scene, winit, render, image, mesh, camera, light, pipelined rendering outside wasm, core pipeline, post-processing, anti-aliasing, sprite, sprite render, clipboard, text, UI, UI render, glTF, PBR, audio, gamepad, animation, gizmo, gizmo render, states, CI testing, render debug overlay, hot patching, UI widgets, picking and ambiguity-ignoring plugins.

Source: Bevy v0.20.1 `crates/bevy_internal/src/default_plugins.rs:5`.

Bridge ops: OP-FRAME, OP-INPUT, OP-GL-LINES, OP-IO; bridge gaps: BG-06, BG-09 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app built with DefaultPlugins on wasm-gc with the default features
- **WHEN** the plugin list is read
- **THEN** it follows the Bevy order without pipelined rendering and without the Ctrl-C handler

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds the animation plugin before the asset plugin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-168 fails

### Requirement: HXT-169 Minimal plugin order

When MinimalPlugins is added, the Hearth plugin group shall add the task pool, frame count, time and schedule runner plugins and, where the CI testing feature is on, the CI testing plugin, in that order.

Source: Bevy v0.20.1 `crates/bevy_internal/src/default_plugins.rs:163`.

Bridge ops: OP-FRAME; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app built with MinimalPlugins
- **WHEN** one update runs
- **THEN** the schedule runner drives the update and no window exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds the window plugin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-169 fails

### Requirement: HXT-170 Android application handle

Where the host is Android, the Hearth platform glue shall hold the Android application handle in a process-wide cell set once at activity start and shared with the windowing, audio and asset plugins.

Source: Bevy v0.20.1 `crates/bevy_android/src/lib.rs:9`.

Bridge ops: none (host-free); bridge gaps: BG-10 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an Android activity start
- **WHEN** two plugins read the application handle
- **THEN** both get the same handle and a second set is refused

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that creates a handle per plugin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-170 fails
