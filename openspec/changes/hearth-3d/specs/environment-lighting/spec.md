# Hearth 3D: Environment lighting, probes, lightmaps and atmosphere

## ADDED Requirements

### Requirement: HTD-034 Environment map light on a view

While a camera holds an environment map light with both images loaded, the Hearth PBR renderer shall add, times its intensity with directions turned by its inverse rotation, the multiscatter diffuse factor times irradiance from its diffuse cubemap along the normal, except on lightmapped meshes with its affects lightmapped mesh diffuse flag off, plus the split-sum specular factor times radiance from its specular cubemap along the reflection at mip perceptual roughness times its last mip index.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:107`, `crates/bevy_pbr/src/light_probe/environment_map.rs:285`, `crates/bevy_pbr/src/light_probe/environment_map.wesl:218`, `crates/bevy_pbr/src/light_probe/environment_map.wesl:335`, `crates/bevy_pbr/src/light_probe/environment_map.wesl:383`, `crates/bevy_pbr/src/light_probe/mod.rs:540`, `crates/bevy_pbr/src/render/pbr_functions.wesl:735`.

Deviation from Bevy v0.20.1: Hearth honours affects lightmapped mesh diffuse as its documentation states, so a lightmapped mesh gets environment map diffuse light when the flag is on; Bevy marks diffuse as found for every lightmapped mesh and drops it regardless (Q5-rule, lead ruling), citing `crates/bevy_light/src/probe.rs:130` and `crates/bevy_pbr/src/render/pbr_functions.wesl:699`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-06, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two renders of a rough white sphere under the same camera environment map, one at intensity 1 and one at intensity 2, with no lightmap and no irradiance volume
- **WHEN** both frames render
- **THEN** the environment map diffuse and specular contributions of the second frame are twice those of the first

#### Scenario: Lightmapped mesh opt-out

- **GIVEN** a lightmapped quad and a camera environment map light with affects lightmapped mesh diffuse set to false
- **WHEN** the frame renders
- **THEN** the quad receives no environment map diffuse light but still receives its environment map specular light

#### Scenario: Lightmapped mesh with the flag on

- **GIVEN** a lightmapped quad and a camera environment map light with affects lightmapped mesh diffuse set to true
- **WHEN** the frame renders
- **THEN** the quad receives its lightmap light plus environment map diffuse and specular light

#### Scenario: Unloaded image

- **GIVEN** a camera environment map light whose specular image is not loaded yet
- **WHEN** the frame renders
- **THEN** the view has no environment map and adds no environment light

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores intensity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-034 fails

### Requirement: HTD-035 Generated uniform environment maps

When an environment map light is built from a solid colour or a hemispherical gradient, the Hearth light module shall create one 1 by 1 Rgba16Float cubemap used as both diffuse and specular map with intensity 1, whose positive Y face holds the top colour, negative Y face the bottom colour and four side faces the mid colour, a solid colour supplying its colour for all three.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:143`, `crates/bevy_light/src/probe.rs:150`, `crates/bevy_light/src/probe.rs:176`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a solid colour environment map of red
- **WHEN** its cubemap is sampled in six directions
- **THEN** every sample is red, the diffuse and specular handles are equal and the intensity is 1

#### Scenario: Gradient faces

- **GIVEN** a hemispherical gradient with top blue, mid grey and bottom brown
- **WHEN** the six face texels are read
- **THEN** the positive Y texel is blue, the negative Y texel is brown and the four side texels are grey, with no interpolation inside a face

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that fills black
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-035 fails

### Requirement: HTD-036 Skybox component

While a camera holds a skybox component whose image is a loaded cube texture, the Hearth PBR renderer shall draw the cubemap in the main opaque pass after opaque and alpha-mask geometry, only where the depth buffer still holds the far plane and without writing depth, multiplied by its brightness times the camera exposure and rotated by the inverse of its rotation.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:235`, `crates/bevy_core_pipeline/src/skybox/mod.rs:68`, `crates/bevy_core_pipeline/src/skybox/mod.rs:160`, `crates/bevy_core_pipeline/src/skybox/skybox.wesl:76`, `crates/bevy_core_pipeline/src/core_3d/main_opaque_pass_3d_node.rs:99`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with the default exposure of ev100 9.7, a skybox of brightness 1000 and no geometry
- **WHEN** the frame renders
- **THEN** every pixel equals the cubemap sample times 1000 times 2 to the power -9.7 divided by 1.2 before tonemapping

#### Scenario: Occluded by geometry

- **GIVEN** a camera with a skybox and an opaque cube covering the centre of the view
- **WHEN** the frame renders
- **THEN** the centre pixels show the cube and only the uncovered pixels show the skybox

#### Scenario: Non-cube image

- **GIVEN** a skybox whose image is a plain 2D texture or no image
- **WHEN** the frame renders
- **THEN** no skybox is drawn and, for the 2D texture, a warning is logged once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws the skybox over geometry
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-036 fails

### Requirement: HTD-037 Reflection probes

Where binding arrays are usable, when light probe entities hold environment map lights, the Hearth PBR renderer shall keep per view the 8 visible loaded probes nearest the camera by squared distance, sharing 8 cubemap bindings with the loaded view map and skipping any probe whose cubemap does not fit, weight each fragment inside a probe unit cube by its falloff ramp, give the view map the remaining weight 1 minus any total under 0.9999, and divide the radiance sum by the total weight.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:75`, `crates/bevy_pbr/src/light_probe/mod.rs:52`, `crates/bevy_pbr/src/light_probe/mod.rs:410`, `crates/bevy_pbr/src/light_probe.wesl:96`, `crates/bevy_pbr/src/light_probe/environment_map.wesl:102`, `crates/bevy_pbr/src/light_probe/environment_map.wesl:136`, `crates/bevy_pbr/src/light_probe/environment_map.rs:212`, `crates/bevy_pbr/src/light_probe/mod.rs:775`.

Deviation from Bevy v0.20.1: a view map plus 8 probes with distinct maps gives 9 cubemaps; Bevy cuts the binding list to 8 and leaves the farthest probe indexing past its end, which is undefined, so Hearth skips that probe and it contributes nothing (Q5-rule, lead ruling), citing `crates/bevy_pbr/src/light_probe/environment_map.rs:212`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-05, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two reflection probes with different maps and zero falloff, a sphere inside the first and a sphere outside both
- **WHEN** the frame renders
- **THEN** the first sphere reflects the first map and the other sphere reflects the view environment map

#### Scenario: Probe limit

- **GIVEN** nine visible loaded reflection probes at different distances from the camera
- **WHEN** light probes are gathered for the view
- **THEN** only the 8 nearest probes are uploaded and the farthest probe has no effect

#### Scenario: Ninth cubemap skipped

- **GIVEN** a camera environment map and 8 visible loaded reflection probes with 8 distinct maps, a sphere inside only the farthest probe
- **WHEN** the frame renders
- **THEN** the farthest probe contributes nothing and the sphere reflects only the view environment map

#### Scenario: No binding arrays

- **GIVEN** a device without texture binding arrays, such as the WebGL2 render backend, and a reflection probe around a sphere
- **WHEN** the frame renders
- **THEN** the sphere reflects only the view environment map

#### Scenario: Partial weight filled from the view map

- **GIVEN** a camera environment map and one reflection probe with falloff 0.5 on every axis, and a fragment where the probe weight is 0.25
- **WHEN** the frame renders
- **THEN** the fragment radiance is 0.25 times the probe sample plus 0.75 times the view map sample

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that applies the last probe everywhere
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-037 fails

### Requirement: HTD-038 Parallax-corrected reflection probes

When an entity holds a light probe and an environment map light but no parallax correction component, the Hearth light module shall insert the automatic parallax correction in the Update schedule, which the renderer treats as parallax bounds with half extents 0.5 in probe space.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:418`, `crates/bevy_light/src/probe.rs:452`, `crates/bevy_light/src/lib.rs:182`, `crates/bevy_pbr/src/light_probe/environment_map.rs:330`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a reflection probe spawned without parallax correction
- **WHEN** the Update schedule runs
- **THEN** the probe holds the automatic parallax correction

#### Scenario: Explicit choice kept

- **GIVEN** a reflection probe spawned with parallax correction None
- **WHEN** the Update schedule runs
- **THEN** the probe keeps None and its parallax bounds are zero

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the probe uncorrected
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-038 fails

### Requirement: HTD-039 Irradiance volumes

Where the target is not wasm32, while a view holds a visible loaded irradiance volume, the Hearth PBR renderer shall add to each fragment the falloff-weighted normalised ambient cube sample of the volumes containing it, skipping for lightmapped meshes volumes with affects lightmapped meshes off, blending three sides by the squared normal components, times volume intensity, diffuse colour and diffuse occlusion, and add no environment map diffuse light to any fragment of that view.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:338`, `crates/bevy_pbr/src/light_probe/irradiance_volume.rs:161`, `crates/bevy_pbr/src/light_probe/irradiance_volume.wesl:17`, `crates/bevy_pbr/src/render/pbr_functions.wesl:697`, `crates/bevy_pbr/src/render/pbr_functions.wesl:710`, `crates/bevy_pbr/src/render/mesh.rs:441`.

Known Bevy quirk: whenever the irradiance volume shader path is on, it marks diffuse indirect light as found even for fragments outside every volume, so environment map diffuse light is dropped view-wide (council Q6d/D04), `crates/bevy_pbr/src/render/pbr_functions.wesl:711`.

Deviation from Bevy v0.20.1: Hearth honours the volume affects lightmapped meshes flag as its documentation states, adding volume light on top of the lightmap when it is on; Bevy skips the volume for every lightmapped mesh, so the flag check never runs (Q5-rule, lead ruling), citing `crates/bevy_light/src/probe.rs:351` and `crates/bevy_pbr/src/render/pbr_functions.wesl:704`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an irradiance volume of intensity 1 with a uniform voxel colour of 0.5, a white diffuse cube inside, no lightmap and ambient light brightness 0
- **WHEN** the frame renders on native
- **THEN** the cube indirect diffuse term equals 0.5 times its diffuse colour and no environment map diffuse light is added

#### Scenario: Lightmap wins

- **GIVEN** a lightmapped cube inside an irradiance volume whose affects lightmapped meshes flag is off, with ambient light brightness 0
- **WHEN** the frame renders
- **THEN** the cube indirect diffuse light comes from the lightmap only

#### Scenario: Lightmap plus volume

- **GIVEN** a lightmapped cube inside an irradiance volume of uniform voxel colour 0.5 whose affects lightmapped meshes flag is on, with ambient light brightness 0
- **WHEN** the frame renders on native
- **THEN** the cube indirect diffuse light is the lightmap term plus 0.5 times its diffuse colour

#### Scenario: Outside every volume

- **GIVEN** a camera environment map light, an irradiance volume in the view and an unlightmapped sphere outside the volume, with ambient light brightness 0
- **WHEN** the frame renders on native
- **THEN** the sphere receives no diffuse indirect light and still receives environment map specular light

#### Scenario: Web target

- **GIVEN** a wasm32 build with a camera environment map light and an irradiance volume around a cube
- **WHEN** the frame renders
- **THEN** the irradiance volume adds no light and the cube keeps its environment map diffuse light

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the volume
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-039 fails

### Requirement: HTD-040 Environment map generation from a cubemap

Where the GPU supports compute shaders and at least 6 storage textures per stage, when an entity holds a generated environment map light with a loaded source cubemap and no environment map light, the Hearth PBR renderer shall insert an environment map light with the same intensity, rotation and lightmap flag whose specular cubemap has the source size with log2 of that size plus 1 mips filtered by GGX sampling and whose 32 by 32 diffuse cubemap holds a cosine-weighted irradiance convolution.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:269`, `crates/bevy_pbr/src/light_probe/generate.rs:105`, `crates/bevy_pbr/src/light_probe/generate.rs:922`, `crates/bevy_pbr/src/light_probe/generate.rs:846`, `crates/bevy_pbr/src/light_probe/environment_filter.wesl:57`, `crates/bevy_pbr/src/light_probe/environment_filter.wesl:146`, `crates/bevy_pbr/src/light_probe/generate.rs:400`.

Known Bevy quirk: the compute_mip_count doc comment says a size of 512 gives 9 levels, but the code returns log2 of the size plus 1, which is 10 (council Q6d/D05), `crates/bevy_pbr/src/light_probe/generate.rs:398`.

Known Bevy quirk: a source that is not square, not a power of two or larger than 8192 stops the app with a panic (council Q6d/D03), `crates/bevy_pbr/src/light_probe/generate.rs:936`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a generated environment map light over a loaded 512 sky cubemap
- **WHEN** generation runs
- **THEN** the entity holds an environment map light whose specular map is 512 wide with 10 mips and whose diffuse map is 32 by 32

#### Scenario: Invalid source

- **GIVEN** a generated environment map light over a 300 by 300 source cubemap
- **WHEN** generation runs
- **THEN** the app stops with a fatal error that the source must be a square power of two no larger than 8192

#### Scenario: Non-square source

- **GIVEN** a generated environment map light over a 512 by 256 source cubemap, as an atmosphere environment map of size 300 by 256 produces
- **WHEN** generation runs
- **THEN** the app stops with the same fatal error

#### Scenario: No compute

- **GIVEN** the WebGL2 render backend, which has no compute shaders, and a generated environment map light over a loaded 512 cubemap
- **WHEN** frames render
- **THEN** generation is disabled and no environment map light is ever inserted on the entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that copies the source without filtering
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-040 fails

### Requirement: HTD-041 Lightmaps

While a visible mesh with a standard material holds a lightmap, the Hearth PBR renderer shall add to its indirect light the lightmap sampled at mip 0 at the second UV set mapped through the lightmap UV rectangle, times the material lightmap exposure and the diffuse colour, using 4-tap bicubic sampling for lightmaps with bicubic sampling on, in place of irradiance volume and environment map diffuse light.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/lightmap/mod.rs:88`, `crates/bevy_pbr/src/lightmap/mod.rs:201`, `crates/bevy_pbr/src/lightmap.wesl:16`, `crates/bevy_pbr/src/render/pbr_fragment.wesl:689`, `crates/bevy_pbr/src/render/pbr_functions.wesl:698`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a quad with a lightmap of uniform value 1, a UV rectangle of the full image and the default lightmap exposure of 1
- **WHEN** the frame renders without lights or environment maps
- **THEN** the indirect diffuse term equals the diffuse colour

#### Scenario: UV rectangle

- **GIVEN** a lightmap atlas whose left half is 1 and right half is 0 and a quad with UV rectangle 0 to 0.5 in x
- **WHEN** the frame renders
- **THEN** the whole quad samples the left half of the atlas

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that samples the first UV set
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-041 fails

### Requirement: HTD-042 Lights that skip lightmapped meshes

While a lightmapped mesh is shaded, the Hearth PBR renderer shall omit the diffuse term but keep the specular term of each point, spot or directional light whose affects lightmapped mesh diffuse flag is off, and omit the whole ambient term of an ambient light whose affects lightmapped meshes flag is off.

Source: Bevy v0.20.1 `crates/bevy_light/src/point_light.rs:106`, `crates/bevy_light/src/spot_light.rs:100`, `crates/bevy_light/src/directional_light.rs:128`, `crates/bevy_light/src/ambient_light.rs:29`, `crates/bevy_pbr/src/render/pbr_functions.wesl:470`, `crates/bevy_pbr/src/render/pbr_functions.wesl:751`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a lightmapped rough quad, no ambient light and a point light with affects lightmapped mesh diffuse off
- **WHEN** the frame renders
- **THEN** the quad diffuse light holds only the lightmap and the point light specular term is still present

#### Scenario: Ambient opt-out

- **GIVEN** a lightmapped quad and an ambient light with affects lightmapped meshes off
- **WHEN** the frame renders
- **THEN** the quad receives no ambient light while an unlightmapped quad beside it does

#### Scenario: Unlightmapped mesh

- **GIVEN** an unlightmapped quad and a point light with affects lightmapped mesh diffuse off
- **WHEN** the frame renders
- **THEN** the quad receives the full point light diffuse term

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds the light
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-042 fails

### Requirement: HTD-043 Atmosphere presets

When an atmosphere is built from the Earth or Mars preset, the Hearth light module shall set inner radius, outer radius and ground albedo to 6360000 m, 6460000 m and 0.3 for Earth or 3389500 m, 3509500 m and 0.1 for Mars, and keep the scattering medium handle the caller supplies.

Source: Bevy v0.20.1 `crates/bevy_light/src/atmosphere.rs:37`, `crates/bevy_light/src/atmosphere.rs:60`, `crates/bevy_light/src/atmosphere.rs:74`, `crates/bevy_light/src/atmosphere.rs:91`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the Earth preset built with a medium handle H
- **WHEN** its fields are read
- **THEN** the radii are 6360000 m and 6460000 m, the ground albedo is 0.3 on every channel and the medium is H

#### Scenario: Default placement

- **GIVEN** an atmosphere spawned with a default global transform
- **WHEN** its on-add hook runs
- **THEN** the atmosphere centre moves to inner radius metres below the origin on the Y axis

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with a Mars radius in the Earth preset
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-043 fails

### Requirement: HTD-044 Scattering medium

When a scattering medium is created, the Hearth light module shall hold its scattering terms, multiply each term absorption and scattering by any density multiplier applied, and sample falloff and phase functions with the Bevy formulas, treating an exponential falloff scale of 0 as linear and giving no phase value for an unloaded chromatic phase texture.

Source: Bevy v0.20.1 `crates/bevy_light/src/atmosphere.rs:135`, `crates/bevy_light/src/atmosphere.rs:182`, `crates/bevy_light/src/atmosphere.rs:385`, `crates/bevy_light/src/atmosphere.rs:517`, `crates/bevy_pbr/src/medium.rs:69`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a medium with one term of scattering 0.1 built with density multiplier 2
- **WHEN** the term is read
- **THEN** its scattering is 0.2

#### Scenario: Falloff edge cases

- **GIVEN** an exponential falloff of scale 0 and a tent falloff with centre 0.75 and width 0.3
- **WHEN** each is sampled at 0.4
- **THEN** the exponential falloff returns 0.4 and the tent falloff returns 0

#### Scenario: Phase values

- **GIVEN** the isotropic, Rayleigh and Mie asymmetry 0.8 phase functions
- **WHEN** each is sampled at 1
- **THEN** they return 1 over 4 pi, 3 over 8 pi and 0.36 over 4 pi times 0.2 to the power -3 respectively

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the multiplier
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-044 fails

### Requirement: HTD-045 Procedural atmosphere rendering

Where the GPU supports compute shaders, Rgba16Float storage textures and at least 1 storage texture per stage, while a 3D camera holds atmosphere settings and an atmosphere entity exists, the Hearth PBR renderer shall compute the transmittance, multiscattering, sky-view and aerial-view lookup tables each frame from the atmosphere nearest the camera and, after the opaque pass, blend sky light into far-depth pixels and aerial perspective into other pixels, ray marching instead in raymarched mode.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/atmosphere/mod.rs:99`, `crates/bevy_pbr/src/atmosphere/mod.rs:207`, `crates/bevy_pbr/src/atmosphere/mod.rs:423`, `crates/bevy_pbr/src/atmosphere/node.rs:23`, `crates/bevy_pbr/src/atmosphere/render_sky.wesl:49`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with default atmosphere settings, an Earth atmosphere with the Earth medium and a sun
- **WHEN** the frame renders
- **THEN** the zenith sky pixel has a blue channel greater than its red channel

#### Scenario: Nearest atmosphere

- **GIVEN** two atmosphere entities at different distances from a camera with atmosphere settings
- **WHEN** the atmosphere is extracted
- **THEN** the camera uses the nearer atmosphere

#### Scenario: No settings

- **GIVEN** an atmosphere entity and a camera without atmosphere settings
- **WHEN** the frame renders
- **THEN** no lookup tables are computed and no sky is drawn for that camera

#### Scenario: No compute

- **GIVEN** the WebGL2 render backend, which has no compute shaders, and a camera with atmosphere settings and an atmosphere entity
- **WHEN** the frame renders
- **THEN** the atmosphere renderer is not loaded, a warning is logged and no sky is drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips the multiscattering table
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-045 fails

### Requirement: HTD-046 Atmosphere environment map

When a camera or light probe receives an atmosphere environment map light, the Hearth PBR renderer shall create an Rgba16Float cubemap of the validated size, render the view atmosphere into its six faces each frame with size divided by 8, rounded down, workgroups per axis, and attach a generated environment map light over it with the given intensity and lightmap flag and identity rotation.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:306`, `crates/bevy_pbr/src/atmosphere/environment.rs:207`, `crates/bevy_pbr/src/atmosphere/environment.rs:270`, `crates/bevy_pbr/src/atmosphere/environment.rs:283`, `crates/bevy_pbr/src/atmosphere/environment.rs:333`, `crates/bevy_pbr/src/atmosphere/mod.rs:119`.

Known Bevy quirk: validation does not make the size square, so a non-square validated size reaches environment map generation and stops the app with a panic (council Q6d/D03), `crates/bevy_pbr/src/light_probe/generate.rs:936`.

Known Bevy quirk: the dispatch uses size divided by 8 rounded down, so an axis below 8 gets zero workgroups and the cubemap is never rendered (council Q6d/D03), `crates/bevy_pbr/src/atmosphere/environment.rs:333`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a probe with an atmosphere environment map light of size 256 by 256 in a view with an atmosphere
- **WHEN** the frame renders
- **THEN** the probe holds a generated environment map light over a 256 by 256 cubemap of the sky

#### Scenario: Removal

- **GIVEN** an entity with an atmosphere environment map light
- **WHEN** the component is removed
- **THEN** its atmosphere environment map, generated environment map light and environment map light are removed too

#### Scenario: Non-square size

- **GIVEN** a camera with an atmosphere environment map light of size 300 by 256
- **WHEN** the component is inserted and environment map generation runs
- **THEN** the cubemap is 512 by 256 and the app stops with the generation fatal error for a non-square source

#### Scenario: Size below 8

- **GIVEN** a camera with atmosphere settings, an atmosphere and an atmosphere environment map light of size 4 by 4
- **WHEN** the frame renders
- **THEN** the atmosphere pass dispatches 0 by 0 by 6 workgroups and the cubemap stays at its zero fill

#### Scenario: No compute

- **GIVEN** the WebGL2 render backend, which has no compute shaders, and a camera with an atmosphere environment map light
- **WHEN** frames render
- **THEN** the camera holds the atmosphere environment map and generated environment map light, but nothing is rendered into the cubemap and no environment map light is inserted

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the probe dark
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-046 fails

### Requirement: HTD-047 Atmosphere environment map size check

If an atmosphere environment map size is not a power of two in an axis, then the Hearth PBR renderer shall round that axis up to the next power of two, with a minimum of 1, and log a warning.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/atmosphere/environment.rs:191`, `crates/bevy_pbr/src/atmosphere/environment.rs:233`.

Known Bevy quirk: each axis is rounded on its own and no square check is made, so 300 by 256 passes as 512 by 256 and fails later in generation (council Q6d/D03), `crates/bevy_pbr/src/atmosphere/environment.rs:192`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an atmosphere environment map size of 300 by 256
- **WHEN** validation runs
- **THEN** the size becomes 512 by 256 and one warning is logged

#### Scenario: Zero size

- **GIVEN** an atmosphere environment map size of 0 by 128
- **WHEN** validation runs
- **THEN** the size becomes 1 by 128 and one warning is logged

#### Scenario: Valid size

- **GIVEN** an atmosphere environment map size of 128 by 128
- **WHEN** validation runs
- **THEN** the size is unchanged and no warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that accepts 300
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-047 fails

### Requirement: HTD-164 Scattering medium presets

When a scattering medium is built from the Earth or Mars preset, the Hearth light module shall hold the Bevy terms for that planet at the given falloff and phase resolutions, namely Rayleigh, Mie and ozone terms labelled earth_atmosphere for Earth and carbon dioxide Rayleigh and dust terms labelled mars_atmosphere for Mars, with the dust phase taken from the supplied chromatic texture.

Source: Bevy v0.20.1 `crates/bevy_light/src/atmosphere.rs:197`, `crates/bevy_light/src/atmosphere.rs:240`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the Earth scattering medium at resolutions 256 and 256
- **WHEN** its terms are read
- **THEN** it has three terms: Rayleigh scattering 5.802e-6, 13.558e-6, 33.100e-6 with exponential scale 8/60, Mie absorption 3.996e-6 and scattering 0.444e-6 with asymmetry 0.8 and scale 1.2/60, and ozone absorption 0.650e-6, 1.881e-6, 0.085e-6 with a tent of centre 0.75 and width 0.3

#### Scenario: Default medium

- **GIVEN** the default scattering medium
- **WHEN** its terms are read
- **THEN** it equals the Earth medium at resolutions 256 and 256 with label earth_atmosphere

#### Scenario: Mars medium

- **GIVEN** the Mars scattering medium at resolutions 256 and 256 with dust phase texture T
- **WHEN** its terms are read
- **THEN** it has two terms: Rayleigh scattering 9.91e-8, 2.32e-7, 5.65e-7 with exponential scale 8000/120000, and dust absorption 1.26e-6, 5.25e-6, 9.33e-6 and scattering 30.67e-6, 25.39e-6, 20.93e-6 with a curve falloff and the chromatic texture phase T, labelled mars_atmosphere

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that swaps the Rayleigh and Mie scale heights
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-164 fails
