# Hearth tooling: Bounds, frustum and transform gizmos

## ADDED Requirements

### Requirement: HXT-088 Bounding box gizmos

The Hearth gizmo module shall draw, at its global transform, the AABB of every entity whose view visibility is present and true and that has a show-AABB component, and also, with draw_all set in the AABB gizmo group, of every other such visible entity with an AABB, in the component colour, else the group default colour, else the debug colour of the entity.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/aabb.rs:80`; `crates/bevy_gizmos/src/aabb.rs:100`; `crates/bevy_gizmos/src/aabb.rs:113`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** three entities with AABBs and global transforms, one visible with a show-AABB component without colour, one visible without it, one hidden with a show-AABB component, and no default colour
- **WHEN** one frame runs with draw_all off
- **THEN** one box is drawn, for the visible shown entity, in the debug colour of that entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws shown entities whose view visibility is false
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-088 fails

### Requirement: HXT-089 Frustum gizmos

The Hearth gizmo module shall draw the 12 edges of the frustum of every entity with a show-frustum component, and also, with draw_all set in the frustum gizmo group, of every other entity with a frustum, without a visibility check, skipping a frustum whose corners are undefined, using the same colour priority as AABB gizmos.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/frustum.rs:109`; `crates/bevy_gizmos/src/frustum.rs:123`; `crates/bevy_gizmos/src/frustum.rs:134`; `crates/bevy_shape/src/view_frustum.rs:73`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera entity with a show-frustum component
- **WHEN** one frame runs with draw_all off
- **THEN** the 12 edges of its frustum are drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws only the near plane
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-089 fails

### Requirement: HXT-090 Skinned mesh bound gizmos

The Hearth gizmo module shall draw, for every skinned mesh entity with dynamic skinned mesh bounds and a show component, and also, with draw_all set in the skinned mesh bounds gizmo group, for every other such entity, each joint AABB stored in its loaded mesh asset, placed by the joint global transform times the joint inverse bindpose and skipping joints that lack either, in the component colour or else the group default colour, white by default.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/skinned_mesh_bounds.rs:94`; `crates/bevy_gizmos/src/skinned_mesh_bounds.rs:126`; `crates/bevy_gizmos/src/skinned_mesh_bounds.rs:155`; `crates/bevy_gizmos/src/skinned_mesh_bounds.rs:66`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a skinned mesh with dynamic bounds, a loaded mesh asset with joint bounds, loaded inverse bindposes and a show component without colour
- **WHEN** one frame runs
- **THEN** its joint bounds are drawn in white

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses the debug entity colour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-090 fails

### Requirement: HXT-091 Transform gizmo settings

When the transform gizmo plugin is added, the Hearth gizmo module shall create transform gizmo settings with translate mode, world space, axis length 1, ring radius 1, hit distance 35 pixels, no snapping, cursor confinement on, screen scale factor 0.1 and scale sensitivity 1, and run the drag system before and the hover system after transform propagation in PostUpdate.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/transform_gizmo.rs:164`; `crates/bevy_gizmos/src/transform_gizmo.rs:232`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the transform gizmo plugin
- **WHEN** its settings are read
- **THEN** the mode is translate and the hit distance is 35

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with hit distance 10
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-091 fails

### Requirement: HXT-092 Transform gizmo space

The Hearth gizmo module shall orient the transform gizmo by the world axes in world space and by the rotation of the focused entity in local space, using local space in scale mode whatever the chosen space.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/transform_gizmo.rs:755`; `crates/bevy_gizmos/src/transform_gizmo.rs:764`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** settings with world space and scale mode, and a focus entity rotated 90 degrees about Y
- **WHEN** the gizmo rotation is computed
- **THEN** it equals the entity rotation

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses world space in scale mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-092 fails

### Requirement: HXT-093 Transform gizmo hover

While no drag is active and one focused entity, a camera and the cursor exist, the Hearth gizmo module shall mark as hovered the handle nearest the cursor in pixels below the hit distance, using the axis segments in translate and scale mode, the 64-sample axis rings in rotate mode and the view handle, scaled by camera distance times a positive screen scale factor, keeping the first of X, Y, Z on ties and an axis over the view handle at equal distance, else none.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/transform_gizmo.rs:296`; `crates/bevy_gizmos/src/transform_gizmo.rs:316`; `crates/bevy_gizmos/src/transform_gizmo.rs:354`; `crates/bevy_gizmos/src/transform_gizmo.rs:401`; `crates/bevy_gizmos/src/transform_gizmo.rs:725`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a focused entity in translate mode and the cursor 10 pixels from the projected X axis segment and 50 pixels from the other handles
- **WHEN** the hover system runs
- **THEN** the X axis is hovered

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that hovers the first axis under the threshold
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-093 fails

### Requirement: HXT-094 Transform gizmo camera choice

The Hearth gizmo module shall resolve the camera of each of the hover and drag systems to the first camera with a transform gizmo camera component, with one warning per system for two or more marked cameras, else the only camera, else no camera, which skips that system run, with one warning per system for two or more cameras none of which is marked.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/transform_gizmo.rs:259`; `crates/bevy_gizmos/src/transform_gizmo.rs:269`; `crates/bevy_gizmos/src/transform_gizmo.rs:305`; `crates/bevy_gizmos/src/transform_gizmo.rs:418`; `crates/bevy_utils/src/once.rs:28`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two cameras, neither marked, and a focused entity
- **WHEN** the hover system runs twice
- **THEN** no axis is hovered and the hover system logs one warning

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that picks the first unmarked camera
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-094 fails

### Requirement: HXT-095 Transform gizmo translation drag

While a translate drag started by pressing the left mouse button over a hovered handle is active and the button stays pressed, the Hearth gizmo module shall set the focused entity translation to its drag-start translation plus the cursor ray movement projected onto the dragged axis with that distance rounded to any set translation snap increment, or for the view handle plus the movement in the camera-facing plane with each component of the result rounded to the increment.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/transform_gizmo.rs:427`; `crates/bevy_gizmos/src/transform_gizmo.rs:521`; `crates/bevy_gizmos/src/transform_gizmo.rs:537`; `crates/bevy_gizmos/src/transform_gizmo.rs:540`; `crates/bevy_gizmos/src/transform_gizmo.rs:675`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a focused entity at (0.1, 0, 0) with no parent, the X axis hovered and translation snap 0.5
- **WHEN** the drag moves the cursor ray hit 1.3 units along X
- **THEN** the entity translation is (1.6, 0, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that rounds the absolute X position to the increment
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-095 fails

### Requirement: HXT-096 Transform gizmo rotation drag

While a rotate drag is active and the left mouse button stays pressed, the Hearth gizmo module shall set the focused entity rotation to the drag-start rotation premultiplied by a rotation around the dragged axis, or the camera forward axis for the view ring, by the signed angle from the drag-start to the current cursor direction in the plane through the gizmo origin, rounded to any set rotation snap increment in radians.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/transform_gizmo.rs:549`; `crates/bevy_gizmos/src/transform_gizmo.rs:563`; `crates/bevy_gizmos/src/transform_gizmo.rs:564`; `crates/bevy_gizmos/src/transform_gizmo.rs:569`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a rotate drag on the Y axis with a 15 degree snap
- **WHEN** the cursor sweeps 40 degrees
- **THEN** the entity is rotated 45 degrees about Y

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that applies the raw angle when snap is set
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-096 fails

### Requirement: HXT-097 Transform gizmo scale drag

While a scale drag is active and the left mouse button stays pressed, the Hearth gizmo module shall scale the drag-start scale of the dragged axis by 1 plus the sensitivity times the start-relative change of the projected cursor distance, or all axes by e to the view-handle drag distance times the sensitivity, keep changed components at 0.01 or more before any snap, and with a scale snap round the dragged axis, or every axis to the rounded X for the view handle, to at least the increment.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/transform_gizmo.rs:591`; `crates/bevy_gizmos/src/transform_gizmo.rs:595`; `crates/bevy_gizmos/src/transform_gizmo.rs:602`; `crates/bevy_gizmos/src/transform_gizmo.rs:606`; `crates/bevy_gizmos/src/transform_gizmo.rs:623`; `crates/bevy_gizmos/src/transform_gizmo.rs:637`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a scale drag on X with scale snap 0.25, sensitivity 1 and start scale 1
- **WHEN** the cursor moves to 0.05 of the start distance
- **THEN** the X scale is 0.25 and the Y and Z scales stay 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that allows scale 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-097 fails

### Requirement: HXT-098 Cursor confinement during drags

Where cursor confinement is on, when a transform gizmo drag starts, the Hearth gizmo module shall save the primary window cursor grab mode and set it to confined, and restore the saved mode on the first later drag system run that resolves a camera and a cursor position and finds the left mouse button not pressed.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/transform_gizmo.rs:418`; `crates/bevy_gizmos/src/transform_gizmo.rs:422`; `crates/bevy_gizmos/src/transform_gizmo.rs:481`; `crates/bevy_gizmos/src/transform_gizmo.rs:651`.

Bridge ops: OP-INPUT; bridge gaps: BG-03 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** confinement on and grab mode none
- **WHEN** a drag starts and ends
- **THEN** the grab mode is confined during the drag and none after it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that does not restore the grab mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-098 fails
