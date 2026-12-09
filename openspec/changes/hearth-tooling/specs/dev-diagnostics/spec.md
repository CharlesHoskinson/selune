# Hearth tooling: Developer capture, testing and inspection tools

## ADDED Requirements

### Requirement: HXT-117 Screenshot hotkey

When the screenshot trigger key, PrintScreen by default, is just pressed while exactly one primary window exists, the Hearth dev tools module shall capture the primary window and save it in the working directory as "<window title>-<milliseconds since the Unix epoch>.<extension>" with extension jpg, png or bmp for the chosen format, png by default.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/easy_screenshot.rs:50`; `crates/bevy_dev_tools/src/easy_screenshot.rs:57`; `crates/bevy_dev_tools/src/easy_screenshot.rs:68`.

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

Where the screen recording feature is enabled on a non-Windows target, the Hearth dev tools module shall start and stop recording on alternate presses of the toggle key, Space by default, writing an H.264 stream "<window title>-<milliseconds since the Unix epoch>.h264" into the configured output directory, which it creates, or by default the working directory, and encoding each captured primary-window screenshot at time frame number times the frame time, 33 milliseconds by default, with the chosen preset and tune.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/easy_screenshot.rs:276`; `crates/bevy_dev_tools/src/easy_screenshot.rs:299`; `crates/bevy_dev_tools/src/easy_screenshot.rs:304`; `crates/bevy_dev_tools/src/easy_screenshot.rs:213`; `crates/bevy_dev_tools/src/easy_screenshot.rs:233`; `crates/bevy_dev_tools/src/easy_screenshot.rs:248`.

Bridge ops: OP-INPUT, OP-GL-TEX; bridge gaps: BG-04, BG-07, BG-08 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a window titled demo and the recording plugin with default settings on Linux
- **WHEN** Space is pressed, 3 screenshots are captured and Space is pressed again
- **THEN** one file demo-<start milliseconds>.h264 holds the stream headers and 3 frames encoded at 30 frames per second with timestamps 0, 33 and 66 milliseconds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes raw RGB frames
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-118 fails

### Requirement: HXT-119 Recording drives virtual time

While a screen recording runs, the Hearth dev tools module shall keep virtual time paused, keep one primary-window screenshot request pending, and for each captured screenshot advance virtual time by the frame time and copy virtual time into the generic time.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/easy_screenshot.rs:311`; `crates/bevy_dev_tools/src/easy_screenshot.rs:321`; `crates/bevy_dev_tools/src/easy_screenshot.rs:329`; `crates/bevy_dev_tools/src/easy_screenshot.rs:330`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a recording with frame time 33 milliseconds
- **WHEN** 3 screenshots are captured
- **THEN** virtual time and the generic time advanced by 99 milliseconds and virtual time stays paused

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that lets virtual time run with the wall clock
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-119 fails

### Requirement: HXT-120 Recording stop resumes virtual time

When a screen recording stops, the Hearth dev tools module shall unpause virtual time, stop requesting screenshots, and on the encoder thread flush the remaining encoded frames into the file, with no stream data for a recording without captured frames.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/easy_screenshot.rs:314`; `crates/bevy_dev_tools/src/easy_screenshot.rs:316`; `crates/bevy_dev_tools/src/easy_screenshot.rs:219`.

Bridge ops: none (host-free); bridge gaps: BG-08 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a running recording with paused virtual time and 2 captured frames
- **WHEN** the toggle key is pressed
- **THEN** virtual time runs again, no further screenshot is requested and the flushed frames are appended to the file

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

While exactly one camera entity holds a camera movement target, the Hearth dev tools module shall in PostUpdate before transform propagation move its translation by linear interpolation and its rotation by slerp toward the target with factor 1 minus e to the power of minus the decay rate, 1 by default, times the frame delta in seconds.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/easy_camera.rs:34`; `crates/bevy_dev_tools/src/easy_camera.rs:39`; `crates/bevy_dev_tools/src/easy_camera.rs:44`; `crates/bevy_dev_tools/src/easy_camera.rs:52`; `crates/bevy_math/src/common_traits.rs:470`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera at the origin with target translation (10, 0, 0) and decay rate 1
- **WHEN** 10 frames of 100 milliseconds pass
- **THEN** the camera x lies at 10 times (1 minus e to the power -1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that jumps to the target
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-122 fails

### Requirement: HXT-123 CI testing config source

When the CI testing plugin is built without a config resource already inserted, the Hearth dev tools module shall on native targets parse the RON config from the file named by CI_TESTING_CONFIG, else ci_testing_config.ron, using an empty config for an unreadable file, and on the wasm target parse the ci_testing_config.ron embedded at build time, and otherwise use a copy of the inserted config.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/ci_testing/mod.rs:33`; `crates/bevy_dev_tools/src/ci_testing/mod.rs:37`; `crates/bevy_dev_tools/src/ci_testing/mod.rs:44`; `crates/bevy_dev_tools/src/ci_testing/mod.rs:49`; `crates/bevy_dev_tools/src/ci_testing/mod.rs:55`.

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

If a CI testing config file that was read, or the config embedded for the wasm target, is not valid RON for the config, then the Hearth dev tools module shall abort the plugin build with the panic message "error deserializing CI testing configuration file".

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/ci_testing/mod.rs:42`; `crates/bevy_dev_tools/src/ci_testing/mod.rs:50`.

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

When the CI testing frame counter, which starts at 0 and counts Update runs, equals the frame of configured events, the Hearth dev tools module shall remove those events and run each once in config order before screenshots are triggered: exit with success, save a screenshot to "./screenshot-<frame>.png" or "./screenshot-<name>.png", exit with success once a screenshot is captured, start or stop recording under the recording feature, set the movement target of a sole camera, or send the custom event.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/ci_testing/systems.rs:15`; `crates/bevy_dev_tools/src/ci_testing/systems.rs:24`; `crates/bevy_dev_tools/src/ci_testing/systems.rs:29`; `crates/bevy_dev_tools/src/ci_testing/systems.rs:41`; `crates/bevy_dev_tools/src/ci_testing/systems.rs:48`; `crates/bevy_dev_tools/src/ci_testing/systems.rs:60`; `crates/bevy_dev_tools/src/ci_testing/systems.rs:72`; `crates/bevy_dev_tools/src/ci_testing/systems.rs:81`; `crates/bevy_dev_tools/src/ci_testing/systems.rs:86`; `crates/bevy_dev_tools/src/ci_testing/mod.rs:86`.

Bridge ops: OP-GL-TEX, OP-IO; bridge gaps: BG-04, BG-05 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a config with a Screenshot event at frame 3 and AppExit at frame 4
- **WHEN** the app runs
- **THEN** ./screenshot-3.png is saved from the fourth Update run and the app exits with success at frame 4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that runs events one frame late
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-125 fails

### Requirement: HXT-126 CI testing fixed frame time

Where the CI testing config sets a fixed frame time in seconds, the Hearth dev tools module shall drive time manually so that real time advances by that 32-bit float duration on every update after the first, which advances none, and virtual time follows it within its 250 millisecond max delta.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/ci_testing/mod.rs:77`; `crates/bevy_time/src/lib.rs:186`; `crates/bevy_time/src/real.rs:100`; `crates/bevy_time/src/real.rs:106`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a setup with a fixed frame time of 0.125 seconds
- **WHEN** 9 updates run
- **THEN** elapsed real time is 1 second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses wall-clock time
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-126 fails

### Requirement: HXT-127 Schedule data export

When the schedule data plugin runs for the first time in its host schedule, Main by default, ahead of the main schedule body, the Hearth dev tools module shall initialise every schedule stored in the world, which excludes the running host schedule, and, provided each initialisation yields build metadata, collect for each its systems, system sets with conditions, hierarchy and dependency edges, components with required components and system conflicts, and write them as pretty RON with newline line endings to the file path resource, app_data.ron by default.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/schedule_data/plugin.rs:62`; `crates/bevy_dev_tools/src/schedule_data/plugin.rs:68`; `crates/bevy_dev_tools/src/schedule_data/plugin.rs:103`; `crates/bevy_dev_tools/src/schedule_data/plugin.rs:104`; `crates/bevy_dev_tools/src/schedule_data/plugin.rs:114`; `crates/bevy_dev_tools/src/schedule_data/plugin.rs:130`; `crates/bevy_dev_tools/src/schedule_data/serde.rs:31`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with systems a, b and c in Update and the default plugin
- **WHEN** the app runs one frame
- **THEN** app_data.ron lists Update with systems a, b and c and lists no Main schedule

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

When the label of an entity is resolved, the Hearth dev tools module shall return its Name as a custom label, else a resolved label that joins with " | " the short names of the given components whose label priority equals the highest priority present, in ascending byte order with duplicates kept, else no label.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/inspection/label_resolution.rs:181`; `crates/bevy_dev_tools/src/inspection/label_resolution.rs:187`; `crates/bevy_dev_tools/src/inspection/label_resolution.rs:195`; `crates/bevy_dev_tools/src/inspection/label_resolution.rs:200`; `crates/bevy_dev_tools/src/inspection/label_resolution.rs:206`.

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

When a type is registered in the label resolution registry with a priority, the Hearth dev tools module shall return that priority for the type and its type id, replacing any earlier priority of the type, until the type is unregistered, with conventional priorities user 0, library -10 and fallback -20.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/inspection/label_resolution.rs:246`; `crates/bevy_dev_tools/src/inspection/label_resolution.rs:257`; `crates/bevy_dev_tools/src/inspection/label_resolution.rs:268`; `crates/bevy_dev_tools/src/inspection/label_resolution.rs:55`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an empty registry
- **WHEN** Camera is registered at library priority, then at fallback priority, and then unregistered
- **THEN** get_priority returns -10, then -20, then nothing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps unregistered types
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-130 fails

### Requirement: HXT-131 State transition logging

When log_transitions reads state transition messages, the Hearth dev tools module shall log at info level, for the last message only, "<full state type name> transition: <exited> => <entered>" followed by " (disallowing same-state transitions)" for an identity transition that same-state transitions do not allow.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/states.rs:12`; `crates/bevy_dev_tools/src/states.rs:21`; `crates/bevy_dev_tools/src/states.rs:26`.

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

When merge_all_mesh_3d is called for a world asset, the Hearth dev tools module shall return one mesh that merges a copy of each loaded 3D mesh of the scene transformed by its computed global transform, skipping entities whose mesh is not loaded or whose global transform cannot be computed and ignoring a failed merge, or nothing for a missing asset or a scene without such meshes.

Source: Bevy v0.20.1 `crates/bevy_dev_tools/src/world_asset_helpers.rs:15`; `crates/bevy_dev_tools/src/world_asset_helpers.rs:24`; `crates/bevy_dev_tools/src/world_asset_helpers.rs:28`; `crates/bevy_dev_tools/src/world_asset_helpers.rs:32`; `crates/bevy_dev_tools/src/world_asset_helpers.rs:35`; `crates/bevy_dev_tools/src/world_asset_helpers.rs:42`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a scene with two unit cubes at x 0 and x 2
- **WHEN** the meshes are merged
- **THEN** one mesh with 2 cubes of vertices spanning x -0.5 to 2.5 is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the transforms
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-132 fails
