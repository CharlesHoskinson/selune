# Hearth tooling: Gizmo line rendering

## ADDED Requirements

### Requirement: HXT-161 Gizmo render plugin pipelines

When the gizmo render plugin is added to an app with a render sub-app, the Hearth gizmo render module shall add the 2D line pipeline for a built sprite render feature whose plugin was added first, add the 3D line pipeline and transform gizmo meshes for a built PBR feature whose plugin was added first, and log a warning naming each plugin missing for a built feature.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/lib.rs:111`; `crates/bevy_gizmos_render/src/lib.rs:117`; `crates/bevy_gizmos_render/src/lib.rs:121`.

Bridge ops: OP-GL-LINES; bridge gaps: BG-01, BG-06, BG-11 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app built with both features that has the render sub-app and the PBR plugin but no sprite render plugin
- **WHEN** the gizmo render plugin is added and the app starts
- **THEN** the 3D pipeline and transform gizmo meshes exist, no 2D pipeline exists and one warning names the sprite render plugin

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds both pipelines unconditionally
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-161 fails

### Requirement: HXT-162 Gizmo uniform extraction

When gizmo data is extracted, the Hearth gizmo render module shall build, for each enabled group with a filled handle slot, a line uniform with an identity transform, the line width, depth bias, animation offset, round joint resolution or 0 and dashed gap and line scales or 1 each, and log each warning for a dashed gap or line scale of 0 or less at most once per process.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/lib.rs:157`; `crates/bevy_gizmos_render/src/lib.rs:168`; `crates/bevy_gizmos_render/src/lib.rs:184`; `crates/bevy_gizmos_render/src/lib.rs:196`.

Bridge ops: OP-GL-LINES; bridge gaps: BG-01 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group with a dashed style of gap scale 0 and line scale 2, and a disabled group, both with filled handle slots
- **WHEN** two frames are extracted
- **THEN** each frame holds one uniform, for the enabled group, with gap 0 and line 2, and one gap scale warning is logged in total

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that warns every frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-162 fails

### Requirement: HXT-163 Line segments as instanced quads

When gizmo lines are drawn, the Hearth gizmo render module shall draw a 6-vertex screen-space quad per instance, with the list position count divided by 2, rounded down, list instances and the strip position count minus 1 strip instances over the whole strip buffer, including pairs that touch the NaN ending each strip, and no instances from a buffer of fewer than 2 positions.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/lib.rs:407`; `crates/bevy_gizmos_render/src/lib.rs:424`; `crates/bevy_gizmos_render/src/lib.rs:429`; `crates/bevy_gizmos/src/gizmos.rs:937`.

Bridge ops: OP-GL-LINES; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a strip of 3 points and a strip of 2 points, so a strip buffer of 7 positions with a NaN after each strip
- **WHEN** the frame renders
- **THEN** 6 strip instances are drawn and exactly 3 of them have two finite endpoints

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops the NaN separators and joins the two strips
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-163 fails

### Requirement: HXT-164 Line joints

Where the line joint style is miter, bevel or round with n segments and the strip buffer holds at least 3 positions, the Hearth gizmo render module shall draw the strip position count minus 2 joint instances over consecutive position triples of the whole strip buffer, with 6, 3 or 3 times n vertices each.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/lib.rs:467`; `crates/bevy_gizmos_render/src/lib.rs:500`; `crates/bevy_gizmos_render/src/lib.rs:503`; `crates/bevy_gizmos_render/src/pipeline_3d.rs:401`.

Bridge ops: OP-GL-LINES; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a strip of 4 points, so a strip buffer of 5 positions, with round joints of 8 segments
- **WHEN** the frame renders
- **THEN** 3 joint instances of 24 vertices are drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws joints on a strip buffer of 2 positions
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-164 fails

### Requirement: HXT-165 Line styles and WebGL uniform alignment

The Hearth gizmo render module shall shade solid, dotted and dashed gizmo lines with the solid, dotted and dashed fragment programs in 2D and 3D, and, on WebGL 2 builds without the WebGPU feature, pad the line uniform with 8 bytes and enable 16-byte uniform alignment in the gizmo shaders.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/pipeline_3d.rs:148`; `crates/bevy_gizmos_render/src/pipeline_3d.rs:156`; `crates/bevy_gizmos_render/src/pipeline_3d.rs:196`; `crates/bevy_gizmos_render/src/pipeline_2d.rs:111`; `crates/bevy_gizmos_render/src/pipeline_2d.rs:121`; `crates/bevy_gizmos_render/src/lib.rs:236`; `crates/bevy_gizmos_render/src/lines.wesl:15`; `crates/bevy_gizmos_render/src/line_joints.wesl:11`.

Deviation from Bevy v0.20.1 (council ruling Q5-rule, fix): the line shader states that WebGL 2 structs must be 16-byte aligned (`crates/bevy_gizmos_render/src/lines.wesl:15`), and the 2D line pipelines and the 3D joint pipeline set the alignment def in both stages (`crates/bevy_gizmos_render/src/pipeline_2d.rs:111`, `crates/bevy_gizmos_render/src/pipeline_3d.rs:196`), but the 3D line pipeline sets it only in the fragment stage (`crates/bevy_gizmos_render/src/pipeline_3d.rs:148`), so its vertex stage reads the uniform without the padding field; Hearth uses the padded 16-byte layout in both stages of every gizmo line and joint program.

Bridge ops: OP-GL-LINES; bridge gaps: BG-01 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a dashed group
- **WHEN** the frame renders on a WebGL 2 build
- **THEN** the dashed fragment program with 16-byte alignment is used and the line uniform is 16-byte aligned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws dashed lines solid
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-165 fails

### Requirement: HXT-174 Line perspective

Where line perspective is on for a gizmo, the Hearth gizmo render module shall divide the screen width of its 3D joints by the clip w of the joint, use the perspective dot and dash phase in the fragment stage of its 3D lines, keep the screen width of 3D line segments unscaled, and ignore perspective for 2D gizmos.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/pipeline_3d.rs:150`; `crates/bevy_gizmos_render/src/pipeline_3d.rs:201`; `crates/bevy_gizmos_render/src/line_joints.wesl:63`; `crates/bevy_gizmos_render/src/lines.wesl:165`.

Known Bevy quirk (council ruling Q5c, copy-bevy): Bevy v0.20.1 adds the PERSPECTIVE shader def only to the fragment stage of the 3D line pipeline (`crates/bevy_gizmos_render/src/pipeline_3d.rs:150`), so the line vertex stage never takes its perspective branch (`crates/bevy_gizmos_render/src/lines.wesl:75`): the segment width is not divided by clip w and the dash phase comes from the non-perspective branch (`crates/bevy_gizmos_render/src/lines.wesl:92`), while the fragment stage uses that phase without multiplying it by the fragment w (`crates/bevy_gizmos_render/src/lines.wesl:165`) and the joint pipeline divides the joint width by clip w (`crates/bevy_gizmos_render/src/line_joints.wesl:63`). Hearth keeps this behaviour.

Bridge ops: OP-GL-LINES; bridge gaps: BG-01 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a 3D group with perspective on, round joints and a strip at distances 1 and 10 from the camera
- **WHEN** the frame renders
- **THEN** the joint at distance 10 is narrower on screen than the joint at distance 1 and the line segments keep the configured screen width

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that never adds the perspective variant
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-174 fails

### Requirement: HXT-166 Gizmo render layers and depth bias

The Hearth gizmo render module shall draw a gizmo only in views whose render layers, or layer 0 for a view without them, intersect the gizmo render layers, with a 3D depth of depth times 1 minus the bias b for b of 0 or more and depth times (w over depth minus epsilon) to the power minus b for negative b, and with no depth test or depth write in 2D.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/pipeline_3d.rs:306`; `crates/bevy_gizmos_render/src/pipeline_2d.rs:313`; `crates/bevy_gizmos_render/src/lines.wesl:128`; `crates/bevy_gizmos_render/src/pipeline_2d.rs:150`.

Bridge ops: OP-GL-LINES; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a group on render layer 1 and cameras with layer 0, layer 1 and no layers
- **WHEN** the frame renders
- **THEN** only the camera on layer 1 shows the gizmos

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws gizmos on every camera
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-166 fails

### Requirement: HXT-167 Transform gizmo meshes

Where the transform gizmo settings exist at startup, the Hearth gizmo render module shall spawn a hidden gizmo root with 18 hidden unlit double-sided handle meshes on render layer 15, namely translate shafts and cones, rotate rings and scale shafts and cubes per axis and a view circle, ring and cube, in the X, Y, Z and view colours, and an overlay 3D camera of order 1 on render layer 15.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/transform_gizmo_render.rs:84`; `crates/bevy_gizmos_render/src/transform_gizmo_render.rs:120`; `crates/bevy_gizmos_render/src/transform_gizmo_render.rs:233`; `crates/bevy_gizmos_render/src/transform_gizmo_render.rs:358`.

Bridge ops: OP-GL-LINES; bridge gaps: BG-06 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the transform gizmo settings
- **WHEN** startup runs
- **THEN** one hidden root has 7 translate, 4 rotate and 7 scale handles on layer 15, the X handles are sRGB (1, 0, 0.49) and one overlay camera of order 1 renders layer 15

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that spawns the handles on layer 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-167 fails

### Requirement: HXT-175 Transform gizmo placement

While the transform gizmo settings, state and materials exist, one focused entity exists and a gizmo camera resolves, the Hearth gizmo render module shall place the gizmo root at the focus with the gizmo space rotation and a uniform scale of camera distance times the screen scale factor, or 1 for a factor of 0 or less, show only the handles of the current mode, and copy the camera transform and viewport to the overlay camera.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/transform_gizmo_render.rs:440`; `crates/bevy_gizmos_render/src/transform_gizmo_render.rs:446`; `crates/bevy_gizmos_render/src/transform_gizmo_render.rs:464`.

Bridge ops: OP-GL-LINES; bridge gaps: BG-06 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** translate mode, a screen scale factor of 0.1 and a focus 20 units from the only camera
- **WHEN** one frame renders
- **THEN** the root has scale 2 at the focus, the translate handles are shown and the rotate and scale handles are hidden

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that shows all modes at once
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-175 fails

### Requirement: HXT-176 Transform gizmo hiding

If no single focused entity exists or no gizmo camera resolves, then the Hearth gizmo render module shall hide the transform gizmo root.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/transform_gizmo_render.rs:425`; `crates/bevy_gizmos_render/src/transform_gizmo_render.rs:430`; `crates/bevy_gizmos/src/transform_gizmo.rs:270`.

Bridge ops: OP-GL-LINES; bridge gaps: BG-06 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a focused entity and two cameras, neither marked as the gizmo camera
- **WHEN** one frame renders
- **THEN** the gizmo root is hidden

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses the first camera found
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-176 fails

### Requirement: HXT-177 Transform gizmo handle colours

While the transform gizmo is shown, the Hearth gizmo render module shall colour the handles of the dragged axis, or of the hovered axis without an active drag, with their axis sRGB channels times 1.4 capped at 1, colour the other handles with their axis sRGB channels times 0.5 and alpha 1 during an active drag, and give all other handles their axis colour.

Source: Bevy v0.20.1 `crates/bevy_gizmos_render/src/transform_gizmo_render.rs:132`; `crates/bevy_gizmos_render/src/transform_gizmo_render.rs:142`; `crates/bevy_gizmos_render/src/transform_gizmo_render.rs:472`.

Bridge ops: OP-GL-LINES; bridge gaps: BG-06 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** translate mode with the X handle hovered and no drag
- **WHEN** one frame renders
- **THEN** the X handles are sRGB (1, 0, 0.686) and the Y handles keep sRGB (0, 1, 0.49)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that darkens the other handles without a drag
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-177 fails
