# Hearth 3D: PBR materials

## ADDED Requirements

### Requirement: HTD-048 Standard material defaults

When a standard material is created with default values, the Hearth PBR renderer shall set a white base colour, black emissive, perceptual roughness 0.5, metallic 0, reflectance 0.5, index of refraction 1.5, back-face culling and the opaque alpha mode.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/pbr_material.rs:858`, `crates/bevy_pbr/src/pbr_material.rs:863`, `crates/bevy_pbr/src/pbr_material.rs:871`, `crates/bevy_pbr/src/pbr_material.rs:895`, `crates/bevy_pbr/src/pbr_material.rs:933`, `crates/bevy_pbr/src/pbr_material.rs:936`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default standard material
- **WHEN** its fields are read
- **THEN** base colour is white, emissive is black, roughness is 0.5, metallic is 0, reflectance is 0.5, ior is 1.5, cull mode is Back and alpha mode is Opaque

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default roughness of 0.089
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-048 fails

### Requirement: HTD-049 Standard material from a colour

When a standard material is created from a colour, the Hearth PBR renderer shall use it as the base colour, pick the blend alpha mode for alpha below 1 and otherwise the opaque one, and keep every other field at its default.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/pbr_material.rs:853`, `crates/bevy_pbr/src/pbr_material.rs:950`, `crates/bevy_pbr/src/pbr_material.rs:954`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a colour with alpha 0.5
- **WHEN** a material is created from it
- **THEN** the base colour is that colour and the alpha mode is Blend

#### Scenario: Alpha of one

- **GIVEN** a colour with alpha 1
- **WHEN** a material is created from it
- **THEN** the alpha mode is Opaque and roughness is 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps Opaque
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-049 fails

### Requirement: HTD-050 UV transform flips

When a standard material is flipped horizontally or vertically, the Hearth PBR renderer shall pre-multiply its UV transform by the flip that maps u to 1 minus u or v to 1 minus v, horizontal before vertical.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/pbr_material.rs:797`, `crates/bevy_pbr/src/pbr_material.rs:805`, `crates/bevy_pbr/src/pbr_material.rs:835`, `crates/bevy_pbr/src/pbr_material.rs:839`, `crates/bevy_pbr/src/pbr_material.rs:847`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an identity UV transform
- **WHEN** flip is called with horizontal true
- **THEN** UV (0.25, 0.5) maps to (0.75, 0.5)

#### Scenario: Both axes

- **GIVEN** an identity UV transform
- **WHEN** flip is called with horizontal and vertical true
- **THEN** UV (0.25, 0.25) maps to (0.75, 0.75)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that maps u to minus u
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-050 fails

### Requirement: HTD-051 Standard material shader data

When a standard material is prepared for rendering, the Hearth PBR renderer shall pack its factors, a flag bit per present texture or enabled feature and its alpha mode into one uniform, and key the pipeline on cull mode, normal map, relief mapping, transmission, clearcoat, anisotropy, non-default UV channels and depth bias.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/pbr_material.rs:985`, `crates/bevy_pbr/src/pbr_material.rs:1082`, `crates/bevy_pbr/src/pbr_material.rs:1190`, `crates/bevy_pbr/src/pbr_material.rs:1254`, `crates/bevy_pbr/src/pbr_material.rs:1284`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a material with a base colour texture and no occlusion texture
- **WHEN** its uniform is built
- **THEN** the base colour texture flag is set, the occlusion texture flag is clear and the alpha cutoff is 0.5

#### Scenario: Normal map key

- **GIVEN** a material with an Rgba8Unorm normal map texture and flip_normal_map_y false
- **WHEN** its pipeline key and uniform are built
- **THEN** the key holds the normal map bit and the uniform flags hold neither the two-component normal map bit nor the flip normal map Y bit

#### Scenario: Mask cutoff

- **GIVEN** a material with alpha mode Mask 0.3
- **WHEN** its uniform is built
- **THEN** the alpha mode bits encode Mask and the alpha cutoff is 0.3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that sets every flag
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-051 fails

### Requirement: HTD-052 PBR lighting model

When a lit standard material is shaded by a directional, point or spot light, the Hearth PBR renderer shall add Burley diffuse to GGX specular with correlated Smith visibility, Schlick Fresnel with F0 mixed from 0.16 times the squared tinted reflectance toward base colour by metallic and multiscatter compensation, clamp perceptual roughness to 0.089 through 1, apply the normal map to the shading normal and occlusion to indirect light, and add emissive light.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/pbr_lighting.wesl:405`, `crates/bevy_pbr/src/render/pbr_lighting.wesl:510`, `crates/bevy_pbr/src/render/pbr_lighting.wesl:546`, `crates/bevy_pbr/src/render/pbr_functions.wesl:284`, `crates/bevy_pbr/src/render/pbr_lighting.wesl:861`, `crates/bevy_pbr/src/pbr_material.rs:1221`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-06, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a rough white dielectric sphere under one directional light
- **WHEN** a pixel facing the light is read
- **THEN** its value matches the Bevy reference image within the tolerance of the visual test

#### Scenario: Roughness clamp

- **GIVEN** a material with perceptual roughness 0
- **WHEN** the specular term is computed
- **THEN** it equals the term for perceptual roughness 0.089

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with Blinn-Phong specular
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-052 fails

### Requirement: HTD-053 PBR lookup textures

When the PBR plugin is built, the Hearth PBR renderer shall insert each blue-noise, area-light and DFG lookup resource that the render world does not report as added since its last change tick, using the embedded texture of each enabled lookup feature or else a 1x1 magenta blue-noise image, a 1x1x2 zero area-light image or an empty DFG handle.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/lib.rs:271`, `crates/bevy_pbr/src/lib.rs:293`, `crates/bevy_pbr/src/lib.rs:323`, `crates/bevy_pbr/src/lib.rs:349`, `crates/bevy_pbr/src/lib.rs:444`, `crates/bevy_pbr/src/lib.rs:467`, `crates/bevy_pbr/src/render/pbr_lighting.wesl:527`, `crates/bevy_ecs/src/world/mod.rs:2209`.

Known Bevy quirk: the presence check is is_resource_added, not contains_resource, so a lookup resource inserted before the render world last cleared its change trackers is replaced, crates/bevy_pbr/src/lib.rs:273.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-06, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a build without the bluenoise_texture feature
- **WHEN** the PBR plugin starts
- **THEN** the blue-noise resource holds the 1x1 Rgba8Unorm placeholder image

#### Scenario: Newly added resource kept

- **GIVEN** a render world where a DFG lookup resource was inserted after its change trackers were last cleared
- **WHEN** the PBR plugin is built
- **THEN** that resource is kept

#### Scenario: Older resource replaced

- **GIVEN** a render world holding a DFG lookup resource inserted before its change trackers were last cleared
- **WHEN** the PBR plugin is built
- **THEN** the plugin inserts its own DFG lookup resource over it

#### Scenario: DFG fallback

- **GIVEN** a build without the dfg_lut feature
- **WHEN** a lit pixel is shaded
- **THEN** the split-sum term comes from the polynomial approximation, not a texture

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the resource missing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-053 fails

### Requirement: HTD-054 Material trait and plugin

When a material plugin is added for a material type, the Hearth PBR renderer shall draw each visible mesh entity holding a mesh-material component of that type with the material vertex and fragment shaders or else the default mesh shaders, the material alpha mode and the material bind group at index 3.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/material.rs:319`, `crates/bevy_pbr/src/material.rs:442`, `crates/bevy_pbr/src/material.rs:534`, `crates/bevy_pbr/src/material.rs:750`, `crates/bevy_pbr/src/material.rs:588`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a custom material that outputs red and a cube that uses it
- **WHEN** the frame renders
- **THEN** the cube pixels are red

#### Scenario: Default shaders

- **GIVEN** a custom material that returns the default shader reference for both stages
- **WHEN** its pipeline is specialised
- **THEN** the default mesh vertex and fragment shaders are used

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that renders with the standard material shader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-054 fails

### Requirement: HTD-055 Alpha mode pipeline key

When a material pipeline key is built, the Hearth PBR renderer shall map premultiplied and additive alpha to premultiplied blending, blend to alpha blending, multiply to multiply blending, mask to discard, alpha-to-coverage to coverage blending with MSAA on or discard with MSAA off, and opaque to no flag.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/material.rs:689`, `crates/bevy_pbr/src/material.rs:1109`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** alpha-to-coverage with MSAA off
- **WHEN** the pipeline key is built
- **THEN** the key holds the discard flag

#### Scenario: Coverage with MSAA

- **GIVEN** alpha-to-coverage with 4 MSAA samples
- **WHEN** the pipeline key is built
- **THEN** the key holds the alpha-to-coverage flag

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns the coverage flag with MSAA off
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-055 fails

### Requirement: HTD-056 Tonemapping pipeline key

When the tonemapping pipeline key is computed, the Hearth PBR renderer shall return the method bits of the tonemapping, linear for both none and linear, and add them with the tonemap-in-shader bit to a view key only for a non-HDR view whose tonemapping is not none.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/material.rs:705`, `crates/bevy_pbr/src/render/mesh.rs:485`, `crates/bevy_pbr/src/render/mesh.rs:490`, `crates/bevy_render/src/view/mod.rs:339`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the tonemapping key function and tonemapping None
- **WHEN** the key is computed
- **THEN** the key holds the linear method

#### Scenario: Disabled tonemapping

- **GIVEN** a non-HDR view with tonemapping None
- **WHEN** its view key is built
- **THEN** the key holds no tonemap-in-shader bit

#### Scenario: HDR view

- **GIVEN** an HDR view with AgX tonemapping
- **WHEN** its view key is built
- **THEN** the key holds no tonemap-in-shader bit

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that maps None to Reinhard
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-056 fails

### Requirement: HTD-057 Material pipeline specialisation cache

When the mesh or material component or asset of an entity changes or is removed, or a view key changes, the Hearth PBR renderer shall drop the cached pipeline of that entity, or of every entity in that view, respecialise each entity still holding both components, and otherwise reuse the cached pipeline.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/material.rs:912`, `crates/bevy_pbr/src/material.rs:949`, `crates/bevy_pbr/src/material.rs:838`, `crates/bevy_pbr/src/material.rs:1048`, `crates/bevy_pbr/src/material.rs:1071`, `crates/bevy_pbr/src/material.rs:1176`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an entity rendered for two frames with no change
- **WHEN** specialisation runs twice
- **THEN** the second run does no specialisation

#### Scenario: View key change

- **GIVEN** a view whose MSAA sample count changes
- **WHEN** specialisation runs
- **THEN** every cached pipeline for that view is cleared and respecialised

#### Scenario: Component removed

- **GIVEN** an entity with a cached pipeline whose mesh-material component is removed
- **WHEN** specialisation runs
- **THEN** its cached pipeline is dropped and not respecialised

#### Scenario: Asset not loaded

- **GIVEN** an entity whose material asset is not yet prepared
- **WHEN** specialisation runs
- **THEN** the entity is held as pending and retried next frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that respecialises every frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-057 fails

### Requirement: HTD-058 Material mesh queueing by phase

When material meshes are queued, the Hearth PBR renderer shall put forward opaque and alpha-to-coverage meshes in the opaque phase, forward masked meshes in the alpha-mask phase, meshes reading the transmission texture in the transmissive phase for views with screen-space transmission, and blended meshes in the transparent phase sorted back to front.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/material.rs:1189`, `crates/bevy_pbr/src/material.rs:1301`, `crates/bevy_pbr/src/material.rs:1350`, `crates/bevy_pbr/src/material.rs:1749`, `crates/bevy_core_pipeline/src/core_3d/mod.rs:431`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-03, BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** one opaque, one masked and two blended meshes
- **WHEN** meshes are queued and the transparent phase is sorted
- **THEN** the transparent phase holds the two blended meshes with the far one first by view-space depth of the mesh AABB centre plus depth bias

#### Scenario: No screen-space transmission

- **GIVEN** a transmissive material and a view without screen-space transmission
- **WHEN** meshes are queued
- **THEN** the mesh goes to the phase given by its alpha mode

#### Scenario: Deferred opaque

- **GIVEN** an opaque material resolved to the deferred method
- **WHEN** meshes are queued
- **THEN** the mesh is not added to the forward opaque phase

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that sorts blended meshes front to back
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-058 fails

### Requirement: HTD-059 Default opaque renderer method

The Hearth PBR renderer shall render each opaque or masked material with the renderer method that it selects, resolving auto to the default opaque renderer method resource (default forward), except that in a view with screen-space transmission a material reading the transmission texture goes to the transmissive phase.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/material.rs:1466`, `crates/bevy_pbr/src/material.rs:1738`, `crates/bevy_pbr/src/material.rs:1750`, `crates/bevy_material/src/opaque.rs:23`, `crates/bevy_pbr/src/pbr_material.rs:1425`, `crates/bevy_pbr/src/pbr_material.rs:1434`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app without changes to the default opaque renderer method
- **WHEN** an opaque standard material cube is queued
- **THEN** it goes to the forward opaque phase

#### Scenario: Diffuse transmission

- **GIVEN** a default opaque renderer method of deferred and a standard material with auto method and diffuse transmission 0.5
- **WHEN** the material is prepared
- **THEN** its renderer method is forward

#### Scenario: Transmissive opaque material

- **GIVEN** a default opaque renderer method of deferred, a view with screen-space transmission and an opaque standard material with specular transmission 0.5
- **WHEN** the mesh is queued
- **THEN** it goes to the transmissive phase

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that defaults to deferred
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-059 fails

### Requirement: HTD-060 Extended materials

When an extended material pairs a base material with an extension, the Hearth PBR renderer shall use the extension shaders where it defines them and the base shaders otherwise, take any alpha mode that the extension sets, bind both materials in one bind group and run the base specialisation before the extension one.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/extended_material.rs:31`, `crates/bevy_pbr/src/extended_material.rs:151`, `crates/bevy_pbr/src/extended_material.rs:237`, `crates/bevy_pbr/src/extended_material.rs:244`, `crates/bevy_pbr/src/extended_material.rs:336`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a standard material extended with a fragment shader that multiplies the colour by 0.5
- **WHEN** the frame renders
- **THEN** pixels are half the base colour

#### Scenario: Base vertex shader

- **GIVEN** an extension that defines no vertex shader
- **WHEN** the pipeline is specialised
- **THEN** the base material vertex shader is used

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the extension fragment shader
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-060 fails

### Requirement: HTD-061 Parallax mapping

While a standard material has a depth map and the mesh has UVs and tangents, the Hearth PBR renderer shall offset texture coordinates by parallax occlusion mapping by default, or by relief mapping with the configured binary search step count, leaving them unchanged for a maximum layer count below 1.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/parallax.rs:16`, `crates/bevy_pbr/src/parallax.rs:39`, `crates/bevy_pbr/src/pbr_material.rs:942`, `crates/bevy_pbr/src/render/pbr_fragment.wesl:139`, `crates/bevy_pbr/src/render/parallax_mapping.wesl:50`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a material with a depth map and no method set
- **WHEN** the material key and uniform are built
- **THEN** the method is Occlusion, the relief mapping key bit is clear and the relief step count is 0

#### Scenario: Relief constant

- **GIVEN** a material using the default relief mapping constant
- **WHEN** the uniform is built
- **THEN** the relief step count is 5 and the relief mapping key bit is set

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that defaults to Relief
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-061 fails

### Requirement: HTD-062 Gltf material conversion

When a parsed glTF material is converted to a standard material, the Hearth PBR renderer shall copy its colours, factors, specular transmission, thickness, ior, attenuation, clearcoat, anisotropy, textures with their UV channels, double-sidedness, cull mode, unlit flag, alpha mode and UV transform, and take every other field, diffuse transmission included, from the defaults.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/gltf.rs:33`, `crates/bevy_pbr/src/gltf.rs:97`, `crates/bevy_pbr/src/gltf.rs:132`, `crates/bevy_pbr/src/gltf.rs:152`, `crates/bevy_pbr/src/lib.rs:251`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a glTF material with metallic 1 and roughness 0.2
- **WHEN** it is converted
- **THEN** the standard material has metallic 1 and roughness 0.2

#### Scenario: Defaulted fields

- **GIVEN** any glTF material
- **WHEN** it is converted
- **THEN** the depth map is empty, the parallax method is Occlusion and diffuse transmission is 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that swaps metallic and roughness
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-062 fails

### Requirement: HTD-063 Material allocator diagnostics

Where the material allocator diagnostic plugin is added for a material type, the Hearth PBR renderer shall publish the slab count, slab byte size and allocation count of that type under material_allocator_slabs, material_allocator_slabs_size and material_allocator_allocations, each joined by a slash to the type name.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/diagnostic.rs:33`, `crates/bevy_pbr/src/diagnostic.rs:41`, `crates/bevy_pbr/src/diagnostic.rs:54`, `crates/bevy_pbr/src/diagnostic.rs:93`, `crates/bevy_pbr/src/diagnostic.rs:111`, `crates/bevy_diagnostic/src/diagnostic.rs:63`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the diagnostic plugin for the standard material and one standard material
- **WHEN** frames run
- **THEN** the three diagnostics under the standard material type name hold values

#### Scenario: Default suffix

- **GIVEN** the plugin built with its default value
- **WHEN** the allocation diagnostic is registered
- **THEN** its suffix is a space followed by materials, and the slab and size suffixes are a space followed by slabs and by bytes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that publishes no allocation count
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-063 fails

### Requirement: HTD-064 Forward decals

Where the render backend is not WebGL2 or the view has MSAA off, while an entity holds a forward decal with a forward decal material and the camera has a depth prepass, the Hearth PBR renderer shall shift the decal quad UVs by the depth difference to the prepass surface and cap the alpha by 1 minus that distance over the depth fade factor, which defaults to 8 and is floored at 0.001.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/decal/forward.rs:65`, `crates/bevy_pbr/src/decal/forward.rs:109`, `crates/bevy_pbr/src/decal/forward.rs:155`, `crates/bevy_pbr/src/decal/forward.wesl:49`, `crates/bevy_pbr/src/render/pbr.wesl:111`, `crates/bevy_pbr/src/render/mesh_view_bindings.rs:884`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a forward decal over a plane with a camera that has a depth prepass
- **WHEN** the frame renders
- **THEN** the decal texture appears on the plane and fades out as the surface moves away from the quad

#### Scenario: Default mesh

- **GIVEN** a forward decal entity spawned with no mesh handle
- **WHEN** it is added
- **THEN** its mesh is the shared 1x1 decal quad

#### Scenario: WebGL2 with MSAA

- **GIVEN** the WebGL2 render backend and a camera with a depth prepass and 4 MSAA samples
- **WHEN** the main pass view bind group is built
- **THEN** it binds no depth prepass texture

#### Scenario: Opaque decal

- **GIVEN** a forward decal material with alpha mode Opaque
- **WHEN** the frame renders
- **THEN** the depth fade has no visible effect

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws the decal quad flat
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-064 fails

### Requirement: HTD-065 Clustered decals

Where clustered decals are usable on the platform, when a visible clustered decal is extracted, the Hearth PBR renderer shall project up to 4 decal textures onto surfaces inside its unit box along its positive Z axis and expose its tag value to the shader.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/decal/clustered.rs:58`, `crates/bevy_pbr/src/decal/clustered.rs:319`, `crates/bevy_pbr/src/decal/clustered.rs:575`, `crates/bevy_pbr/src/decal/clustered.wesl:120`, `crates/bevy_pbr/src/decal/clustered.wesl:135`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a clustered decal over a plane on a platform where clustered decals are usable
- **WHEN** the frame renders
- **THEN** the decal base colour appears inside the box only

#### Scenario: Unusable platform

- **GIVEN** a build without the pbr_clustered_decals feature or without binding array support
- **WHEN** a clustered decal is spawned
- **THEN** no decal is projected and rendering continues

#### Scenario: Hidden decal

- **GIVEN** a clustered decal whose view visibility is false
- **WHEN** decals are extracted
- **THEN** it is not added to the decal buffer

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that projects along negative Z
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-065 fails
