# Hearth 3D: PBR materials

## ADDED Requirements

### Requirement: HTD-048 Standard material defaults

When a standard material is created with default values, the Hearth PBR renderer shall set a white base colour, black emissive, a perceptual roughness of 0.5, a metallic value of 0, a reflectance of 0.5, an index of refraction of 1.5 and opaque alpha mode.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/pbr_material.rs:858`, `crates/bevy_pbr/src/pbr_material.rs:871`, `crates/bevy_pbr/src/pbr_material.rs:895`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default standard material
- **WHEN** its fields are read
- **THEN** roughness is 0.5, metallic is 0, reflectance is 0.5 and ior is 1.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default roughness of 0.089
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-048 fails

### Requirement: HTD-049 Standard material from a colour

When a standard material is created from a colour, the Hearth PBR renderer shall use that colour as the base colour and choose the blend alpha mode for an alpha below 1 or the opaque alpha mode for an alpha of 1.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/pbr_material.rs:853`, `crates/bevy_pbr/src/pbr_material.rs:950`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a colour with alpha 0.5
- **WHEN** a material is created from it
- **THEN** the base colour is that colour and the alpha mode is Blend

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps Opaque
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-049 fails

### Requirement: HTD-050 UV transform flips

When a standard material is flipped horizontally or vertically, the Hearth PBR renderer shall pre-multiply its UV transform by the matching flip transform that maps u to 1 minus u or v to 1 minus v.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/pbr_material.rs:797`, `crates/bevy_pbr/src/pbr_material.rs:805`, `crates/bevy_pbr/src/pbr_material.rs:835`, `crates/bevy_pbr/src/pbr_material.rs:847`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an identity UV transform
- **WHEN** flip is called with horizontal true
- **THEN** UV (0.25, 0.5) maps to (0.75, 0.5)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that maps u to minus u
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-050 fails

### Requirement: HTD-051 Standard material shader data

When a standard material is prepared for rendering, the Hearth PBR renderer shall pack its factors and texture presence into one uniform with a flag bit per enabled texture and feature, and key the pipeline on the features that change shader code.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/pbr_material.rs:985`, `crates/bevy_pbr/src/pbr_material.rs:1027`, `crates/bevy_pbr/src/pbr_material.rs:1254`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a material with a base colour texture and no normal map
- **WHEN** its uniform is built
- **THEN** the base colour texture flag is set and the normal map flag is clear

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that sets every flag
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-051 fails

### Requirement: HTD-052 PBR lighting model

When a mesh with a standard material is lit, the Hearth PBR renderer shall compute the Bevy physically based shading: Lambertian diffuse with a GGX specular lobe, Smith visibility and Fresnel from reflectance and metallic, plus emissive, occlusion and normal mapping.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/lib.rs:126`, `crates/bevy_pbr/src/pbr_material.rs:27`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-06, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a rough white dielectric sphere under one directional light
- **WHEN** a pixel facing the light is read
- **THEN** its value matches the Bevy reference image within the tolerance of the visual test

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with Blinn-Phong specular
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-052 fails

### Requirement: HTD-053 PBR lookup textures

The Hearth PBR renderer shall provide the blue-noise, DFG and area-light lookup textures, with placeholder images for each lookup texture whose embedding asset feature is off.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/lib.rs:157`, `crates/bevy_pbr/src/lib.rs:170`, `crates/bevy_pbr/src/lib.rs:177`, `crates/bevy_pbr/src/lib.rs:444`, `crates/bevy_pbr/src/lib.rs:467`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-06, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a build without the bluenoise feature
- **WHEN** the PBR plugin starts
- **THEN** the blue-noise resource holds the placeholder image

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the resource missing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-053 fails

### Requirement: HTD-054 Material trait and plugin

When a material plugin is added for a material type, the Hearth PBR renderer shall render every mesh that holds a mesh-material component of that type with the material's vertex and fragment shaders, alpha mode, depth bias and bind group.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/material.rs:147`, `crates/bevy_pbr/src/material.rs:366`, `crates/bevy_pbr/src/material.rs:427`, `crates/bevy_pbr/src/mesh_material.rs:41`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a custom material that outputs red and a cube that uses it
- **WHEN** the frame renders
- **THEN** the cube pixels are red

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that renders with the standard material shader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-054 fails

### Requirement: HTD-055 Alpha mode pipeline key

When a material pipeline key is built, the Hearth PBR renderer shall map premultiplied and additive alpha to premultiplied blending, blend to alpha blending, multiply to multiply blending, mask to discard, alpha-to-coverage to coverage blending with MSAA on or discard with MSAA off, and opaque to no flag.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/material.rs:689`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** alpha-to-coverage with MSAA off
- **WHEN** the pipeline key is built
- **THEN** the key holds the discard flag

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns the coverage flag with MSAA off
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-055 fails

### Requirement: HTD-056 Tonemapping pipeline key

When a material pipeline key is built for a view, the Hearth PBR renderer shall select the tonemapping method bits from the view tonemapping, with none and linear sharing the linear method.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/material.rs:705`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a view with tonemapping None
- **WHEN** the key is built
- **THEN** the key holds the linear method

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that maps None to Reinhard
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-056 fails

### Requirement: HTD-057 Material pipeline specialisation cache

When a mesh, its material or its view key changes, the Hearth PBR renderer shall respecialise the pipeline for that entity and view, and otherwise reuse the cached pipeline.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/material.rs:838`, `crates/bevy_pbr/src/material.rs:872`, `crates/bevy_pbr/src/material.rs:912`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an entity rendered for two frames with no change
- **WHEN** specialisation runs twice
- **THEN** the second run does no specialisation

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that respecialises every frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-057 fails

### Requirement: HTD-058 Material mesh queueing by phase

When material meshes are queued, the Hearth PBR renderer shall put opaque meshes in the opaque phase, masked meshes in the alpha-mask phase, transmissive meshes in the transmissive phase and blended meshes in the transparent phase sorted back to front.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/material.rs:1189`, `crates/bevy_pbr/src/material.rs:1514`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-03, BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** one opaque, one masked and two blended meshes
- **WHEN** meshes are queued
- **THEN** the transparent phase holds the two blended meshes with the far one first

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that sorts blended meshes front to back
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-058 fails

### Requirement: HTD-059 Default opaque renderer method

The Hearth PBR renderer shall render each opaque material with the renderer method that the material selects, falling back to the default opaque renderer method resource, which defaults to forward.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/material.rs:1466`, `crates/bevy_pbr/src/material.rs:1469`, `crates/bevy_pbr/src/material.rs:1473`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app without changes to the default opaque renderer method
- **WHEN** an opaque cube is queued
- **THEN** it goes to the forward opaque phase

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that defaults to deferred
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-059 fails

### Requirement: HTD-060 Extended materials

When an extended material pairs a base material with an extension, the Hearth PBR renderer shall use the extension's shaders where it defines them and the base material's shaders otherwise, binding both materials' data.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/extended_material.rs:31`, `crates/bevy_pbr/src/extended_material.rs:151`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a standard material extended with a fragment shader that multiplies the colour by 0.5
- **WHEN** the frame renders
- **THEN** pixels are half the base colour

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the extension fragment shader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-060 fails

### Requirement: HTD-061 Parallax mapping

While a standard material has a depth map, the Hearth PBR renderer shall offset texture coordinates by parallax occlusion mapping by default, or by relief mapping with the configured step count, defaulting to 5 steps.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/parallax.rs:16`, `crates/bevy_pbr/src/parallax.rs:39`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a material with a depth map and no method set
- **WHEN** the material key is built
- **THEN** the method is Occlusion

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that defaults to Relief
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-061 fails

### Requirement: HTD-062 Gltf material conversion

When a glTF material is converted to a standard material, the Hearth PBR renderer shall copy base colour, metallic, roughness, emissive, normal, occlusion, alpha mode, double-sidedness and the supported KHR material extensions with their textures.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/gltf.rs:33`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a glTF material with metallic 1 and roughness 0.2
- **WHEN** it is converted
- **THEN** the standard material has metallic 1 and roughness 0.2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that swaps metallic and roughness
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-062 fails

### Requirement: HTD-063 Material allocator diagnostics

Where the material allocator diagnostic plugin is added for a material type, the Hearth PBR renderer shall publish the slab count, slab size and allocation count of that type under the paths material_allocator_slabs, material_allocator_slabs_size and material_allocator_allocations followed by the type name.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/diagnostic.rs:16`, `crates/bevy_pbr/src/diagnostic.rs:41`, `crates/bevy_pbr/src/diagnostic.rs:49`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the diagnostic plugin and one standard material
- **WHEN** a frame runs
- **THEN** the three diagnostics for the standard material path hold values

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that publishes no allocation count
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-063 fails

### Requirement: HTD-064 Forward decals

While an entity holds a forward decal with a forward decal material, the Hearth PBR renderer shall project the material onto the surfaces behind the decal quad by depth, fading by the configured depth fade factor.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/decal/forward.rs:26`, `crates/bevy_pbr/src/decal/forward.rs:65`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a forward decal over a plane
- **WHEN** the frame renders
- **THEN** the decal texture appears on the plane only within the decal bounds

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws the decal quad flat
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-064 fails

### Requirement: HTD-065 Clustered decals

When a clustered decal is spawned, the Hearth PBR renderer shall project up to 4 decal textures onto surfaces inside its box along its positive Z axis and expose its tag value to the shader.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/decal/clustered.rs:1`, `crates/bevy_pbr/src/decal/clustered.rs:64`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a clustered decal over a plane on native
- **WHEN** the frame renders
- **THEN** the decal base colour appears inside the box only

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that projects along negative Z
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-065 fails
