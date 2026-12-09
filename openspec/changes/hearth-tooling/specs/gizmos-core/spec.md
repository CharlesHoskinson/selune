# Hearth tooling: Gizmo configuration, buffers and contexts

## ADDED Requirements

### Requirement: HXT-056 Gizmo config defaults

When a gizmo config is created with default values, the Hearth gizmo module shall set it enabled with depth bias 0, the default render layers, line width 2, perspective scaling off, solid line style, no line joints and animation offset 0.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/config.rs:234`, `crates/bevy_gizmos/src/config.rs:273`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default gizmo config
- **WHEN** its fields are read
- **THEN** it is enabled, the line width is 2 and the style is solid

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default line width of 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-056 fails

### Requirement: HXT-057 Gizmo config store

When a gizmo config group is registered or inserted, the Hearth gizmo module shall store the gizmo config and the group value keyed by the group type, returned by typed and type-erased lookups and by iteration.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/config.rs:99`, `crates/bevy_gizmos/src/config.rs:194`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a store with a custom group inserted with line width 5
- **WHEN** the group config is read by type and by type id
- **THEN** both lookups give line width 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keys groups by name
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-057 fails

### Requirement: HXT-058 Unregistered config group lookup

If config or config_mut is called for a group that is not registered, then the Hearth gizmo module shall abort with an error naming the group and telling the caller to call init_gizmo_group.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/config.rs:120`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a store without group G
- **WHEN** config for G is called
- **THEN** it aborts with a message naming G

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns a default config
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-058 fails

### Requirement: HXT-059 Gizmo group initialisation

When init_gizmo_group runs for a group that is not yet initialised, the Hearth gizmo module shall register a default config, reserve a handle slot for the group in registration order, create its frame, fixed and swap storages and add its context and mesh update systems, and do nothing for a group already initialised.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/lib.rs:143`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app where groups A then B are initialised and A is initialised again
- **WHEN** the handle slots are listed
- **THEN** they are A then B, and A appears once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that appends a second slot for A
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-059 fails

### Requirement: HXT-060 Gizmo config insertion

When insert_gizmo_config is called with a group value and a config, the Hearth gizmo module shall initialise the group and replace its stored config and group value with the given ones.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/lib.rs:185`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app
- **WHEN** insert_gizmo_config is called for group G with enabled off
- **THEN** G is initialised and its config is disabled

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the default config
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-060 fails

### Requirement: HXT-061 Disabled groups discard draws

While the config of a gizmo group is disabled, the Hearth gizmo module shall discard every draw call made through the gizmo system parameter of that group.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/gizmos.rs:254`, `crates/bevy_gizmos/src/gizmos.rs:403`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a group with enabled off
- **WHEN** a system draws 3 lines
- **THEN** the frame storage of the group holds no positions

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that records lines of disabled groups
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-061 fails

### Requirement: HXT-062 Unregistered group parameter

If a system requests the gizmo system parameter of a group that is not registered, then the Hearth gizmo module shall fail parameter validation with a message naming the group.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/gizmos.rs:250`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a system that takes gizmos of group G without G initialised
- **WHEN** the schedule runs
- **THEN** the system is skipped with a validation error naming G

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that panics inside the system
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-062 fails

### Requirement: HXT-063 Immediate mode gizmos last one frame

When gizmo meshes update in the Last schedule, the Hearth gizmo module shall move the lines and strips collected for a group in that frame into the gizmo asset of the group and leave the frame storage empty.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/lib.rs:289`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a system that draws one line in frame 1 only
- **WHEN** frames 1 and 2 run
- **THEN** the group asset holds 2 list positions after frame 1 and none after frame 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps lines across frames
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-063 fails

### Requirement: HXT-064 Empty frames clear the group handle

If a gizmo group drew no lines and no strips in a frame, then the Hearth gizmo module shall clear the handle slot of that group for that frame.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/lib.rs:294`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a group that drew in frame 1 and not in frame 2
- **WHEN** frame 2 ends
- **THEN** the handle slot of the group is empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the old handle
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-064 fails

### Requirement: HXT-065 Fixed-step gizmo contexts

When gizmos are drawn in FixedMain, the Hearth gizmo module shall keep them from the end of that fixed step until the next run of the fixed main loop and add them to the lines of every frame rendered in between.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/lib.rs:222`, `crates/bevy_gizmos/src/lib.rs:272`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a FixedUpdate system that draws one line and a fixed loop that runs on frame 1 and not on frame 2
- **WHEN** frames 1 and 2 render
- **THEN** the line is in the group asset of both frames

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that clears fixed gizmos every frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-065 fails

### Requirement: HXT-066 Buffers without storage are dropped

If the storage of a gizmo group is absent when a gizmo buffer is applied, then the Hearth gizmo module shall clear the buffered lines and strips.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/gizmos.rs:353`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a buffer of group G with 4 positions and no storage for G
- **WHEN** the buffer is applied
- **THEN** the buffer is empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps growing the buffer
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-066 fails

### Requirement: HXT-067 Global gizmos

When lines are drawn into the global gizmo buffer outside any system, the Hearth gizmo module shall move them into the default group before the gizmo meshes update in the Last schedule of the same frame.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/global.rs:24`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** code outside systems draws a sphere through the global gizmo buffer
- **WHEN** the frame ends
- **THEN** the default group asset holds the sphere strips

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that flushes the global buffer one frame late
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-067 fails

### Requirement: HXT-068 Retained gizmo component

While an entity holds a gizmo component with a gizmo asset handle, the Hearth gizmo module shall draw the lines of that asset every frame with the line config and depth bias of the component, transformed by the global transform of the entity.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/retained.rs:67`, `crates/bevy_gizmos_render/src/retained.rs:22`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an entity with a gizmo asset of one line from 0 to X and a translation of (0, 1, 0)
- **WHEN** two frames render
- **THEN** the line from (0, 1, 0) to (1, 1, 0) is drawn in both frames

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the entity transform
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-068 fails

### Requirement: HXT-069 Debug colour from entity

The Hearth gizmo module shall derive the debug colour of an entity as the sequentially dispersed OKLCH colour of the entity index.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/lib.rs:361`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two entities with indices 0 and 1
- **WHEN** their debug colours are computed
- **THEN** they equal the sequentially dispersed OKLCH colours 0 and 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses a fixed colour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-069 fails

### Requirement: HXT-070 Gizmo plugin contents

When the gizmo plugin is added, the Hearth gizmo module shall register the gizmo asset, the gizmo handles resource and the default group and add the AABB, frustum, global and skinned mesh bounds gizmo plugins.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/lib.rs:107`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the gizmo plugin
- **WHEN** its resources are read
- **THEN** the config store holds the default group and the AABB group

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that omits the frustum plugin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-070 fails
