# Hearth tooling: Developer overlays

## ADDED Requirements

### Requirement: HXT-099 FPS overlay defaults

When the FPS overlay plugin is added without a config, the Hearth dev tools module shall use font size 32, white text, overlay enabled, a refresh interval of 100 milliseconds and a frame time graph enabled with minimum 30 and target 60 frames per second.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/fps_overlay.rs:125`, `crates/bevy_dev_tools/src/fps_overlay.rs:163`.

Bridge ops: OP-GL-LINES, OP-GL-TEX; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the default FPS overlay plugin
- **WHEN** the config is read
- **THEN** the font size is 32 and the refresh interval is 100 milliseconds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default refresh interval of 1 second
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-099 fails

### Requirement: HXT-100 FPS overlay plugin setup

When the FPS overlay plugin is added, the Hearth dev tools module shall add the missing frame time diagnostics and frame time graph plugins, spawn the overlay at z index 2147483615 and log a warning for a refresh interval below 50 milliseconds.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/fps_overlay.rs:68`, `crates/bevy_dev_tools/src/fps_overlay.rs:37`.

Bridge ops: OP-GL-LINES, OP-GL-TEX; bridge gaps: BG-09 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with an FPS overlay refresh interval of 20 milliseconds
- **WHEN** the app starts
- **THEN** frame time diagnostics are registered and one warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that does not add frame time diagnostics
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-100 fails

### Requirement: HXT-101 FPS text refresh

While the FPS overlay is enabled, the Hearth dev tools module shall replace the FPS value text at each refresh interval with the smoothed FPS diagnostic rounded to 2 decimals.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/fps_overlay.rs:257`, `crates/bevy_dev_tools/src/fps_overlay.rs:283`.

Bridge ops: OP-GL-TEX; bridge gaps: BG-09 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an FPS overlay with smoothed FPS 59.876
- **WHEN** the refresh interval passes
- **THEN** the value text reads 59.88

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that shows the raw FPS value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-101 fails

### Requirement: HXT-102 FPS overlay hiding

While the FPS overlay is disabled, the Hearth dev tools module shall hide the FPS text.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/fps_overlay.rs:283`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled FPS overlay
- **WHEN** enabled is set to false
- **THEN** the text node has display none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the text visible
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-102 fails

### Requirement: HXT-103 Frame time graph hiding

While the frame time graph of the FPS overlay is disabled, the Hearth dev tools module shall hide the graph node.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/fps_overlay.rs:298`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an FPS overlay with the frame time graph shown
- **WHEN** the graph is disabled in the config
- **THEN** the graph node has display none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the graph visible
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-103 fails

### Requirement: HXT-104 Frame time graph on WebGL

Where the build targets WebGL 2 without WebGPU, the Hearth dev tools module shall skip the frame time graph and log the warning "Frame time graph is not supported with WebGL. Consider if WebGPU is viable for your usecase.".

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/fps_overlay.rs:218`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a wasm-gc build on WebGL 2 with the frame time graph enabled
- **WHEN** the FPS overlay starts
- **THEN** no graph node exists and the warning is logged once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that tries to create the storage buffer on WebGL 2
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-104 fails

### Requirement: HXT-105 Frame time graph plugin requirement

If the frame time graph plugin is added without the frame time diagnostics plugin, then the Hearth dev tools module shall abort the app build with the message "Requires FrameTimeDiagnosticsPlugin".

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/frame_time_graph/mod.rs:38`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with only the frame time graph plugin
- **WHEN** the app is built
- **THEN** the build aborts with the message

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds the diagnostics plugin silently
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-105 fails

### Requirement: HXT-106 Frame time graph values

When the frame time graph updates, the Hearth dev tools module shall pass the frame time history in seconds to the graph material, or a single 0 for an empty history, with bounds dt_min as log2 of 1 divided by 1.2 times the target FPS and dt_max as log2 of 1 divided by the minimum FPS.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/frame_time_graph/mod.rs:65`, `crates/bevy_dev_tools/src/frame_time_graph/mod.rs:99`.

Bridge ops: OP-GL-LINES; bridge gaps: BG-06, BG-12 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** target 60 and minimum 30
- **WHEN** the uniform is built
- **THEN** dt_min is log2(1/72) and dt_max is log2(1/30)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that omits the 1.2 factor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-106 fails

### Requirement: HXT-107 Diagnostics overlay content

When the diagnostics overlay list rebuilds every second, the Hearth dev tools module shall show for each item its path and its value, average or smoothed statistic formatted with the item precision and the diagnostic suffix, "No sample" for a diagnostic without samples and "Missing" for an unregistered path.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/diagnostics_overlay.rs:295`, `crates/bevy_dev_tools/src/diagnostics_overlay.rs:229`.

Bridge ops: OP-GL-TEX; bridge gaps: BG-09 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an overlay with an FPS item of precision 2 and an unregistered path
- **WHEN** the list rebuilds
- **THEN** the rows read the FPS value with 2 decimals and Missing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that hides missing items
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-107 fails

### Requirement: HXT-108 Diagnostics overlay defaults

When a diagnostics overlay is created with default values, the Hearth dev tools module shall title it "Diagnostics", give each item precision 4 and the smoothed statistic, and place overlays on a plane at z index 1000000 with the default style.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/diagnostics_overlay.rs:81`, `crates/bevy_dev_tools/src/diagnostics_overlay.rs:29`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default diagnostics overlay
- **WHEN** its title is read
- **THEN** it is Diagnostics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default precision of 2
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-108 fails

### Requirement: HXT-109 Diagnostics overlay interaction

When the header of a diagnostics overlay is dragged, clicked for at most 250 milliseconds or the overlay is pressed, the Hearth dev tools module shall move the overlay with the drag, toggle its content between shown and collapsed, and bring it to the front.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/diagnostics_overlay.rs:457`, `crates/bevy_dev_tools/src/diagnostics_overlay.rs:430`.

Bridge ops: OP-INPUT; bridge gaps: BG-09 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an expanded overlay
- **WHEN** its header is clicked for 100 milliseconds
- **THEN** its content is collapsed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that collapses on a 400 millisecond press
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-109 fails

### Requirement: HXT-110 Infinite grid settings

When an infinite grid entity is spawned without settings, the Hearth dev tools module shall give it a minor line colour of sRGB 0.2, a major line colour of sRGB 0.25 every 10 lines, OKLCH X and Z axis colours, a fade-out distance of 100, a dot fade-out strength of 0.25 and scale 1.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/infinite_grid.rs:127`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an entity with only the infinite grid component
- **WHEN** its settings are read
- **THEN** the major line interval is 10 and the fade-out distance is 100

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default major interval of 5
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-110 fails

### Requirement: HXT-111 Infinite grid rendering

While an entity holds an infinite grid component, the Hearth dev tools module shall draw a full-screen transparent pass that shows the grid on the plane of the entity for each 3D view, skipping views whose camera lies in that plane.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/infinite_grid.rs:52`, `crates/bevy_dev_tools/src/infinite_grid.rs:431`.

Bridge ops: OP-GL-LINES; bridge gaps: BG-01 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an infinite grid at the origin and a camera at height 5
- **WHEN** one frame renders
- **THEN** grid lines appear on the ground plane and fade with distance

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws the grid in the camera plane
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-111 fails

### Requirement: HXT-112 Render debug overlay keys

Where render debug keybindings are enabled, the Hearth dev tools module shall cycle the debug overlay mode on each F1 press and cycle the opacity through 0.5, 0.8 and 1 on each F2 press.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/render_debug.rs:141`, `crates/bevy_dev_tools/src/render_debug.rs:152`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** keybindings enabled and opacity 1
- **WHEN** F2 is pressed twice
- **THEN** the opacity is 0.5 and then 0.8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build where keybindings are on by default
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-112 fails

### Requirement: HXT-113 Render debug mode cycling

When the render debug mode cycles, the Hearth dev tools module shall move to the next mode in the order depth, normal, motion vectors, deferred, deferred base colour, deferred emissive, deferred metallic roughness and depth pyramid mips 0 to 7 that some camera prepass supports, and disable the overlay after the last supported mode.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/render_debug.rs:170`.

Bridge ops: OP-GL-TEX; bridge gaps: BG-01, BG-06 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with a depth prepass only and the overlay disabled
- **WHEN** the mode cycles twice
- **THEN** the overlay shows depth and is then disabled

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that selects unsupported modes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-113 fails

### Requirement: HXT-114 Picking debug modes

While the picking debug mode is not disabled, the Hearth dev tools module shall log pointer over, out, press, release, click, drag start, drag end, drag enter, drag leave and drop messages at debug level, and only in noisy mode also pointer input at debug level and pointer move, drag and drag over at trace level.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/picking_debug.rs:85`, `crates/bevy_dev_tools/src/picking_debug.rs:24`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** debug mode normal
- **WHEN** a pointer moves and clicks
- **THEN** one click message is logged and no move message

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that logs moves in normal mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-114 fails

### Requirement: HXT-115 Pointer debug overlay

While picking debug is enabled, the Hearth dev tools module shall show for each pointer with a location a text panel 5 logical pixels right of and below the pointer in its camera viewport that lists the pointer id, location, button states and hits.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/picking_debug.rs:263`, `crates/bevy_dev_tools/src/picking_debug.rs:179`.

Bridge ops: OP-GL-TEX; bridge gaps: BG-09 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** picking debug normal and the mouse at (100, 50)
- **WHEN** one frame runs
- **THEN** the panel is placed at (105, 55) and shows the mouse pointer id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that places the panel at the pointer position
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-115 fails

### Requirement: HXT-116 Pointer debug overlay hiding

While the picking debug mode is disabled, the Hearth dev tools module shall keep every pointer debug panel hidden.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/picking_debug.rs:179`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** pointer debug panels shown in normal mode
- **WHEN** the mode is set to disabled
- **THEN** every panel is hidden

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps panels visible
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-116 fails
