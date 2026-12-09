# Hearth 3D: Environment lighting, probes, lightmaps and atmosphere

## ADDED Requirements

### Requirement: HTD-034 Environment map light on a view

While a camera holds an environment map light, the Hearth PBR renderer shall add diffuse light from its irradiance cubemap and specular light from its prefiltered specular cubemap, scaled by its intensity and rotated by its rotation.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:107`, `crates/bevy_pbr/src/light_probe/environment_map.rs:79`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-06, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with an environment map of intensity 2 and a rough white sphere
- **WHEN** the frame renders
- **THEN** the sphere diffuse term equals twice the irradiance sample

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores intensity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-034 fails

### Requirement: HTD-035 Generated uniform environment maps

When an environment map light is built from a solid colour or a hemispherical gradient, the Hearth light module shall create cubemap images whose texels hold that colour or the gradient between the sky and ground colours.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:143`, `crates/bevy_light/src/probe.rs:150`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a solid colour environment map of red
- **WHEN** its cubemap is sampled in six directions
- **THEN** every sample is red

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that fills black
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-035 fails

### Requirement: HTD-036 Skybox component

While a camera holds a skybox component, the Hearth PBR renderer shall draw its cubemap behind all geometry at the configured brightness and rotation.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:235`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with a skybox of brightness 1000 and no geometry
- **WHEN** the frame renders
- **THEN** every pixel equals the cubemap sample times 1000 before tonemapping

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws the skybox over geometry
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-036 fails

### Requirement: HTD-037 Reflection probes

When a light probe entity holds an environment map light, the Hearth PBR renderer shall apply that environment map to fragments inside the probe's unit cube volume, keeping at most 8 probes per view ordered by distance to the camera, and use the view environment map for fragments outside every probe.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:75`, `crates/bevy_pbr/src/light_probe/mod.rs:52`, `crates/bevy_pbr/src/light_probe/mod.rs:441`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-05, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two reflection probes with different maps and a sphere inside the first
- **WHEN** the frame renders
- **THEN** the sphere reflects the first map and a sphere outside both probes reflects the view environment map

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that applies the last probe everywhere
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-037 fails

### Requirement: HTD-038 Parallax-corrected reflection probes

When a light probe that holds an environment map light lacks a parallax correction component, the Hearth light module shall add the default automatic parallax correction to it.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:418`, `crates/bevy_light/src/probe.rs:452`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a reflection probe spawned without parallax correction
- **WHEN** the update runs
- **THEN** the probe holds the automatic parallax correction

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the probe uncorrected
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-038 fails

### Requirement: HTD-039 Irradiance volumes

When a light probe entity holds an irradiance volume, the Hearth PBR renderer shall light fragments inside the volume with diffuse light sampled from its voxel texture scaled by its intensity.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:338`, `crates/bevy_pbr/src/light_probe/irradiance_volume.rs:161`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an irradiance volume with a uniform voxel colour of 0.5 and a white diffuse cube inside
- **WHEN** the frame renders on native
- **THEN** the cube diffuse term equals 0.5 times the albedo

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the volume
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-039 fails

### Requirement: HTD-040 Environment map generation from a cubemap

When an entity holds a generated environment map light, the Hearth PBR renderer shall produce prefiltered specular and irradiance cubemaps from the source cubemap by downsampling and GGX filtering, and use them as an environment map light.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:269`, `crates/bevy_pbr/src/light_probe/generate.rs:103`, `crates/bevy_pbr/src/light_probe/generate.rs:922`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a generated environment map light over a sky cubemap
- **WHEN** generation runs
- **THEN** the specular map has a mip chain and the irradiance map is set

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that copies the source without filtering
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-040 fails

### Requirement: HTD-041 Lightmaps

While a mesh holds a lightmap, the Hearth PBR renderer shall add the lightmap sample, taken at the mesh second UV set mapped through the lightmap UV rectangle, to the diffuse term, with bicubic sampling for lightmaps that request it.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/lightmap/mod.rs:88`, `crates/bevy_pbr/src/lightmap/mod.rs:100`, `crates/bevy_pbr/src/lightmap/mod.rs:107`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a quad with a lightmap of uniform value 1 and a UV rectangle of the full image
- **WHEN** the frame renders without lights
- **THEN** the diffuse term equals the albedo

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that samples the first UV set
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-041 fails

### Requirement: HTD-042 Lights that skip lightmapped meshes

While a light has lightmapped mesh contribution off, the Hearth PBR renderer shall exclude that light from the diffuse lighting of lightmapped meshes.

Source: Bevy v0.20.1 `crates/bevy_light/src/point_light.rs:138`, `crates/bevy_light/src/ambient_light.rs:37`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a lightmapped quad and a point light with lightmapped mesh contribution off
- **WHEN** the frame renders
- **THEN** the quad diffuse term holds only the lightmap

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds the light
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-042 fails

### Requirement: HTD-043 Atmosphere presets

When an atmosphere is built from the Earth or Mars preset, the Hearth light module shall use the Bevy inner radius, outer radius, ground albedo and scattering medium for that planet.

Source: Bevy v0.20.1 `crates/bevy_light/src/atmosphere.rs:37`, `crates/bevy_light/src/atmosphere.rs:74`, `crates/bevy_light/src/atmosphere.rs:91`, `crates/bevy_light/src/atmosphere.rs:197`, `crates/bevy_light/src/atmosphere.rs:240`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the Earth preset
- **WHEN** its fields are read
- **THEN** they equal the Bevy Earth values

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with a Mars radius in the Earth preset
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-043 fails

### Requirement: HTD-044 Scattering medium

When a scattering medium is created, the Hearth light module shall hold its scattering terms, each with absorption, scattering, density falloff and phase function, multiply each term's absorption and scattering by the density multiplier, and sample falloff and phase curves at the given parameter.

Source: Bevy v0.20.1 `crates/bevy_light/src/atmosphere.rs:135`, `crates/bevy_light/src/atmosphere.rs:182`, `crates/bevy_light/src/atmosphere.rs:285`, `crates/bevy_light/src/atmosphere.rs:322`, `crates/bevy_light/src/atmosphere.rs:421`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a medium with one term of scattering 0.1 built with density multiplier 2
- **WHEN** the term is read
- **THEN** its scattering is 0.2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the multiplier
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-044 fails

### Requirement: HTD-045 Procedural atmosphere rendering

While a camera holds an atmosphere, the Hearth PBR renderer shall compute transmittance, multiscattering, sky-view and aerial-view lookup tables each frame and render the sky and aerial perspective from them in the selected atmosphere mode.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/atmosphere/mod.rs:97`, `crates/bevy_pbr/src/atmosphere/mod.rs:297`, `crates/bevy_pbr/src/atmosphere/mod.rs:423`, `crates/bevy_pbr/src/atmosphere/node.rs:23`, `crates/bevy_pbr/src/atmosphere/node.rs:147`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with the Earth atmosphere and a sun
- **WHEN** the frame renders
- **THEN** the zenith is blue and the horizon is brighter than the zenith

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips the multiscattering table
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-045 fails

### Requirement: HTD-046 Atmosphere environment map

When a light probe holds an atmosphere environment map light, the Hearth PBR renderer shall render the atmosphere into a cubemap of the requested size and use it as that probe's environment map.

Source: Bevy v0.20.1 `crates/bevy_light/src/probe.rs:306`, `crates/bevy_pbr/src/atmosphere/environment.rs:283`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a probe with an atmosphere environment map of size 256
- **WHEN** the frame renders
- **THEN** the probe uses a 256 cubemap of the sky

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the probe dark
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-046 fails

### Requirement: HTD-047 Atmosphere environment map size check

If an atmosphere environment map size is not a power of two in an axis, then the Hearth PBR renderer shall round that axis up to the next power of two, with a minimum of 1, and log a warning.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/atmosphere/environment.rs:190`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an atmosphere environment map size of 300 by 256
- **WHEN** validation runs
- **THEN** the size becomes 512 by 256 and one warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that accepts 300
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-047 fails
