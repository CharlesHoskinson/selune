# Hearth 3D: Fog, volumetrics and screen-space effects

## ADDED Requirements

### Requirement: HTD-084 Distance fog defaults

When distance fog is created with default values, the Hearth PBR renderer shall use white fog with linear falloff from 0 to 100, no directional light colour and a directional light exponent of 8.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/fog.rs:56`, `crates/bevy_pbr/src/fog.rs:469`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default distance fog
- **WHEN** its fields are read
- **THEN** the falloff is Linear from 0 to 100

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default end of 1000
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-084 fails

### Requirement: HTD-085 Fog from visibility

When fog falloff is built from a visibility distance, the Hearth PBR renderer shall use exponential density equal to minus the natural logarithm of the contrast threshold divided by the visibility, with a default threshold of 0.05.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/fog.rs:313`, `crates/bevy_pbr/src/fog.rs:322`, `crates/bevy_pbr/src/fog.rs:437`, `crates/bevy_pbr/src/fog.rs:464`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a visibility of 100
- **WHEN** falloff is built from it
- **THEN** the density equals ln(20) / 100

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses ln(0.05) / 100
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-085 fails

### Requirement: HTD-086 Squared and colour fog from visibility

When fog falloff is built from a visibility distance with the squared or colour variants, the Hearth PBR renderer shall produce exponential-squared density or per-channel extinction and inscattering derived from the same contrast threshold rule.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/fog.rs:330`, `crates/bevy_pbr/src/fog.rs:339`, `crates/bevy_pbr/src/fog.rs:351`, `crates/bevy_pbr/src/fog.rs:371`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a visibility of 100 for the squared variant
- **WHEN** falloff is built
- **THEN** it is ExponentialSquared with density sqrt(ln(20)) / 100

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns the linear density
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-086 fails

### Requirement: HTD-087 Distance fog rendering

While a camera holds distance fog, the Hearth PBR renderer shall blend each fragment toward the fog colour by the falloff applied to its view distance, adding directional light colour toward lights by the exponent.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/fog.rs:18`, `crates/bevy_pbr/src/render/fog.rs:50`, `crates/bevy_pbr/src/render/fog.rs:125`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** linear fog from 0 to 100 and a white quad at distance 50
- **WHEN** the frame renders
- **THEN** the quad colour is halfway to the fog colour

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores distance
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-087 fails

### Requirement: HTD-088 Volumetric fog defaults

When volumetric fog and fog volumes are created with default values, the Hearth PBR renderer shall use 64 ray-march steps, an ambient intensity of 0.1, and per volume an absorption of 0.3, a scattering of 0.3, a density factor of 0.1 and a scattering asymmetry of 0.5.

Source: Bevy v0.20.1 `crates/bevy_light/src/volumetric.rs:61`, `crates/bevy_light/src/volumetric.rs:147`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default volumetric fog and fog volume
- **WHEN** their fields are read
- **THEN** step count is 64 and density factor is 0.1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default step count of 32
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-088 fails

### Requirement: HTD-089 Volumetric fog rendering

While a camera holds volumetric fog, the Hearth PBR renderer shall ray-march each fog volume in view, lit by directional lights that hold a volumetric light component, and composite the in-scattered light over the scene.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/volumetric_fog/mod.rs:55`, `crates/bevy_pbr/src/volumetric_fog/render.rs:283`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a fog volume lit by a volumetric directional light
- **WHEN** the frame renders
- **THEN** pixels behind the volume are brighter than without fog

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the light
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-089 fails

### Requirement: HTD-090 Fog volume near plane test

When a fog volume is tested against an orthographic camera outside the volume, the Hearth PBR renderer shall report that the volume does not reach the near plane.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/volumetric_fog/render.rs:809`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: orthographic_camera_outside_rotated_fog_volume (`crates/bevy_pbr/src/volumetric_fog/render.rs:809`).

#### Scenario: Acceptance

- **GIVEN** an orthographic projection and a fog volume rotated 45 degrees about Y at (1, 0, -2)
- **WHEN** the near-plane test runs
- **THEN** it returns false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns true for every orthographic camera
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-090 fails

### Requirement: HTD-091 Screen-space ambient occlusion

While a camera holds screen-space ambient occlusion, the Hearth PBR renderer shall compute ambient occlusion from the depth and normal prepasses with the slice and sample counts of the quality level, High by default, and apply it to indirect lighting.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/ssao/mod.rs:43`, `crates/bevy_pbr/src/ssao/mod.rs:117`, `crates/bevy_pbr/src/ssao/mod.rs:137`, `crates/bevy_pbr/src/ssao/mod.rs:155`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with default SSAO and a cube on a plane
- **WHEN** the frame renders on native
- **THEN** the plane is darker near the cube base

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips the occlusion term
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-091 fails

### Requirement: HTD-092 Screen-space reflections

While a camera holds screen-space reflections, the Hearth PBR renderer shall ray-march the depth buffer with 10 linear steps and 5 bisection steps by default and replace the specular environment term with the hit colour for surfaces in the configured roughness range.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/ssr/mod.rs:55`, `crates/bevy_pbr/src/ssr/mod.rs:82`, `crates/bevy_pbr/src/ssr/mod.rs:225`, `crates/bevy_pbr/src/ssr/mod.rs:244`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-02, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with default SSR, a mirror floor of roughness 0 and a red cube
- **WHEN** the frame renders on native
- **THEN** the floor shows a red reflection below the cube

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the roughness range
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-092 fails

### Requirement: HTD-093 Screen-space specular transmission

While a camera renders transmissive materials, the Hearth PBR renderer shall copy the opaque scene to a transmission texture and render transmissive meshes sampling it with the configured step count, 1 by default, and the quality taps of Medium by default.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/transmission/mod.rs:26`, `crates/bevy_pbr/src/transmission/mod.rs:63`, `crates/bevy_pbr/src/transmission/mod.rs:91`, `crates/bevy_pbr/src/transmission/node.rs:19`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a glass sphere with specular transmission 1 in front of a red wall
- **WHEN** the frame renders
- **THEN** the sphere pixels show the red wall

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that samples black
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-093 fails
