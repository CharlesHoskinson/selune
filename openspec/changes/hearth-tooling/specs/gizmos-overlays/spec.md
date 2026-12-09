# Hearth tooling: Bounds, frustum and transform gizmos

## ADDED Requirements

### Requirement: HXT-088 Bounding box gizmos

When the AABB gizmo group has draw_all set, the Hearth gizmo module shall draw the AABB of every entity with an AABB, and otherwise only of entities with a show-AABB component, in the component colour, else the group default colour, else the debug colour of the entity.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/aabb.rs:70`, `crates/bevy_gizmos/src/aabb.rs:93`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two entities with AABBs, one with a show-AABB component without colour, and no default colour
- **WHEN** one frame runs with draw_all off
- **THEN** one box is drawn in the debug colour of that entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws every AABB with draw_all off
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-088 fails

### Requirement: HXT-089 Frustum gizmos

When the frustum gizmo group has draw_all set, the Hearth gizmo module shall draw the frustum of every entity with a frustum, and otherwise only of entities with a show-frustum component, using the same colour priority as AABB gizmos.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/frustum.rs:105`, `crates/bevy_gizmos/src/frustum.rs:133`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera entity with a show-frustum component
- **WHEN** one frame runs
- **THEN** the 12 edges of its frustum are drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws only the near plane
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-089 fails

### Requirement: HXT-090 Skinned mesh bound gizmos

When the skinned mesh bounds gizmo group has draw_all set, the Hearth gizmo module shall draw the per-joint bounds of every skinned mesh, and otherwise only of meshes with a show component, in the component colour or else the group default colour, white by default.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/skinned_mesh_bounds.rs:115`, `crates/bevy_gizmos/src/skinned_mesh_bounds.rs:66`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a skinned mesh with a show component without colour
- **WHEN** one frame runs
- **THEN** its joint bounds are drawn in white

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses the debug entity colour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-090 fails

### Requirement: HXT-091 Transform gizmo settings

When the transform gizmo plugin is added, the Hearth gizmo module shall create transform gizmo settings with translate mode, world space, axis length 1, ring radius 1, hit distance 35 pixels, no snapping, cursor confinement on, screen scale factor 0.1 and scale sensitivity 1, and run the drag system before and the hover system after transform propagation in PostUpdate.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/transform_gizmo.rs:164`, `crates/bevy_gizmos/src/transform_gizmo.rs:232`.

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

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/transform_gizmo.rs:755`, `crates/bevy_gizmos/src/transform_gizmo.rs:764`.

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

While no drag is active, the Hearth gizmo module shall mark as hovered the handle with the smallest screen distance from the cursor below the hit distance, among the axis segments, the axis rings sampled at 64 points and the view handle, preferring an axis over the view handle at equal distance.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/transform_gizmo.rs:288`, `crates/bevy_gizmos/src/transform_gizmo.rs:706`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a focused entity in translate mode and the cursor 10 pixels from the projected X axis segment and 50 pixels from the others
- **WHEN** the hover system runs
- **THEN** the X axis is hovered

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that hovers the first axis under the threshold
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-093 fails

### Requirement: HXT-094 Transform gizmo camera choice

The Hearth gizmo module shall use the first camera with a transform gizmo camera component, or else the only camera, and skip hover and drag with a single warning for several cameras of which none is marked.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/transform_gizmo.rs:257`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two cameras and neither marked
- **WHEN** the hover system runs twice
- **THEN** no axis is hovered and one warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that picks the first unmarked camera
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-094 fails

### Requirement: HXT-095 Transform gizmo translation drag

When the primary button is pressed over a hovered axis and the cursor moves, the Hearth gizmo module shall translate the focused entity by the cursor ray movement projected onto the axis, or onto the camera-facing plane for the view handle, rounded to the set translation snap increment.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/transform_gizmo.rs:408`, `crates/bevy_gizmos/src/transform_gizmo.rs:675`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a focused entity at the origin, the X axis hovered and translation snap 0.5
- **WHEN** the drag moves the cursor ray hit 1.3 units along X
- **THEN** the entity translation is (1.5, 0, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the snap increment
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-095 fails

### Requirement: HXT-096 Transform gizmo rotation drag

While a rotate drag is active, the Hearth gizmo module shall rotate the start rotation of the focused entity about the dragged axis by the signed angle between the start and current cursor directions in the rotation plane, rounded to the set rotation snap increment.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/transform_gizmo.rs:564`.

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

While a scale drag is active, the Hearth gizmo module shall scale the dragged axis by the ratio of the current and start distances along the axis, or all axes by the exponential of the view-handle drag times the sensitivity, keep every scale component at 0.01 or more, and round to the set scale snap increment with the increment as minimum.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/transform_gizmo.rs:61`, `crates/bevy_gizmos/src/transform_gizmo.rs:602`.

Bridge ops: OP-INPUT; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a scale drag on X with scale snap 0.25 from scale 1
- **WHEN** the cursor moves to 0.05 of the start distance
- **THEN** the X scale is 0.25

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that allows scale 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-097 fails

### Requirement: HXT-098 Cursor confinement during drags

Where cursor confinement is on, the Hearth gizmo module shall save the cursor grab mode and request confined grab mode at the start of a transform gizmo drag and restore the saved mode at the release of the primary button.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/transform_gizmo.rs:483`.

Bridge ops: OP-INPUT; bridge gaps: BG-03 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** confinement on and grab mode none
- **WHEN** a drag starts and ends
- **THEN** the grab mode is confined during the drag and none after it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that does not restore the grab mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-098 fails
