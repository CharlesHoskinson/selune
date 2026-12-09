# Hearth tooling: Gizmo configuration, buffers and contexts

## ADDED Requirements

### Requirement: HXT-056 Gizmo config defaults

When a gizmo config is created with default values, the Hearth gizmo module shall set it enabled with depth bias 0, render layers holding only layer 0, line width 2, perspective scaling off, solid line style, no line joints and animation offset 0.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/config.rs:237`; `crates/bevy_gizmos/src/config.rs:276`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default gizmo config
- **WHEN** its fields are read
- **THEN** it is enabled, the depth bias is 0, the render layers hold only layer 0, the line width is 2, perspective is off, the style is solid, joints are none and the animation offset is 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default line width of 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-056 fails

### Requirement: HXT-057 Gizmo config store

When a gizmo config group is registered or inserted, the Hearth gizmo module shall store the gizmo config and the group value keyed by the group type, replacing any earlier pair for that type, and return them by typed and type-erased lookups, which give nothing for an absent type and by iteration.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/config.rs:108`; `crates/bevy_gizmos/src/config.rs:134`; `crates/bevy_gizmos/src/config.rs:179`; `crates/bevy_gizmos/src/config.rs:196`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a store where a custom group is inserted with line width 3 and then again with line width 5
- **WHEN** the group config is read by type and by type id, and an uninserted group is read by type
- **THEN** both lookups give line width 5 and the uninserted lookup gives nothing

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the first inserted config
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-057 fails

### Requirement: HXT-058 Unregistered config group lookup

If config or config_mut is called for a group that is not in the config store, then the Hearth gizmo module shall abort with an error naming the group type path and telling the caller to call init_gizmo_group.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/config.rs:122`; `crates/bevy_gizmos/src/config.rs:159`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a store without group G
- **WHEN** config and then config_mut for G are called
- **THEN** each call aborts with a message naming G and init_gizmo_group

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns a default config
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-058 fails

### Requirement: HXT-059 Gizmo group initialisation

When init_gizmo_group is called for a group without a frame storage, the Hearth gizmo module shall store a default config and group value for it, replacing any stored pair, append an empty handle slot in registration order, create its frame, fixed and fixed swap storages and add its fixed context and mesh update systems, and do nothing for a group that already has one.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/lib.rs:144`; `crates/bevy_gizmos/src/lib.rs:150`; `crates/bevy_gizmos/src/lib.rs:154`; `crates/bevy_gizmos/src/lib.rs:159`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app where groups A then B are initialised, the line width of A is set to 5 and A is initialised again
- **WHEN** the handle slots and the config of A are read
- **THEN** the slots are A then B, each empty, A appears once and its line width is still 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that re-registers a default config for A on the second call
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-059 fails

### Requirement: HXT-060 Gizmo config insertion

When insert_gizmo_config is called with a group value and a config, the Hearth gizmo module shall run init_gizmo_group for the group and then replace its stored config and group value with the given ones.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/lib.rs:190`; `crates/bevy_gizmos/src/lib.rs:194`.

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

While the config of a gizmo group was disabled when a system fetched the gizmo system parameter of that group, the Hearth gizmo module shall make every drawing method of that parameter return without recording anything for that system run.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/gizmos.rs:254`; `crates/bevy_gizmos/src/gizmos.rs:404`; `crates/bevy_gizmos/src/gizmos.rs:502`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a group with enabled off
- **WHEN** a system draws 3 lines and one line strip
- **THEN** the frame storage of the group holds no positions

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that records lines of disabled groups
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-061 fails

### Requirement: HXT-062 Unregistered group parameter

If a system requests the gizmo system parameter of a group whose config is not in the config store, then the Hearth gizmo module shall fail parameter validation with a non-skip error naming the group and init_gizmo_group, so the system does not run and the error goes to the error handler, which panics by default.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/gizmos.rs:250`; `crates/bevy_ecs/src/system/system_param.rs:2793`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a system that takes gizmos of group G without G initialised and a recording error handler
- **WHEN** the schedule runs
- **THEN** the system body does not run and the handler receives one validation error, not marked skipped, naming G

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips the system silently
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-062 fails

### Requirement: HXT-063 Immediate mode gizmos last one frame

When gizmo meshes update in the Last schedule and the frame storage of a group holds list or strip positions, the Hearth gizmo module shall move all its positions and colours into the gizmo asset of the group handle slot, or, for an empty slot, into a new enabled asset stored in that slot, and leave the frame storage empty.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/lib.rs:175`; `crates/bevy_gizmos/src/lib.rs:296`; `crates/bevy_gizmos/src/lib.rs:300`; `crates/bevy_gizmos/src/lib.rs:317`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a system that draws one line in frame 1 and two lines in frame 2
- **WHEN** frames 1 and 2 run
- **THEN** after frame 1 the group asset holds 2 list positions, after frame 2 the same asset holds 4 list positions, and the frame storage is empty after each frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that appends to the asset and keeps lines across frames
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-063 fails

### Requirement: HXT-064 Empty frames clear the group handle

If the frame storage of a gizmo group holds no list and no strip positions when gizmo meshes update, then the Hearth gizmo module shall empty the handle slot of that group for that frame, keeping the slot at its registration position.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/lib.rs:294`; `crates/bevy_gizmos/src/lib.rs:295`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** groups A then B where A drew in frame 1 and not in frame 2
- **WHEN** frame 2 ends
- **THEN** the handle slot of A is empty and the slots are still A then B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the old handle
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-064 fails

### Requirement: HXT-065 Fixed-step gizmo contexts

When a fixed step runs, the Hearth gizmo module shall clear the fixed storage of each group at FixedFirst, move the gizmos drawn in that step into it at FixedLast with the frame storage swapped out around the fixed loop, and append the fixed storage to the frame storage before gizmo meshes update in each frame up to the next fixed step.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/lib.rs:229`; `crates/bevy_gizmos/src/lib.rs:244`; `crates/bevy_gizmos/src/lib.rs:256`; `crates/bevy_gizmos/src/lib.rs:266`; `crates/bevy_gizmos/src/lib.rs:279`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a FixedUpdate system that draws line A in the first fixed step and line B in the second, with 2 fixed steps in frame 1 and none in frame 2
- **WHEN** frames 1 and 2 render
- **THEN** the group asset holds only line B in both frames

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that clears fixed gizmos every frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-065 fails

### Requirement: HXT-066 Buffers without storage are dropped

If the storage of a gizmo group is absent when a gizmo buffer is applied, then the Hearth gizmo module shall clear the buffered lines and strips.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/gizmos.rs:345`; `crates/bevy_gizmos/src/gizmos.rs:353`.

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

When lines are drawn into the global gizmo buffer, the Hearth gizmo module shall take everything in that buffer in the Last schedule before gizmo meshes update and append it to the frame storage of the default group without checking whether the default group is enabled.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/global.rs:20`; `crates/bevy_gizmos/src/global.rs:29`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** code outside systems draws a sphere through the global gizmo buffer
- **WHEN** the frame ends
- **THEN** the default group asset holds the sphere strips and the global buffer is empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that flushes the global buffer one frame late
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-067 fails

### Requirement: HXT-068 Retained gizmo component

Where the PBR or sprite render feature is built, while an entity holds a gizmo component, the Hearth gizmo module shall extract it every frame for drawing with the gizmo asset of its handle, its line config and depth bias, the entity global transform as world-from-local and the entity render layers or else layer 0, independent of any gizmo group config.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/lib.rs:108`; `crates/bevy_gizmos_render/src/retained.rs:35`; `crates/bevy_gizmos_render/src/retained.rs:60`; `crates/bevy_gizmos_render/src/retained.rs:70`; `crates/bevy_gizmos_render/src/retained.rs:75`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an entity with a gizmo asset of one line from 0 to X, a translation of (0, 1, 0) and the default group disabled
- **WHEN** two frames render
- **THEN** the line from (0, 1, 0) to (1, 1, 0) is drawn in both frames

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the entity transform
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-068 fails

### Requirement: HXT-069 Debug colour from entity

The Hearth gizmo module shall derive the debug colour of an entity as the OKLCH colour with lightness 0.75, chroma 0.1, alpha 1 and hue equal to the entity index times 2654435769 with 32-bit wrapping, times 360 divided by 4294967295 degrees.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/lib.rs:362`; `crates/bevy_color/src/oklcha.rs:102`; `crates/bevy_color/src/oklcha.rs:103`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two entities with indices 0 and 1
- **WHEN** their debug colours are computed
- **THEN** both have lightness 0.75 and chroma 0.1, and their hues are 0 and about 222.49 degrees

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses a fixed colour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-069 fails

### Requirement: HXT-070 Gizmo plugin contents

When the gizmo plugin is added, the Hearth gizmo module shall register the gizmo asset, the gizmo handles resource and the default group, add the AABB, frustum and global gizmo plugins, and add the skinned mesh bounds gizmo plugin only where the mesh feature is built.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/lib.rs:109`; `crates/bevy_gizmos/src/lib.rs:114`; `crates/bevy_gizmos/src/lib.rs:121`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the gizmo plugin built with the mesh feature
- **WHEN** its resources are read
- **THEN** the config store holds the default, AABB, frustum and skinned mesh bounds groups

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that omits the frustum plugin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-070 fails
