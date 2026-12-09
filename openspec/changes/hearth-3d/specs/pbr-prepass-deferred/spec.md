# Hearth 3D: Prepass and deferred lighting

## ADDED Requirements

### Requirement: HTD-080 Prepass outputs

While a camera holds depth, normal, motion vector or deferred prepass components, the Hearth PBR renderer shall render each visible mesh whose material has the prepass enabled, an opaque, alpha-to-coverage or mask alpha mode and no view transmission read, in the prepass before the main pass, into the matching depth, normal, motion vector and deferred textures, with normals stored as the world normal times 0.5 plus 0.5.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/prepass/mod.rs:916`, `crates/bevy_pbr/src/prepass/mod.rs:1126`, `crates/bevy_pbr/src/prepass/mod.rs:1139`, `crates/bevy_pbr/src/prepass/mod.rs:1300`, `crates/bevy_pbr/src/prepass/prepass.wesl:181`, `crates/bevy_core_pipeline/src/core_3d/mod.rs:155`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-02, BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with depth and normal prepasses and one cube
- **WHEN** the frame renders
- **THEN** the normal texture holds the cube normals encoded as normal times 0.5 plus 0.5, so a +Y face reads 0.5, 1, 0.5, and the depth texture holds its depth

#### Scenario: Blended material

- **GIVEN** a camera with a depth prepass and a cube with an alpha blend material
- **WHEN** the frame renders
- **THEN** the cube is in no prepass phase

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes no normals
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-080 fails

### Requirement: HTD-081 Motion vectors from previous transforms

When a motion vector prepass runs, the Hearth PBR renderer shall write each fragment motion as its current clip position minus its previous clip position, both from the unjittered view projection, using the mesh previous global transform captured in PreUpdate from the last frame on frames with an active 3D camera or shadow view, scaled by 0.5 in x and -0.5 in y.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/prepass/mod.rs:132`, `crates/bevy_pbr/src/prepass/mod.rs:196`, `crates/bevy_pbr/src/prepass/mod.rs:227`, `crates/bevy_pbr/src/prepass/mod.rs:236`, `crates/bevy_pbr/src/prepass/mod.rs:783`, `crates/bevy_pbr/src/prepass/prepass.wesl:187`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-02, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a cube that moves right between frames under a static camera
- **WHEN** the second frame motion vectors are read
- **THEN** the cube pixels hold 0.5 times the clip-space x shift and 0 in y

#### Scenario: New mesh

- **GIVEN** a mesh spawned this frame
- **WHEN** its first motion vectors are read
- **THEN** its previous transform equals its current one, so a static camera gives zero motion

#### Scenario: No active camera

- **GIVEN** a mesh that moves on a frame where no 3D camera or shadow view is active
- **WHEN** PreUpdate runs on that frame
- **THEN** the mesh previous global transform is not updated

#### Scenario: Temporal jitter

- **GIVEN** a static scene under a camera with temporal jitter that changes between frames
- **WHEN** motion vectors are read
- **THEN** they are zero, because both sides use the unjittered matrices; the previous jitter only re-jitters the previous clip matrices

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses the current transform as previous
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-081 fails

### Requirement: HTD-082 Deferred lighting pass

While a camera uses deferred rendering, the Hearth PBR renderer shall shade each G-buffer pixel in a full-screen lighting pass restricted by an equal depth test to pixels whose material deferred lighting pass id equals that camera's own pass id, which defaults to 1.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/deferred/mod.rs:34`, `crates/bevy_pbr/src/deferred/mod.rs:123`, `crates/bevy_pbr/src/deferred/mod.rs:147`, `crates/bevy_pbr/src/deferred/mod.rs:372`, `crates/bevy_pbr/src/deferred/mod.rs:412`, `crates/bevy_pbr/src/deferred/deferred_lighting.wesl:43`, `crates/bevy_pbr/src/deferred/deferred_lighting.wesl:54`, `crates/bevy_pbr/src/pbr_material.rs:787`, `crates/bevy_core_pipeline/src/deferred/copy_deferred_lighting_id.wesl:15`.

Deviation from Bevy v0.20.1: each deferred camera binds its own pass id (per-view uniform or dynamic offset); Bevy binds the whole component uniform buffer at offset 0 with no dynamic offset, so every camera reads the first camera's id (council Q6d/D15), citing crates/bevy_pbr/src/deferred/mod.rs:186.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-02, BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a deferred camera and two materials with pass ids 1 and 2
- **WHEN** the deferred lighting pass for id 1 runs
- **THEN** only pixels of the first material are shaded

#### Scenario: Default id

- **GIVEN** a camera with a deferred prepass and no pass id component
- **WHEN** the frame updates
- **THEN** the camera receives pass id 1, drawn at depth 1 over 255 with an equal depth compare

#### Scenario: Two deferred cameras with distinct pass ids

- **GIVEN** two deferred cameras with pass ids 1 and 2 over the same scene, holding materials with pass ids 1 and 2
- **WHEN** the frame renders
- **THEN** the first camera shades only material 1 pixels and the second camera shades only material 2 pixels, not the first camera's id

#### Scenario: WebGL2 depth source

- **GIVEN** a deferred camera where the render backend is WebGL2
- **WHEN** the lighting pass reconstructs fragment depth
- **THEN** it unpacks depth from the G-buffer blue channel instead of reading the depth prepass texture

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that shades all pixels
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-082 fails

### Requirement: HTD-083 Skip deferred lighting

While the render world camera entity holds the skip-deferred-lighting component, the Hearth PBR renderer shall remove that camera deferred lighting pipeline and leave the deferred lighting pass out for that camera.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/deferred/mod.rs:443`, `crates/bevy_pbr/src/deferred/mod.rs:471`, `crates/bevy_pbr/src/deferred/mod.rs:473`, `crates/bevy_pbr/src/deferred/mod.rs:123`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a deferred camera with the skip component on its render world entity
- **WHEN** the frame renders
- **THEN** no deferred lighting draw is recorded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that runs the pass
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-083 fails
