# Hearth 3D: Fog, volumetrics and screen-space effects

## ADDED Requirements

### Requirement: HTD-084 Distance fog defaults

When distance fog is created with default values, the Hearth PBR renderer shall use white fog with linear falloff from 0 to 100, a fully transparent directional light colour and a directional light exponent of 8.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/fog.rs:56`, `crates/bevy_pbr/src/fog.rs:469`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default distance fog
- **WHEN** its fields are read
- **THEN** the colour is white, the falloff is Linear from 0 to 100, the directional light colour is Color::NONE and the exponent is 8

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
- **THEN** the falloff is Exponential with density ln(20) / 100

#### Scenario: Explicit contrast

- **GIVEN** a visibility of 50 and a contrast threshold of 0.02
- **WHEN** falloff is built with that threshold
- **THEN** the density equals ln(50) / 50

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses ln(0.05) / 100
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-085 fails

### Requirement: HTD-086 Squared and colour fog from visibility

When fog falloff is built from a visibility distance with the squared or colour variants, the Hearth PBR renderer shall produce exponential-squared density equal to the square root of the contrast density divided by the visibility, or atmospheric extinction equal to (1 minus each linear extinction channel) to the power e and inscattering equal to each linear inscattering channel to the power e, each times the contrast density and the colour alpha to the power e.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/fog.rs:330`, `crates/bevy_pbr/src/fog.rs:339`, `crates/bevy_pbr/src/fog.rs:351`, `crates/bevy_pbr/src/fog.rs:371`, `crates/bevy_pbr/src/fog.rs:406`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a visibility of 100 for the squared variant
- **WHEN** falloff is built
- **THEN** it is ExponentialSquared with density sqrt(ln(20)) / 100

#### Scenario: Colour variant

- **GIVEN** a visibility of 100 and the colour white for both extinction and inscattering
- **WHEN** falloff is built with the colour variant
- **THEN** it is Atmospheric with extinction (0, 0, 0) and inscattering ln(20) / 100 in each channel

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns the linear density
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-086 fails

### Requirement: HTD-087 Distance fog rendering

While a camera holds distance fog, the Hearth PBR renderer shall blend each fragment of a material with fog enabled toward the fog colour, scaled by the fog colour alpha, by the falloff applied to the world-space distance from the camera, after adding to the fog colour the directional light colour times its alpha times the sum over directional lights of the clamped view-to-light alignment raised to the exponent, times light colour, exposure and shadow.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/fog.rs:50`, `crates/bevy_pbr/src/render/pbr_functions.wesl:866`, `crates/bevy_pbr/src/render/pbr_functions.wesl:986`, `crates/bevy_pbr/src/render/fog.wesl:27`, `crates/bevy_pbr/src/render/fog.wesl:64`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** linear fog from 0 to 100 with an opaque fog colour and a white quad at distance 50 with fog enabled
- **WHEN** the frame renders
- **THEN** the quad colour is halfway between its unfogged colour and the fog colour

#### Scenario: Fog disabled on material

- **GIVEN** the same scene with the quad material fog_enabled set to false
- **WHEN** the frame renders
- **THEN** the quad colour is unchanged by the fog

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores distance
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-087 fails

### Requirement: HTD-088 Volumetric fog defaults

When volumetric fog and fog volumes are created with default values, the Hearth PBR renderer shall use 64 ray-march steps, a white ambient colour with intensity 0.1 and jitter 0, and per volume an absorption of 0.3, a scattering of 0.3, a density factor of 0.1, a scattering asymmetry of 0.5, a light intensity of 1 and white fog colour and light tint.

Source: Bevy v0.20.1 `crates/bevy_light/src/volumetric.rs:61`, `crates/bevy_light/src/volumetric.rs:147`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default volumetric fog and fog volume
- **WHEN** their fields are read
- **THEN** step count is 64, ambient intensity is 0.1 and density factor is 0.1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default step count of 32
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-088 fails

### Requirement: HTD-089 Volumetric fog rendering

While a camera holds volumetric fog and at least one light holds a volumetric light component, the Hearth PBR renderer shall ray-march each fog volume after the main pass and before early post-processing with the configured step count, accumulating ambient light and light in-scattered from volumetric shadow-mapped directional, point and spot lights, and blend the result over the view target with source factor one and destination factor one minus source alpha.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/volumetric_fog/mod.rs:99`, `crates/bevy_pbr/src/volumetric_fog/render.rs:241`, `crates/bevy_pbr/src/volumetric_fog/render.rs:283`, `crates/bevy_pbr/src/volumetric_fog/render.rs:544`, `crates/bevy_pbr/src/render/light.rs:1786`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a fog volume in front of a black background lit by a directional light with shadows enabled and a volumetric light component
- **WHEN** the frame renders
- **THEN** pixels covered by the volume are brighter than without fog

#### Scenario: No volumetric light

- **GIVEN** the same scene with no entity holding a volumetric light component
- **WHEN** the frame renders
- **THEN** no volumetric fog pass runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the light
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-089 fails

### Requirement: HTD-090 Fog volume near plane test

When a fog volume is prepared for a view, the Hearth PBR renderer shall classify as reaching the near plane each volume with any of the eight corners of its unit cube at clip-space z at least clip-space w, draw such a volume as a full-screen quad at the near plane and draw any other volume as its cube hull.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/volumetric_fog/render.rs:653`, `crates/bevy_pbr/src/volumetric_fog/render.rs:767`, `crates/bevy_pbr/src/volumetric_fog/render.rs:778`, `crates/bevy_pbr/src/volumetric_fog/render.rs:344`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: orthographic_camera_outside_rotated_fog_volume (`crates/bevy_pbr/src/volumetric_fog/render.rs:809`).

#### Scenario: Acceptance

- **GIVEN** an orthographic projection and a fog volume rotated 45 degrees about Y at (1, 0, -2)
- **WHEN** the near-plane test runs
- **THEN** it returns false

#### Scenario: Camera inside the volume

- **GIVEN** a perspective camera at the centre of a fog volume
- **WHEN** the near-plane test runs
- **THEN** it returns true and the full-screen quad is drawn

#### Scenario: Corner past the near plane

- **GIVEN** a camera outside a fog volume with one cube corner on or in front of the near plane
- **WHEN** the near-plane test runs
- **THEN** it returns true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns true for every orthographic camera
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-090 fails

### Requirement: HTD-091 Screen-space ambient occlusion

While an active 3D camera with depth and normal prepasses and MSAA off holds screen-space ambient occlusion, the Hearth PBR renderer shall compute ambient occlusion before the main pass with the slice and samples-per-slice-side counts of the quality level, High (3, 3) by default, a radius of 0.7285 and an object thickness of 0.25 by default, and apply it to diffuse and specular indirect occlusion.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/ssao/mod.rs:56`, `crates/bevy_pbr/src/ssao/mod.rs:117`, `crates/bevy_pbr/src/ssao/mod.rs:170`, `crates/bevy_pbr/src/ssao/mod.rs:496`, `crates/bevy_pbr/src/render/pbr_fragment.wesl:541`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with default SSAO and a cube on a plane
- **WHEN** the frame renders on native
- **THEN** the plane is darker near the cube base

#### Scenario: MSAA on

- **GIVEN** a camera with SSAO and 4x MSAA
- **WHEN** the frame is extracted
- **THEN** an error that SSAO requires Msaa::Off is logged and no SSAO is applied

#### Scenario: Device limit

- **GIVEN** a device whose max storage textures per shader stage is below 5
- **WHEN** the plugin finishes
- **THEN** a warning is logged and the SSAO render systems are not added

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips the occlusion term
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-091 fails

### Requirement: HTD-092 Screen-space reflections

While a camera holds screen-space reflections and depth prepass textures are supported, the Hearth PBR renderer shall ray-march the depth prepass after deferred lighting for G-buffer surfaces with 10 linear steps, 5 bisection steps, secant refinement and thickness 0.25 by default, add the hit colour weighted by a fade over perceptual roughness 0.08 to 0.12 and 0.55 to 0.6 by default, and use the environment map specular term where the ray misses.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/ssr/mod.rs:82`, `crates/bevy_pbr/src/ssr/mod.rs:215`, `crates/bevy_pbr/src/ssr/mod.rs:225`, `crates/bevy_pbr/src/ssr/mod.rs:460`, `crates/bevy_pbr/src/ssr.wesl:127`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-02, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a deferred camera with default SSR, a floor of perceptual roughness 0.3 and a red cube
- **WHEN** the frame renders on native
- **THEN** the floor shows a red reflection below the cube

#### Scenario: Below the roughness range

- **GIVEN** the same scene with floor perceptual roughness 0
- **WHEN** the frame renders
- **THEN** the SSR fade is 0 and the floor shows no screen-space reflection

#### Scenario: WebGL2

- **GIVEN** a WebGL2 build with SSR on a camera
- **WHEN** the component is extracted
- **THEN** SSR is disabled and no SSR pass runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the roughness range
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-092 fails

### Requirement: HTD-093 Screen-space specular transmission

While an active 3D camera holds screen-space transmission and transmissive meshes are visible, the Hearth PBR renderer shall split the depth-sorted transmissive meshes after the opaque pass and before the transparent pass into at most the configured steps, 1 by default, copy the main texture to the transmission texture before each part, and blur with 8 taps for the default Medium quality, and with 0 steps draw them without a copy.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/transmission/mod.rs:91`, `crates/bevy_pbr/src/transmission/mod.rs:118`, `crates/bevy_pbr/src/transmission/node.rs:69`, `crates/bevy_pbr/src/render/mesh.rs:3706`, `crates/bevy_pbr/src/material.rs:1303`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with screen-space transmission and a glass sphere with specular transmission 1 in front of a red wall
- **WHEN** the frame renders
- **THEN** the sphere pixels show the red wall

#### Scenario: No transmission component

- **GIVEN** the same scene on a camera without screen-space transmission
- **WHEN** the frame renders
- **THEN** the sphere is drawn in the phase of its alpha mode and no transmission copy is made

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that samples black
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-093 fails
