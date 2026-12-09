# Hearth 3D: Environment lighting, probes, lightmaps and atmosphere

## ADDED Requirements

### Requirement: HTD-034 Environment map light on a view

While a camera holds an environment map light whose diffuse and specular images are both loaded, the Hearth PBR renderer shall add irradiance sampled from its diffuse cubemap along the surface normal and radiance sampled from its specular cubemap at mip level perceptual roughness times its last mip index, each multiplied by its intensity and with the sample direction rotated by its rotation.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:107`, `crates/bevy_pbr/src/light_probe/environment_map.rs:285`, `crates/bevy_pbr/src/light_probe/environment_map.wesl:218`, `crates/bevy_pbr/src/light_probe/environment_map.wesl:335`, `crates/bevy_pbr/src/render/pbr_functions.wesl:735`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-06, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two renders of a rough white sphere under the same camera environment map, one at intensity 1 and one at intensity 2, with no lightmap and no irradiance volume
- **WHEN** both frames render
- **THEN** the environment map diffuse and specular contributions of the second frame are twice those of the first

#### Scenario: Lightmapped mesh opt-out

- **GIVEN** a lightmapped quad and a camera environment map light with affects lightmapped mesh diffuse set to false
- **WHEN** the frame renders
- **THEN** the quad receives no environment map diffuse light but still receives its environment map specular light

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

Where binding arrays are usable, when light probe entities hold environment map lights, the Hearth PBR renderer shall keep per view the 8 visible loaded probes nearest the camera by squared distance, weight each fragment inside a probe unit cube by the probe falloff ramp, normalise the weighted sum of probe radiance, and fill any total weight below 1 from the view environment map.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:75`, `crates/bevy_pbr/src/light_probe/mod.rs:52`, `crates/bevy_pbr/src/light_probe/mod.rs:410`, `crates/bevy_pbr/src/light_probe.wesl:96`, `crates/bevy_pbr/src/light_probe/environment_map.wesl:102`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-05, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two reflection probes with different maps and zero falloff, a sphere inside the first and a sphere outside both
- **WHEN** the frame renders
- **THEN** the first sphere reflects the first map and the other sphere reflects the view environment map

#### Scenario: Probe limit

- **GIVEN** nine visible loaded reflection probes at different distances from the camera
- **WHEN** light probes are gathered for the view
- **THEN** only the 8 nearest probes are uploaded and the farthest probe has no effect

#### Scenario: No binding arrays

- **GIVEN** a device without texture binding arrays and a reflection probe around a sphere
- **WHEN** the frame renders
- **THEN** the sphere reflects only the view environment map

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

Where the target is not wasm32, while a fragment of a mesh without a lightmap lies inside a light probe that holds an irradiance volume, the Hearth PBR renderer shall add the weighted ambient cube sample of the voxel texture, using the squared normal components to blend the three facing sides and scaled by the volume intensity, times the diffuse colour and diffuse occlusion, in place of environment map diffuse light.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:338`, `crates/bevy_pbr/src/light_probe/irradiance_volume.rs:161`, `crates/bevy_pbr/src/light_probe/irradiance_volume.wesl:17`, `crates/bevy_pbr/src/render/pbr_functions.wesl:710`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an irradiance volume of intensity 1 with a uniform voxel colour of 0.5 and a white diffuse cube inside, no lightmap
- **WHEN** the frame renders on native
- **THEN** the cube indirect diffuse term equals 0.5 times its diffuse colour and no environment map diffuse light is added

#### Scenario: Lightmap wins

- **GIVEN** a lightmapped cube inside an irradiance volume
- **WHEN** the frame renders
- **THEN** the cube indirect diffuse light comes from the lightmap only

#### Scenario: Web target

- **GIVEN** a wasm32 build with an irradiance volume around a cube
- **WHEN** the frame renders
- **THEN** the irradiance volume adds no light

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the volume
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-039 fails

### Requirement: HTD-040 Environment map generation from a cubemap

Where the GPU supports compute shaders and at least 6 storage textures per stage, when an entity holds a generated environment map light with a loaded source cubemap and no environment map light, the Hearth PBR renderer shall insert an environment map light with the same intensity, rotation and lightmap flag whose specular cubemap has the source size with log2 of that size plus 1 mips filtered by GGX sampling and whose 32 by 32 diffuse cubemap holds a cosine-weighted irradiance convolution.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:269`, `crates/bevy_pbr/src/light_probe/generate.rs:105`, `crates/bevy_pbr/src/light_probe/generate.rs:922`, `crates/bevy_pbr/src/light_probe/generate.rs:846`, `crates/bevy_pbr/src/light_probe/environment_filter.wesl:57`, `crates/bevy_pbr/src/light_probe/environment_filter.wesl:146`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a generated environment map light over a loaded 512 sky cubemap
- **WHEN** generation runs
- **THEN** the entity holds an environment map light whose specular map is 512 wide with 10 mips and whose diffuse map is 32 by 32

#### Scenario: Invalid source

- **GIVEN** a generated environment map light over a 300 by 300 source cubemap
- **WHEN** generation runs
- **THEN** the app stops with a fatal error that the source must be a square power of two no larger than 8192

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

Source: Bevy v0.20.1 `crates/bevy_light/src/atmosphere.rs:37`, `crates/bevy_light/src/atmosphere.rs:74`, `crates/bevy_light/src/atmosphere.rs:91`.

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

Where the GPU supports compute shaders and Rgba16Float storage textures, while a 3D camera holds atmosphere settings and an atmosphere entity exists, the Hearth PBR renderer shall compute the transmittance, multiscattering, sky-view and aerial-view lookup tables each frame from the atmosphere nearest the camera and, after the opaque pass, blend sky light into far-depth pixels and aerial perspective into other pixels, ray marching instead in raymarched mode.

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

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips the multiscattering table
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-045 fails

### Requirement: HTD-046 Atmosphere environment map

When a camera or light probe receives an atmosphere environment map light, the Hearth PBR renderer shall create an Rgba16Float cubemap of the validated size, render the view atmosphere into its six faces each frame, and attach a generated environment map light over it with the given intensity and lightmap flag and identity rotation.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:306`, `crates/bevy_pbr/src/atmosphere/environment.rs:207`, `crates/bevy_pbr/src/atmosphere/environment.rs:270`, `crates/bevy_pbr/src/atmosphere/environment.rs:283`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a probe with an atmosphere environment map light of size 256 by 256 in a view with an atmosphere
- **WHEN** the frame renders
- **THEN** the probe holds a generated environment map light over a 256 by 256 cubemap of the sky

#### Scenario: Removal

- **GIVEN** an entity with an atmosphere environment map light
- **WHEN** the component is removed
- **THEN** its atmosphere environment map, generated environment map light and environment map light are removed too

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the probe dark
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-046 fails

### Requirement: HTD-047 Atmosphere environment map size check

If an atmosphere environment map size is not a power of two in an axis, then the Hearth PBR renderer shall round that axis up to the next power of two, with a minimum of 1, and log a warning.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/atmosphere/environment.rs:191`.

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

When a scattering medium is built from the Earth or Mars preset, the Hearth light module shall hold the Bevy terms for that planet at the given falloff and phase resolutions, namely Rayleigh, Mie and ozone terms for Earth and carbon dioxide Rayleigh and dust terms for Mars, with the dust phase taken from the supplied chromatic texture.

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

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that swaps the Rayleigh and Mie scale heights
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-164 fails
