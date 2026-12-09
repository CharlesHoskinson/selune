# Hearth tooling: Gizmo line rendering

## ADDED Requirements

### Requirement: HXT-161 Gizmo render plugin pipelines

When the gizmo render plugin is added, the Hearth gizmo render module shall add the 2D line pipeline only when the sprite render plugin is present and the 3D line pipeline and transform gizmo meshes only when the PBR plugin is present, logging a warning naming the missing plugin otherwise.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/lib.rs:87`.

Bridge ops: OP-GL-LINES; bridge gaps: BG-01, BG-06, BG-11 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the gizmo render plugin and the PBR plugin but no sprite render plugin
- **WHEN** the app starts
- **THEN** the 3D pipeline exists, no 2D pipeline exists and one warning names the sprite render plugin

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds both pipelines unconditionally
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-161 fails

### Requirement: HXT-162 Gizmo uniform extraction

When gizmo data is extracted for an enabled group with a mesh handle, the Hearth gizmo render module shall build a line uniform with the line width, depth bias, joint resolution of the round joint or 0, animation offset and gap and line scales of a dashed style or 1 each, and log once a warning for a dashed gap or line scale of 0 or less.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/lib.rs:143`, `crates/bevy_gizmos_render/src/retained.rs:22`.

Bridge ops: OP-GL-LINES; bridge gaps: BG-01 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a group with a dashed style of gap scale 0 and line scale 2
- **WHEN** two frames are extracted
- **THEN** the uniform holds gap 0 and line 2 and one warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that warns every frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-162 fails

### Requirement: HXT-163 Line segments as instanced quads

When gizmo lines are drawn, the Hearth gizmo render module shall draw each list segment and each consecutive pair of strip points as one instance of a screen-space quad of the line width, skipping strip pairs that touch a NaN point and drawing nothing for fewer than 2 points.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/lib.rs:381`, `crates/bevy_gizmos_render/src/lib.rs:523`.

Bridge ops: OP-GL-LINES; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a strip of 3 points followed by its NaN separator and another strip of 2 points
- **WHEN** the frame renders
- **THEN** 3 visible segments are drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that joins the two strips
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-163 fails

### Requirement: HXT-164 Line joints

Where the line joint style is miter, round with n segments or bevel and a strip has more than 2 points, the Hearth gizmo render module shall draw one joint instance per inner strip point with 6, 3 times n or 3 vertices.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/lib.rs:505`.

Bridge ops: OP-GL-LINES; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a strip of 4 points with round joints of 8 segments
- **WHEN** the frame renders
- **THEN** 2 joint instances of 24 vertices are drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws joints on 2-point strips
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-164 fails

### Requirement: HXT-165 Line styles and perspective

The Hearth gizmo render module shall shade solid, dotted and dashed lines with the solid, dotted and dashed fragment programs, scale line width with distance where perspective is on, and use 16-byte uniform alignment on WebGL 2.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/pipeline_3d.rs:157`, `crates/bevy_gizmos_render/src/pipeline_3d.rs:148`.

Bridge ops: OP-GL-LINES; bridge gaps: BG-01 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a dashed group with perspective on
- **WHEN** the frame renders on WebGL 2
- **THEN** the dashed program with perspective scaling and 16-byte alignment is used

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws dashed lines solid
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-165 fails

### Requirement: HXT-166 Gizmo render layers and depth bias

The Hearth gizmo render module shall draw the gizmos of a group only in views whose render layers intersect the group render layers, with the group depth bias applied to their depth.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/pipeline_3d.rs:276`.

Bridge ops: OP-GL-LINES; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a group on render layer 1 and cameras on layers 0 and 1
- **WHEN** the frame renders
- **THEN** only the camera on layer 1 shows the gizmos

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws gizmos on every camera
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-166 fails

### Requirement: HXT-167 Transform gizmo meshes

Where the transform gizmo settings exist at startup, the Hearth gizmo render module shall spawn unlit meshes for the translate arrows, rotate rings, scale cubes and view handles in the axis colours, show only the handles of the current mode at the focused entity scaled by the camera distance times the screen scale factor, brighten the hovered or dragged handle by 1.4 per channel up to 1 and darken the other handles to 0.5 per channel during a drag.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/transform_gizmo_render.rs:80`, `crates/bevy_gizmos_render/src/transform_gizmo_render.rs:129`.

Bridge ops: OP-GL-LINES; bridge gaps: BG-06 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** translate mode with the X handle hovered
- **WHEN** one frame renders
- **THEN** the X arrow colour is the X colour times 1.4 capped at 1 and the rotate rings are hidden

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that shows all modes at once
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-167 fails
