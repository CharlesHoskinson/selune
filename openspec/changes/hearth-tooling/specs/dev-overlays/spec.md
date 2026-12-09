# Hearth tooling: Developer overlays

## ADDED Requirements

### Requirement: HXT-099 FPS overlay defaults

When the FPS overlay plugin is added without a config, the Hearth dev tools module shall use font size 32, white text, overlay enabled, a refresh interval of 100 milliseconds and a frame time graph enabled with minimum 30 and target 60 frames per second.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/fps_overlay.rs:128`; `crates/bevy_dev_tools/src/fps_overlay.rs:130`; `crates/bevy_dev_tools/src/fps_overlay.rs:131`; `crates/bevy_dev_tools/src/fps_overlay.rs:133`; `crates/bevy_dev_tools/src/fps_overlay.rs:166`; `crates/bevy_dev_tools/src/fps_overlay.rs:167`.

Bridge ops: OP-GL-LINES, OP-GL-TEX; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the default FPS overlay plugin
- **WHEN** the config is read
- **THEN** the font size is 32, the refresh interval is 100 milliseconds and the graph targets 60 with minimum 30 frames per second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default refresh interval of 1 second
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-099 fails

### Requirement: HXT-100 FPS overlay plugin setup

When the FPS overlay plugin is built, the Hearth dev tools module shall add each of the frame time diagnostics and frame time graph plugins that is not already added, log a warning for a configured refresh interval below 50 milliseconds, and spawn the overlay root at startup with global z index 2147483615 and picking ignored.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/fps_overlay.rs:71`; `crates/bevy_dev_tools/src/fps_overlay.rs:75`; `crates/bevy_dev_tools/src/fps_overlay.rs:79`; `crates/bevy_dev_tools/src/fps_overlay.rs:200`; `crates/bevy_dev_tools/src/fps_overlay.rs:37`.

Bridge ops: OP-GL-LINES, OP-GL-TEX; bridge gaps: BG-09 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with an FPS overlay refresh interval of 20 milliseconds
- **WHEN** the app starts
- **THEN** frame time diagnostics are registered, one low refresh interval warning is logged and the overlay root has global z index 2147483615

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that does not add frame time diagnostics
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-100 fails

### Requirement: HXT-101 FPS text refresh

When the refresh interval captured at plugin build elapses, the Hearth dev tools module shall write the smoothed FPS diagnostic formatted with 2 decimals into the FPS value text span regardless of the enabled flag, leaving the text unchanged for an FPS diagnostic without samples.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/fps_overlay.rs:100`; `crates/bevy_dev_tools/src/fps_overlay.rs:262`; `crates/bevy_dev_tools/src/fps_overlay.rs:264`; `crates/bevy_dev_tools/src/fps_overlay.rs:266`; `crates/bevy_diagnostic/src/diagnostic.rs:257`.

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

When the FPS overlay config changes, the Hearth dev tools module shall set the FPS text node to display none for enabled false and to the default display for enabled true, skipping the update on builds without a frame time graph node, such as wasm32 without the webgpu feature.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/fps_overlay.rs:97`; `crates/bevy_dev_tools/src/fps_overlay.rs:289`; `crates/bevy_dev_tools/src/fps_overlay.rs:292`; `crates/bevy_dev_tools/src/fps_overlay.rs:295`; `crates/bevy_ecs/src/system/system_param.rs:381`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled FPS overlay on a native build
- **WHEN** enabled is set to false in the config
- **THEN** the text node has display none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the text visible
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-102 fails

### Requirement: HXT-103 Frame time graph hiding

When the FPS overlay config changes, the Hearth dev tools module shall set the frame time graph node to display none for a disabled graph and, for an enabled graph, show it with a width of 6 and a height of 2 times the evaluated overlay font size, the node being spawned hidden for a graph that starts disabled.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/fps_overlay.rs:229`; `crates/bevy_dev_tools/src/fps_overlay.rs:298`; `crates/bevy_dev_tools/src/fps_overlay.rs:304`; `crates/bevy_dev_tools/src/fps_overlay.rs:305`; `crates/bevy_dev_tools/src/fps_overlay.rs:309`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an FPS overlay with the frame time graph shown and font size 32
- **WHEN** the graph is disabled in the config
- **THEN** the graph node has display none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the graph visible
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-103 fails

### Requirement: HXT-104 Frame time graph on WebGL

Where the build targets wasm32 without the webgpu feature, the Hearth dev tools module shall spawn no frame time graph node and, for a frame time graph enabled in the config, log the warning "Frame time graph is not supported with WebGL. Consider if WebGPU is viable for your usecase.".

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/fps_overlay.rs:213`; `crates/bevy_dev_tools/src/fps_overlay.rs:215`; `crates/bevy_dev_tools/src/fps_overlay.rs:218`; `crates/bevy_dev_tools/src/fps_overlay.rs:221`.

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

If the frame time graph plugin is built in an app to which the frame time diagnostics plugin has not yet been added, then the Hearth dev tools module shall panic with the message "Requires FrameTimeDiagnosticsPlugin".

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/frame_time_graph/mod.rs:37`; `crates/bevy_dev_tools/src/frame_time_graph/mod.rs:38`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the asset and shader plugins (so the shader asset store exists) and without the frame time diagnostics plugin
- **WHEN** the frame time graph plugin is added
- **THEN** the app panics with the message "Requires FrameTimeDiagnosticsPlugin"

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds the diagnostics plugin silently
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-105 fails

### Requirement: HXT-106 Frame time graph values

When the frame time graph update runs with the frame time diagnostic registered and with the FPS overlay config absent or its graph enabled, the Hearth dev tools module shall replace the buffer of each graph material with the frame time history converted from milliseconds to seconds, or with a single 0 for an empty history.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/frame_time_graph/mod.rs:105`; `crates/bevy_dev_tools/src/frame_time_graph/mod.rs:108`; `crates/bevy_dev_tools/src/frame_time_graph/mod.rs:119`; `crates/bevy_dev_tools/src/frame_time_graph/mod.rs:121`; `crates/bevy_dev_tools/src/frame_time_graph/mod.rs:123`; `crates/bevy_dev_tools/src/frame_time_graph/mod.rs:125`; `crates/bevy_diagnostic/src/frame_time_diagnostics_plugin.rs:85`.

Bridge ops: OP-GL-LINES; bridge gaps: BG-06, BG-12 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a frame time history of 16 and 20 milliseconds
- **WHEN** the graph update runs
- **THEN** the graph buffer holds 0.016 and 0.02

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that passes the history in milliseconds
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-106 fails

### Requirement: HXT-180 Frame time graph bounds

When the FPS overlay spawns the frame time graph, the Hearth dev tools module shall build its config uniform once from the overlay config with dt_min equal to 1 divided by 1.2 times the target FPS, dt_max equal to 1 divided by the minimum FPS, the base 2 logarithms of both and proportional bar widths enabled.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/fps_overlay.rs:245`; `crates/bevy_dev_tools/src/fps_overlay.rs:248`; `crates/bevy_dev_tools/src/frame_time_graph/mod.rs:67`; `crates/bevy_dev_tools/src/frame_time_graph/mod.rs:68`; `crates/bevy_dev_tools/src/frame_time_graph/mod.rs:72`; `crates/bevy_dev_tools/src/frame_time_graph/mod.rs:73`.

Bridge ops: OP-GL-LINES; bridge gaps: BG-06, BG-12 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** target 60 and minimum 30
- **WHEN** the uniform is built
- **THEN** dt_min is 1/72, dt_max is 1/30, dt_min_log2 is log2(1/72) and dt_max_log2 is log2(1/30)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that omits the 1.2 factor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-180 fails

### Requirement: HXT-107 Diagnostics overlay content

When the diagnostics overlay rebuild timer fires every second, the Hearth dev tools module shall replace the rows of each overlay with one row per item showing the diagnostic path and either the selected value, average or smoothed statistic formatted with the item precision or "No sample" for a diagnostic without samples, followed by the diagnostic suffix, or "Missing" without suffix for an unregistered path.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/diagnostics_overlay.rs:258`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:303`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:310`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:319`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:323`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:324`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:327`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:229`.

Bridge ops: OP-GL-TEX; bridge gaps: BG-09 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an overlay with an FPS item of precision 2 and smoothed value 59.876 and an item with an unregistered path
- **WHEN** the list rebuilds
- **THEN** the rows read 59.88 and Missing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that hides missing items
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-107 fails

### Requirement: HXT-108 Diagnostics overlay defaults

When a diagnostics overlay, overlay item or overlay plugin is created with default values, the Hearth dev tools module shall title the overlay "Diagnostics" with no items, give an item built from a diagnostic path precision 4 and the smoothed statistic, use title and item font sizes of 12 and 10 pixels, and spawn the overlay plane before startup at global z index 1000000.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/diagnostics_overlay.rs:84`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:208`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:209`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:172`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:173`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:254`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:283`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:29`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default diagnostics overlay and an item built from the FPS path
- **WHEN** the title and the item are read
- **THEN** the title is Diagnostics and the item has precision 4 and the smoothed statistic

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default precision of 2
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-108 fails

### Requirement: HXT-109 Diagnostics overlay interaction

When a pointer interacts with a diagnostics overlay, the Hearth dev tools module shall move the overlay by the drag delta on a header drag, toggle its content between grid and hidden on a header click with a press of at most 250 milliseconds, and re-parent the overlay as the last child of the overlay plane on a press reaching the overlay entity.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/diagnostics_overlay.rs:447`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:453`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:463`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:485`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:511`; `crates/bevy_dev_tools/src/diagnostics_overlay.rs:516`.

Bridge ops: OP-INPUT; bridge gaps: BG-09 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an expanded overlay
- **WHEN** its header is clicked with a 100 millisecond press and then with a 400 millisecond press
- **THEN** its content is hidden after the first click and stays hidden after the second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that toggles on a 400 millisecond press
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-109 fails

### Requirement: HXT-110 Infinite grid settings

When an infinite grid entity is spawned without settings, the Hearth dev tools module shall give it X and Z axis colours OKLCH (0.5232, 0.1404, 13.84) and (0.4847, 0.1249, 253.08), minor lines of sRGB grey 0.2, major lines of sRGB grey 0.25 every 10 lines, a fade-out distance of 100, a dot fade-out strength of 0.25 and scale 1, and treat a major line interval of 0 as 1.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/infinite_grid.rs:92`; `crates/bevy_dev_tools/src/infinite_grid.rs:132`; `crates/bevy_dev_tools/src/infinite_grid.rs:133`; `crates/bevy_dev_tools/src/infinite_grid.rs:134`; `crates/bevy_dev_tools/src/infinite_grid.rs:135`; `crates/bevy_dev_tools/src/infinite_grid.rs:136`; `crates/bevy_dev_tools/src/infinite_grid.rs:139`; `crates/bevy_dev_tools/src/infinite_grid.rs:172`.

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

While an entity holds an infinite grid component and is visible to a 3D camera view, the Hearth dev tools module shall queue an alpha-blended full-screen draw in the transparent 3D phase that shows the grid on the plane through the entity origin normal to its up axis, depth-tested without depth writes, with camera grid settings taking precedence over the entity settings, except for views whose camera lies on that plane.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/infinite_grid.rs:405`; `crates/bevy_dev_tools/src/infinite_grid.rs:410`; `crates/bevy_dev_tools/src/infinite_grid.rs:413`; `crates/bevy_dev_tools/src/infinite_grid.rs:432`; `crates/bevy_dev_tools/src/infinite_grid.rs:247`; `crates/bevy_dev_tools/src/infinite_grid.rs:250`; `crates/bevy_dev_tools/src/infinite_grid.rs:494`; `crates/bevy_dev_tools/src/infinite_grid.rs:507`.

Bridge ops: OP-GL-LINES; bridge gaps: BG-01 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an infinite grid at the origin, camera A at height 5 and camera B at height 0
- **WHEN** one frame renders
- **THEN** grid lines appear on the ground plane for camera A and fade with distance, and no grid draw is queued for camera B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws the grid for a camera on the grid plane
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-111 fails

### Requirement: HXT-112 Render debug overlay keys

Where render debug keybindings, which are disabled by default, are enabled, the Hearth dev tools module shall cycle the debug overlay mode on each press of the cycle-mode key, F1 by default, and on each press of the cycle-opacity key, F2 by default, set the opacity to 0.5 from below 0.5, to 0.8 from 0.5 up to below 0.8, to 1 from 0.8 up to below 1, and to 0.5 from 1 or above.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/render_debug.rs:144`; `crates/bevy_dev_tools/src/render_debug.rs:157`; `crates/bevy_dev_tools/src/render_debug.rs:161`; `crates/bevy_dev_tools/src/render_debug.rs:164`; `crates/bevy_dev_tools/src/render_debug.rs:287`; `crates/bevy_dev_tools/src/render_debug.rs:294`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** default keybindings and opacity 1
- **WHEN** F2 is pressed, then keybindings are enabled and F2 is pressed twice
- **THEN** the opacity stays 1, then is 0.5 and then 0.8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build where keybindings are on by default
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-112 fails

### Requirement: HXT-113 Render debug mode cycling

When the render debug mode cycles, the Hearth dev tools module shall enable a disabled overlay at the first supported mode in the order depth, normal, motion vectors, deferred, deferred base colour, deferred emissive, deferred metallic roughness and depth pyramid mip 0, and for an enabled overlay step a depth pyramid mode below mip 7 to the next mip, otherwise move to the next supported mode after the current one or disable the overlay with no supported mode after it.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/render_debug.rs:224`; `crates/bevy_dev_tools/src/render_debug.rs:242`; `crates/bevy_dev_tools/src/render_debug.rs:252`; `crates/bevy_dev_tools/src/render_debug.rs:268`; `crates/bevy_dev_tools/src/render_debug.rs:274`.

Bridge ops: OP-GL-TEX; bridge gaps: BG-01, BG-06 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with a depth prepass only and the overlay disabled
- **WHEN** the mode cycles twice
- **THEN** the overlay shows depth and is then disabled

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that wraps to the first supported mode instead of disabling
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-113 fails

### Requirement: HXT-181 Render debug mode support

When the render debug mode cycles, the Hearth dev tools module shall treat depth as supported with any camera having a depth or deferred prepass, normal with any camera having a normal or deferred prepass, motion vectors with any camera having a motion vector prepass, the four deferred modes with any camera having a deferred prepass, and depth pyramid only with one camera having both a depth prepass and occlusion culling.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/render_debug.rs:205`; `crates/bevy_dev_tools/src/render_debug.rs:208`; `crates/bevy_dev_tools/src/render_debug.rs:209`; `crates/bevy_dev_tools/src/render_debug.rs:210`; `crates/bevy_dev_tools/src/render_debug.rs:214`; `crates/bevy_dev_tools/src/render_debug.rs:218`.

Bridge ops: OP-GL-TEX; bridge gaps: BG-01, BG-06 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with a deferred prepass only and the overlay disabled
- **WHEN** the mode cycles twice
- **THEN** the overlay shows depth and then normal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that requires a depth prepass for the depth mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-181 fails

### Requirement: HXT-184 Render debug overlay camera settings

When the render debug overlay update runs in Update after the key handling, the Hearth dev tools module shall insert a copy of the global overlay settings (enabled, mode and opacity) on every camera that has no render debug overlay component and, in a run that read a cycle-mode or cycle-opacity message, on every camera whose component differs from the global settings.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/render_debug.rs:85`; `crates/bevy_dev_tools/src/render_debug.rs:278`; `crates/bevy_dev_tools/src/render_debug.rs:296`; `crates/bevy_dev_tools/src/render_debug.rs:308`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with its own render debug overlay component set to depth at opacity 1 and a second camera without the component, with the global settings disabled at opacity 1
- **WHEN** one update runs without messages, then one cycle-opacity message is sent and one update runs
- **THEN** after the first update the second camera holds the global settings and the first camera keeps its own; after the second update both cameras hold the global settings with opacity 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that copies the global settings only to cameras without the component
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-184 fails

### Requirement: HXT-114 Picking debug modes

While the picking debug mode is not disabled, the Hearth dev tools module shall log pointer over, out, press, release, click, drag start, drag end, drag enter, drag leave and drop messages at debug level, and only in noisy mode also pointer input at debug level and pointer move, drag and drag over at trace level.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/picking_debug.rs:99`; `crates/bevy_dev_tools/src/picking_debug.rs:105`; `crates/bevy_dev_tools/src/picking_debug.rs:107`; `crates/bevy_dev_tools/src/picking_debug.rs:110`; `crates/bevy_dev_tools/src/picking_debug.rs:114`; `crates/bevy_dev_tools/src/picking_debug.rs:131`; `crates/bevy_dev_tools/src/picking_debug.rs:138`.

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

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/picking_debug.rs:122`; `crates/bevy_dev_tools/src/picking_debug.rs:271`; `crates/bevy_dev_tools/src/picking_debug.rs:274`; `crates/bevy_dev_tools/src/picking_debug.rs:276`; `crates/bevy_dev_tools/src/picking_debug.rs:287`; `crates/bevy_dev_tools/src/picking_debug.rs:296`; `crates/bevy_dev_tools/src/picking_debug.rs:297`.

Bridge ops: OP-GL-TEX; bridge gaps: BG-09 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** picking debug normal, UI scale 1 and the mouse at (100, 50) in a full-window camera viewport
- **WHEN** one frame runs
- **THEN** the panel is placed at (105, 55) and shows the mouse pointer id

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that places the panel at the pointer position
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-115 fails

### Requirement: HXT-116 Pointer debug overlay hiding

When the PreUpdate pointer debug visibility step runs after hover processing, the Hearth dev tools module shall set the visibility of every pointer debug panel to hidden for the disabled picking debug mode and to visible for any other mode.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/picking_debug.rs:92`; `crates/bevy_dev_tools/src/picking_debug.rs:184`; `crates/bevy_dev_tools/src/picking_debug.rs:188`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** pointer debug panels shown in normal mode
- **WHEN** the mode is set to disabled
- **THEN** every panel is hidden after the next PreUpdate, and setting the mode back to normal makes every panel visible again after the following PreUpdate

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps panels visible
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-116 fails
