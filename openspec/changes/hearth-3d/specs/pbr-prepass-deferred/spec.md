# Hearth 3D: Prepass and deferred lighting

## ADDED Requirements

### Requirement: HTD-080 Prepass outputs

While a camera holds depth, normal, motion vector or deferred prepass components, the Hearth PBR renderer shall render opaque and alpha-masked meshes before the main pass into the matching depth, normal, motion vector and deferred textures.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/prepass/mod.rs:109`, `crates/bevy_pbr/src/prepass/mod.rs:1300`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-02, BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with depth and normal prepasses and one cube
- **WHEN** the frame renders
- **THEN** the normal texture holds the cube normals and the depth texture its depth

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes no normals
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-080 fails

### Requirement: HTD-081 Motion vectors from previous transforms

When a motion vector prepass runs, the Hearth PBR renderer shall compute each fragment's motion from the mesh's previous global transform, the previous view matrices and the previous temporal jitter, all recorded at the end of the previous frame.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/prepass/mod.rs:196`, `crates/bevy_pbr/src/prepass/mod.rs:220`, `crates/bevy_pbr/src/prepass/mod.rs:227`, `crates/bevy_pbr/src/prepass/mod.rs:826`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-02, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a cube that moves 1 unit right between frames and a static camera
- **WHEN** the second frame motion vectors are read
- **THEN** the cube pixels hold a motion of one unit projected to screen space

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses the current transform as previous
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-081 fails

### Requirement: HTD-082 Deferred lighting pass

While a camera uses deferred rendering, the Hearth PBR renderer shall shade each G-buffer pixel in a full-screen lighting pass restricted by depth test to pixels whose deferred lighting pass id equals the pass id, which defaults to 1.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/deferred/mod.rs:32`, `crates/bevy_pbr/src/deferred/mod.rs:34`, `crates/bevy_pbr/src/deferred/mod.rs:123`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-02, BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a deferred camera and two materials with pass ids 1 and 2
- **WHEN** the deferred lighting pass for id 1 runs
- **THEN** only pixels of the first material are shaded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that shades all pixels
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-082 fails

### Requirement: HTD-083 Skip deferred lighting

While a camera holds the skip-deferred-lighting component, the Hearth PBR renderer shall leave the deferred lighting pass out for that camera.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/deferred/mod.rs:473`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a deferred camera with the skip component
- **WHEN** the frame renders
- **THEN** no deferred lighting draw is recorded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that runs the pass
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-083 fails
