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

When fog falloff is built from a visibility distance with the squared or colour variants, the Hearth PBR renderer shall produce exponential-squared density equal to the square root of the quotient of the contrast density and the visibility, or atmospheric extinction equal to (1 minus each linear extinction channel) to the power e and inscattering equal to each linear inscattering channel to the power e, each times the contrast density and the colour alpha to the power e.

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

While a camera holds distance fog, the Hearth PBR renderer shall add to the fog colour the directional light colour times its alpha times the sum over directional lights of the clamped view-to-light alignment raised to the exponent times light colour, exposure and shadow, then blend each fog-enabled material fragment toward it by the fog alpha times the falloff of the world-space camera distance, or for atmospheric falloff scale the fragment by one minus fog alpha times the extinction factor and add the colour times fog alpha and the inscattering factor.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/fog.rs:50`, `crates/bevy_pbr/src/render/pbr_functions.wesl:866`, `crates/bevy_pbr/src/render/pbr_functions.wesl:986`, `crates/bevy_pbr/src/render/fog.wesl:27`, `crates/bevy_pbr/src/render/fog.wesl:12`, `crates/bevy_pbr/src/render/fog.wesl:64`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** linear fog from 0 to 100 with an opaque fog colour and a white quad at distance 50 with fog enabled
- **WHEN** the frame renders
- **THEN** the quad colour is halfway between its unfogged colour and the fog colour

#### Scenario: Fog disabled on material

- **GIVEN** the same scene with the quad material fog_enabled set to false
- **WHEN** the frame renders
- **THEN** the quad colour is unchanged by the fog

#### Scenario: Atmospheric falloff

- **GIVEN** atmospheric fog with an opaque fog colour, extinction density 0 and inscattering density ln(2) / 50 in each channel, and a black quad at distance 50 with fog enabled
- **WHEN** the frame renders
- **THEN** the quad colour is half the fog colour, since the extinction factor is 0 and the inscattering factor is 0.5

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

While a camera holds volumetric fog and any light holds a volumetric light component, the Hearth PBR renderer shall ray-march each fog volume between the main pass and early post-processing with the configured step count, adding ambient light and in-scatter from volumetric shadow-mapped point and spot lights and from the leading volumetric shadow-mapped directional lights on the camera's render layers, at most 10 (1 where the render backend is WebGL2) and the texture array layers over cascades per light, and blend over the view target with factors one and one minus source alpha.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/volumetric_fog/mod.rs:99`, `crates/bevy_pbr/src/volumetric_fog/render.rs:241`, `crates/bevy_pbr/src/volumetric_fog/render.rs:283`, `crates/bevy_pbr/src/volumetric_fog/render.rs:544`, `crates/bevy_pbr/src/render/light.rs:230`, `crates/bevy_pbr/src/render/light.rs:236`, `crates/bevy_pbr/src/render/light.rs:1172`, `crates/bevy_pbr/src/render/light.rs:1235`, `crates/bevy_pbr/src/render/light.rs:1289`, `crates/bevy_pbr/src/render/light.rs:1773`, `crates/bevy_pbr/src/render/light.rs:1786`, `crates/bevy_pbr/src/volumetric_fog/volumetric_fog.wesl:223`.

Deviation from Bevy v0.20.1: directional lights are ordered volumetric shadow-mapped first, as Bevy's own comments at light.rs:1282, light.rs:1781 and volumetric_fog.wesl:223 state; Bevy's ascending key (volumetric, shadow_maps_enabled, entity) puts them last, so any non-volumetric directional light in view suppresses all directional in-scatter, citing crates/bevy_pbr/src/render/light.rs:1289.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a fog volume in front of a black background lit by a directional light with shadows enabled and a volumetric light component
- **WHEN** the frame renders
- **THEN** pixels covered by the volume are brighter than without fog

#### Scenario: No volumetric light

- **GIVEN** the same scene with no entity holding a volumetric light component
- **WHEN** the frame renders
- **THEN** no volumetric fog pass runs

#### Scenario: Mixed directional lights

- **GIVEN** the acceptance scene plus a second directional light with no volumetric light component
- **WHEN** the frame renders
- **THEN** the volumetric shadow-mapped light still adds in-scatter and the covered pixels are brighter than without fog

#### Scenario: Directional cap on native

- **GIVEN** a native build with 11 volumetric shadow-mapped directional lights on the camera's render layers
- **WHEN** the frame renders
- **THEN** the first 10 in entity order add in-scatter and the 11th adds none

#### Scenario: Directional cap on WebGL2

- **GIVEN** a build whose render backend is WebGL2 with 2 volumetric shadow-mapped directional lights
- **WHEN** the frame renders
- **THEN** only the first in entity order adds in-scatter

#### Scenario: Directional light without shadows

- **GIVEN** the acceptance scene with shadow maps disabled on the directional light
- **WHEN** the frame renders
- **THEN** the directional light adds no in-scatter and only ambient light is accumulated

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

Where the device allows at least 5 storage textures per shader stage, while an active 3D camera with depth and normal prepasses and MSAA off holds screen-space ambient occlusion, the Hearth PBR renderer shall compute ambient occlusion after the prepass and before the main pass with the slice and samples-per-slice-side counts of the quality level, High (3, 3) by default, a radius of 0.7285 and an object thickness of 0.25 by default, and apply it to diffuse and specular indirect occlusion.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/ssao/mod.rs:56`, `crates/bevy_pbr/src/ssao/mod.rs:117`, `crates/bevy_pbr/src/ssao/mod.rs:170`, `crates/bevy_pbr/src/ssao/mod.rs:496`, `crates/bevy_pbr/src/ssao/mod.rs:506`, `crates/bevy_pbr/src/render/pbr_fragment.wesl:541`.

Deviation from Bevy v0.20.1: when a camera whose SSAO settings were already extracted switches MSAA on, the Hearth logs the error and removes its render-world SSAO settings; Bevy logs the error but skips extraction with continue, leaving the stale settings in place so SSAO keeps running against its own Msaa::Off requirement, citing crates/bevy_pbr/src/ssao/mod.rs:511.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with default SSAO and a cube on a plane
- **WHEN** the frame renders on native
- **THEN** the plane is darker near the cube base

#### Scenario: MSAA on

- **GIVEN** a camera with SSAO and 4x MSAA
- **WHEN** the frame is extracted
- **THEN** an error that SSAO requires Msaa::Off is logged and no SSAO is applied

#### Scenario: MSAA switched on after extraction

- **GIVEN** a camera with SSAO and MSAA off that has rendered one frame
- **WHEN** its MSAA is set to 4x and the next frame is extracted
- **THEN** the error is logged, the render-world SSAO settings are removed and no SSAO pass runs

#### Scenario: WebGL2

- **GIVEN** a build whose render backend is WebGL2, which reports 0 storage textures per shader stage
- **WHEN** the plugin finishes
- **THEN** a warning is logged, the SSAO render systems are not added and no SSAO is applied

#### Scenario: WebGPU device with storage textures

- **GIVEN** a wasm build on a WebGPU device that reports at least 5 storage textures per shader stage
- **WHEN** a camera with default SSAO renders a cube on a plane
- **THEN** the SSAO pass runs and the plane is darker near the cube base

#### Scenario: Device limit

- **GIVEN** a device whose max storage textures per shader stage is below 5
- **WHEN** the plugin finishes
- **THEN** a warning is logged and the SSAO render systems are not added

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips the occlusion term
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-091 fails

### Requirement: HTD-092 Screen-space reflections

Where the render backend is not WebGL2, while a camera holds screen-space reflections, the Hearth PBR renderer shall after deferred lighting ray-march the depth prepass only for surfaces in the deferred G-buffer with 10 linear steps, 5 bisection steps, secant refinement and thickness 0.25 by default, add the hit colour weighted by a fade over perceptual roughness 0.08 to 0.12 and 0.55 to 0.6 by default, and add the environment map specular term scaled by one minus that fade on a hit and in full on a miss.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/ssr/mod.rs:82`, `crates/bevy_pbr/src/ssr/mod.rs:215`, `crates/bevy_pbr/src/ssr/mod.rs:225`, `crates/bevy_pbr/src/ssr/mod.rs:460`, `crates/bevy_pbr/src/ssr/mod.rs:62`, `crates/bevy_pbr/src/ssr.wesl:127`, `crates/bevy_pbr/src/ssr.wesl:317`, `crates/bevy_core_pipeline/src/core_3d/mod.rs:17`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-02, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a deferred camera with default SSR, a floor of perceptual roughness 0.3 and a red cube
- **WHEN** the frame renders on native
- **THEN** the floor shows a red reflection below the cube

#### Scenario: Below the roughness range

- **GIVEN** the same scene with floor perceptual roughness 0
- **WHEN** the frame renders
- **THEN** the SSR fade is 0 and the floor shows no screen-space reflection

#### Scenario: Forward material on an SSR camera

- **GIVEN** the acceptance scene where the floor uses a forward-rendered material, so adding SSR inserted the deferred prepass but the floor is not drawn into the G-buffer
- **WHEN** the frame renders on native
- **THEN** the floor shows no red reflection and keeps its forward environment map specular term

#### Scenario: WebGL2

- **GIVEN** a build whose render backend is WebGL2 with SSR on a camera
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
