# Hearth 3D: Mesh pipeline, skinning, morphs and wireframes

## ADDED Requirements

### Requirement: HTD-066 Mesh render plugin

When the mesh render plugin is added, the Hearth PBR renderer shall extract every visible 3D mesh with its transform, previous transform, flags and material into the render world each frame, building mesh uniforms on the CPU or on the GPU.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/mesh.rs:116`, `crates/bevy_pbr/src/render/mesh.rs:1811`, `crates/bevy_pbr/src/render/mesh.rs:1953`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-03, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** one visible and one hidden mesh
- **WHEN** extraction runs
- **THEN** the render world holds one mesh instance

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that extracts hidden meshes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-066 fails

### Requirement: HTD-067 GPU culled entity tracking

When meshes are culled on the GPU, the Hearth PBR renderer shall track culled entities in a bitset and iterate exactly the zero bits of that bitset in ascending order during mesh collection.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/mesh.rs:1719`, `crates/bevy_pbr/src/render/mesh.rs:2287`, `crates/bevy_pbr/src/render/mesh.rs:4889`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: atomic_u64_zero_bit_iter (`crates/bevy_pbr/src/render/mesh.rs:4890`).

#### Scenario: Acceptance

- **GIVEN** the bitset words of the Bevy zero-bit iterator test
- **WHEN** the zero bits are iterated
- **THEN** the indices equal the zero bit positions in ascending order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that yields set bits
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-067 fails

### Requirement: HTD-068 Mesh pipeline key round trips

When a mesh pipeline key is built from an MSAA sample count, a target format or a primitive topology with strip index format, the Hearth PBR renderer shall return the same value from the matching getter.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/mesh.rs:3095`, `crates/bevy_pbr/src/render/mesh.rs:3214`, `crates/bevy_pbr/src/render/mesh.rs:3246`, `crates/bevy_pbr/src/render/mesh.rs:4881`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: mesh_key_msaa_samples (`crates/bevy_pbr/src/render/mesh.rs:4882`).

#### Scenario: Acceptance

- **GIVEN** each sample count 1, 2, 4, 8, 16, 32, 64 and 128
- **WHEN** a key is built and read back
- **THEN** the sample count is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that stores the count in 3 bits
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-068 fails

### Requirement: HTD-069 Mesh pipeline specialisation

When a mesh pipeline is specialised, the Hearth PBR renderer shall add vertex attributes and shader definitions for the attributes present on the mesh, for skinning and morph targets, and for the view features in the key.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/mesh.rs:2757`, `crates/bevy_pbr/src/render/mesh.rs:3327`, `crates/bevy_pbr/src/render/mesh.rs:359`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a mesh with normals and UVs but no tangents
- **WHEN** its pipeline is specialised
- **THEN** the shader defines VERTEX_NORMALS and VERTEX_UVS and not VERTEX_TANGENTS

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that always defines VERTEX_TANGENTS
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-069 fails

### Requirement: HTD-070 Mesh draw commands and bind groups

When a mesh phase item is drawn, the Hearth PBR renderer shall bind the view, view binding array, mesh and material bind groups and issue an indexed or non-indexed draw, direct or indirect, for the item's batch range.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/mesh.rs:3998`, `crates/bevy_pbr/src/render/mesh.rs:4432`, `crates/bevy_pbr/src/render/mesh.rs:4657`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-03, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a batch of 3 instances of one indexed mesh
- **WHEN** the item is drawn
- **THEN** one indexed draw with instance count 3 is recorded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that records 3 draws
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-070 fails

### Requirement: HTD-071 Mesh bind group layouts

The Hearth PBR renderer shall provide mesh bind group layouts for plain, lightmapped, skinned, skinned with motion vectors, morphed, morphed with motion vectors, morphed and skinned, and morphed and skinned with motion vectors meshes.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/mesh_bindings.rs:207`, `crates/bevy_pbr/src/render/mesh_bindings.rs:246`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a skinned mesh with motion vectors
- **WHEN** its bind group is built
- **THEN** it uses the skinned motion layout with current and previous joint buffers

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that omits previous joints
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-071 fails

### Requirement: HTD-072 Mesh view bindings

When a view is prepared, the Hearth PBR renderer shall bind the view uniform, lights, shadow maps, clusters, globals, fog, light probes, screen-space reflection and ambient occlusion data, prepass textures and the tonemapping lookup texture at bindings 18 and 19.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/mesh_view_bindings.rs:71`, `crates/bevy_pbr/src/render/mesh_view_bindings.rs:72`, `crates/bevy_pbr/src/render/mesh_view_bindings.rs:632`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-04, BG-09, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a view with tonemapping TonyMcMapface
- **WHEN** view bind groups are prepared
- **THEN** binding 18 holds the lookup texture and binding 19 its sampler

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that binds the lookup texture at 20
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-072 fails

### Requirement: HTD-073 Skinning

When a skinned mesh is rendered, the Hearth PBR renderer shall transform each vertex by the weighted sum of up to 4 joint matrices from at most 256 joints, reading joints from storage buffers on devices that have them and from uniform buffers on other devices.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/skin.rs:28`, `crates/bevy_pbr/src/render/skin.rs:171`, `crates/bevy_pbr/src/render/skin.rs:176`, `crates/bevy_pbr/src/render/skin.rs:272`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a two-joint skin with joint 1 rotated 90 degrees and a vertex weighted fully to joint 1
- **WHEN** the mesh renders
- **THEN** the vertex is rotated 90 degrees

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores weights
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-073 fails

### Requirement: HTD-074 Morph targets

When a mesh with morph targets is rendered, the Hearth PBR renderer shall add the weighted sum of each target's position, normal and tangent displacements to the base vertex using the current morph weights.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/morph.rs:104`, `crates/bevy_pbr/src/render/morph.rs:249`, `crates/bevy_pbr/src/render/morph.rs:350`, `crates/bevy_pbr/src/render/mesh_bindings.rs:21`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-04, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a quad with one morph target that moves a vertex by (0, 1, 0) and weight 0.5
- **WHEN** the mesh renders
- **THEN** the vertex moved by (0, 0.5, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that applies weight 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-074 fails

### Requirement: HTD-075 GPU mesh preprocessing

Where the device supports compute shaders, the Hearth PBR renderer shall build mesh uniforms, frustum-cull instances and write indirect draw parameters on the GPU in early and late passes, producing the same visible set that CPU building produces.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/gpu_preprocess.rs:85`, `crates/bevy_pbr/src/render/gpu_preprocess.rs:790`, `crates/bevy_pbr/src/render/gpu_preprocess.rs:1006`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** 100 cubes, half outside the frustum, on a native device
- **WHEN** preprocessing runs
- **THEN** 50 instances are drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips culling
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-075 fails

### Requirement: HTD-076 CPU mesh building fallback

If the device lacks compute shaders, then the Hearth PBR renderer shall build mesh uniforms on the CPU and cull with the CPU visibility results.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/gpu_preprocess.rs:85`, `crates/bevy_pbr/src/render/mesh.rs:1811`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the WebGL2 path and 100 cubes, half outside the frustum
- **WHEN** the frame renders
- **THEN** 50 instances are drawn and no compute pass is recorded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that records a compute pass
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-076 fails

### Requirement: HTD-077 Wireframe selection

While the wireframe config is global, the Hearth PBR renderer shall draw a wireframe for every mesh without the no-wireframe component, and otherwise only for meshes with the wireframe component.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/wireframe.rs:75`, `crates/bevy_pbr/src/wireframe.rs:203`, `crates/bevy_pbr/src/wireframe.rs:881`, `crates/bevy_pbr/src/wireframe.rs:904`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** global wireframes on and two cubes, one with the no-wireframe component
- **WHEN** the frame renders on native
- **THEN** one cube has a wireframe

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws both
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-077 fails

### Requirement: HTD-078 Wireframe appearance

When a wireframe is drawn, the Hearth PBR renderer shall take its colour, line width and topology from the entity wireframe components, falling back to the config defaults, draw lines wider than one pixel by vertex pulling, and draw over occluders in x-ray mode.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/wireframe.rs:856`, `crates/bevy_pbr/src/wireframe.rs:865`, `crates/bevy_pbr/src/wireframe.rs:886`, `crates/bevy_pbr/src/wireframe.rs:899`, `crates/bevy_pbr/src/wireframe.rs:558`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a wireframe cube with a red wireframe colour and default config colour white
- **WHEN** the frame renders on native
- **THEN** the lines are red

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses the config colour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-078 fails

### Requirement: HTD-079 Wireframe feature check

If the device lacks line polygon mode or immediates support, then the Hearth PBR renderer shall log a warning naming the required features and leave the wireframe render systems unregistered.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/wireframe.rs:129`, `crates/bevy_pbr/src/wireframe.rs:132`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a device without line polygon mode
- **WHEN** the wireframe plugin starts
- **THEN** one warning is logged and no wireframe pipeline is built

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that panics
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-079 fails
