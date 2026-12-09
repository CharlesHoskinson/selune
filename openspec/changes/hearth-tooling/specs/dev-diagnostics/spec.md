# Hearth tooling: Developer capture, testing and inspection tools

## ADDED Requirements

### Requirement: HXT-117 Screenshot hotkey

When the screenshot trigger key, PrintScreen by default, is pressed, the Hearth dev tools module shall capture the primary window and save it as "<window title>-<milliseconds since the Unix epoch>.<extension>" with extension jpg, png or bmp for the chosen format, PNG by default.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/easy_screenshot.rs:36`, `crates/bevy_dev_tools/src/easy_screenshot.rs:45`.

Bridge ops: OP-INPUT, OP-GL-TEX; bridge gaps: BG-04, BG-05, BG-07 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a window titled demo and the default plugin
- **WHEN** PrintScreen is pressed at epoch millisecond 1700000000000
- **THEN** a file demo-1700000000000.png is saved

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that names the file after the frame count
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-117 fails

### Requirement: HXT-118 Screen recording

Where the screen recording feature is enabled on a native non-Windows host, the Hearth dev tools module shall toggle recording with the toggle key, Space by default, writing an H.264 stream named "<window title>-<milliseconds since the Unix epoch>.h264" in the output directory, encoding one captured frame per frame time of 33 milliseconds by default with the chosen preset and tune.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/easy_screenshot.rs:137`, `crates/bevy_dev_tools/src/easy_screenshot.rs:300`.

Bridge ops: OP-INPUT, OP-GL-TEX; bridge gaps: BG-04, BG-07, BG-08 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the recording plugin with default settings on Linux
- **WHEN** Space is pressed, 30 frames pass and Space is pressed again
- **THEN** one .h264 file with 30 encoded frames exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes raw RGB frames
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-118 fails

### Requirement: HXT-119 Recording drives virtual time

While a screen recording runs, the Hearth dev tools module shall keep virtual time paused and advance it by the frame time for each captured frame.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/easy_screenshot.rs:311`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a recording with frame time 33 milliseconds
- **WHEN** 3 frames are captured
- **THEN** virtual time advanced by 99 milliseconds and stays paused

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that lets virtual time run with the wall clock
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-119 fails

### Requirement: HXT-120 Recording stop resumes virtual time

When a screen recording stops, the Hearth dev tools module shall unpause virtual time and finish writing the encoded stream.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/easy_screenshot.rs:316`.

Bridge ops: none (host-free); bridge gaps: BG-08 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a running recording with paused virtual time
- **WHEN** the toggle key is pressed
- **THEN** virtual time runs again and the file is complete

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves virtual time paused
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-120 fails

### Requirement: HXT-121 Screen recording on Windows

Where the screen recording feature is enabled on Windows, the Hearth dev tools module shall log a warning that screen recording is not supported on Windows and add no recording systems.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/easy_screenshot.rs:183`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the recording plugin on Windows
- **WHEN** the app starts
- **THEN** one warning is logged and no record message type exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that registers recording on Windows
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-121 fails

### Requirement: HXT-122 Easy camera movement

While the camera holds a camera movement target, the Hearth dev tools module shall move its translation and rotation toward the target by exponential smoothing with the decay rate, 1 by default, before transform propagation in PostUpdate.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/easy_camera.rs:29`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera at the origin with target translation (10, 0, 0) and decay rate 1
- **WHEN** 1 second passes
- **THEN** the camera x lies at 10 times (1 minus e to the power -1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that jumps to the target
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-122 fails

### Requirement: HXT-123 CI testing config source

When the CI testing plugin is added without a config resource, the Hearth dev tools module shall read the RON config on native hosts from the file named by CI_TESTING_CONFIG, or ci_testing_config.ron, with an empty config for a missing file, and on wasm-gc from the config embedded at build time.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/ci_testing/mod.rs:31`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** CI_TESTING_CONFIG naming a file that holds an AppExit event at frame 5
- **WHEN** the plugin is added
- **THEN** the config holds that event

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the environment variable
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-123 fails

### Requirement: HXT-124 Malformed CI testing config

If a CI testing config file exists but is not valid RON for the config, then the Hearth dev tools module shall abort the app build with the error "error deserializing CI testing configuration file".

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/ci_testing/mod.rs:42`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a config file holding the text events: [
- **WHEN** the plugin is added
- **THEN** the build aborts with that error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses an empty config
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-124 fails

### Requirement: HXT-125 CI testing frame events

When the frame counter equals the frame of a CI testing event, the Hearth dev tools module shall run the event once: exit with success, take a screenshot named "./screenshot-<frame>.png" or "./screenshot-<name>.png", take a screenshot and then exit, start or stop screen recording, set the camera movement target, or send the custom event.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/ci_testing/systems.rs:10`.

Bridge ops: OP-GL-TEX, OP-IO; bridge gaps: BG-04, BG-05 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a config with a Screenshot event at frame 3 and AppExit at frame 4
- **WHEN** the app runs
- **THEN** screenshot-3.png is saved and the app exits with success at frame 4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that runs events one frame late
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-125 fails

### Requirement: HXT-126 CI testing fixed frame time

Where the CI testing setup sets a fixed frame time, the Hearth dev tools module shall advance time by exactly that duration each frame.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/ci_testing/mod.rs:76`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a setup with a fixed frame time of 0.1 seconds
- **WHEN** 10 frames run
- **THEN** elapsed time is 1 second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses wall-clock time
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-126 fails

### Requirement: HXT-127 Schedule data export

When the schedule data plugin runs on its first frame before the main schedule body, the Hearth dev tools module shall build every schedule, collect for each its systems, system sets with conditions, hierarchy and dependency edges, components with required components and access conflicts, and write them as pretty RON to the file path resource, app_data.ron by default.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/schedule_data/plugin.rs:58`, `crates/bevy_dev_tools/src/schedule_data/serde.rs:31`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with systems a, b and c in Update
- **WHEN** the app runs one frame
- **THEN** app_data.ron lists Update with systems a, b and c

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips uninitialised schedules
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-127 fails

### Requirement: HXT-128 Schedule data for built schedules

If a schedule was already built when the schedule data plugin runs, then the Hearth dev tools module shall write no file and report the warning "The schedule has already been built, so we can't collect its system data".

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/schedule_data/plugin.rs:106`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app whose Update schedule was built before the plugin runs
- **WHEN** the plugin runs
- **THEN** no file is written and the warning is reported

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes partial data
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-128 fails

### Requirement: HXT-129 Entity label resolution

When the label of an entity is resolved, the Hearth dev tools module shall return its Name as a custom label, else the short names of its label-defining components with the highest priority sorted and joined by " | ", else no label.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/inspection/label_resolution.rs:176`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an entity without a Name holding components Camera and Mesh at priority 0 and Transform at priority -10
- **WHEN** its label is resolved
- **THEN** the label is "Camera | Mesh"

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that includes lower priority names
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-129 fails

### Requirement: HXT-130 Label priority registry

When a type is registered in the label resolution registry with a priority, the Hearth dev tools module shall return that priority for the type and its type id until the type is unregistered, with priorities user 0, library -10 and fallback -20.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/inspection/label_resolution.rs:244`, `crates/bevy_dev_tools/src/inspection/label_resolution.rs:278`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an empty registry
- **WHEN** Camera is registered at library priority and then unregistered
- **THEN** get_priority returns -10 and then nothing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps unregistered types
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-130 fails

### Requirement: HXT-131 State transition logging

When log_transitions reads state transition messages, the Hearth dev tools module shall log at info level, for the last message only, "<full state type name> transition: <exited> => <entered>" followed by " (disallowing same-state transitions)" for an identity transition that same-state transitions do not allow.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/states.rs:10`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a state type GameState moving from Menu to Playing
- **WHEN** log_transitions runs
- **THEN** a message ending in "GameState transition: Some(Menu) => Some(Playing)" is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that logs only the entered state
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-131 fails

### Requirement: HXT-132 Merging scene meshes

When merge_all_mesh_3d is called for a world asset, the Hearth dev tools module shall return one mesh that merges a copy of every 3D mesh of the scene transformed by its global transform, or nothing for a missing asset or a scene without meshes.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/world_asset_helpers.rs:10`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a scene with two unit cubes at x 0 and x 2
- **WHEN** the meshes are merged
- **THEN** one mesh with 2 cubes of vertices spanning x -0.5 to 2.5 is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the transforms
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-132 fails
