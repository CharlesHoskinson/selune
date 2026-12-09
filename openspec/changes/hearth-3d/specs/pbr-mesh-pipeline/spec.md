# Hearth 3D: Mesh pipeline, skinning, morphs and wireframes

## ADDED Requirements

### Requirement: HTD-066 Mesh render plugin

When the mesh render plugin is added, the Hearth PBR renderer shall keep a render mesh instance with transform, previous transform, mesh flags and material binding for each mesh entity whose view visibility is set, on the GPU path (GPU instance building on, GPU preprocessing available) re-extracting only meshes with changed or removed components or queued for re-extraction, and on the CPU path re-extracting every visible mesh each frame, a missing previous transform set to the current one.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/mesh.rs:116`, `crates/bevy_pbr/src/render/mesh.rs:249`, `crates/bevy_pbr/src/render/mesh.rs:258`, `crates/bevy_pbr/src/render/mesh.rs:1853`, `crates/bevy_pbr/src/render/mesh.rs:1887`, `crates/bevy_pbr/src/render/mesh.rs:1953`, `crates/bevy_pbr/src/render/mesh.rs:2034`, `crates/bevy_pbr/src/render/mesh.rs:2167`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-03, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** one visible and one hidden mesh
- **WHEN** extraction runs
- **THEN** the render world holds one mesh instance

#### Scenario: Missing previous transform

- **GIVEN** a visible mesh without a previous global transform on the CPU building path
- **WHEN** extraction runs
- **THEN** its previous transform equals its current transform

#### Scenario: Unchanged mesh on the GPU building path

- **GIVEN** GPU mesh building and a visible mesh extracted on the previous frame with no component changed since
- **WHEN** extraction runs
- **THEN** the mesh is not re-extracted and its render mesh instance is kept

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that extracts hidden meshes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-066 fails

### Requirement: HTD-067 GPU culled entity tracking

While meshes are built on the GPU, when a mesh entity with GPU culling becomes visible, changes render layers or becomes invisible, the Hearth PBR renderer shall record the change in the GPU culled entity set and add the entity to or remove it from the visible mesh list of each camera and shadow view whose render layers intersect the entity render layers.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/mesh.rs:1719`, `crates/bevy_pbr/src/render/mesh.rs:1771`, `crates/bevy_pbr/src/render/mesh.rs:1800`, `crates/bevy_pbr/src/render/mesh.rs:2287`, `crates/bevy_pbr/src/render/mesh.rs:2329`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** GPU mesh building, a GPU-culled mesh on render layer 1, one camera on layer 0 and one camera on layer 1
- **WHEN** the mesh becomes visible
- **THEN** only the layer 1 camera visible mesh list holds the mesh

#### Scenario: Becomes invisible

- **GIVEN** the same mesh already in the layer 1 camera list
- **WHEN** the mesh becomes invisible
- **THEN** the mesh is removed from that list and recorded as removed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores render layers
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-067 fails

### Requirement: HTD-068 Mesh pipeline key round trips

When a mesh pipeline key is built from a power-of-two MSAA sample count from 1 to 128, a supported target format or a primitive topology with a strip index format, the Hearth PBR renderer shall return the same value from the matching getter, returning no strip index format for non-strip topologies.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/mesh.rs:3095`, `crates/bevy_pbr/src/render/mesh.rs:3214`, `crates/bevy_pbr/src/render/mesh.rs:3239`, `crates/bevy_pbr/src/render/mesh.rs:3246`, `crates/bevy_pbr/src/render/mesh.rs:3282`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: mesh_key_msaa_samples (`crates/bevy_pbr/src/render/mesh.rs:4882`).

#### Scenario: Acceptance

- **GIVEN** each sample count 1, 2, 4, 8, 16, 32, 64 and 128
- **WHEN** a key is built and read back
- **THEN** the sample count is unchanged

#### Scenario: Non-strip topology

- **GIVEN** a triangle list topology with strip index format Uint16
- **WHEN** a key is built and read back
- **THEN** the topology is a triangle list and the strip index format is none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that stores the sample count exponent in 2 bits
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-068 fails

### Requirement: HTD-069 Mesh pipeline specialisation

When a mesh pipeline is specialised, the Hearth PBR renderer shall add a vertex input and shader definition, plus a compression definition for a compressed attribute, for each of the position, normal, first UV, second UV, tangent and colour attributes present on the layout, the joint inputs and SKINNED only when both joint indices and joint weights are present, MORPH_TARGETS for keys with morph targets and view feature definitions from the key, and no input or definition for other attributes.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/mesh.rs:3390`, `crates/bevy_pbr/src/render/mesh.rs:3323`, `crates/bevy_pbr/src/render/mesh.rs:3327`, `crates/bevy_pbr/src/render/mesh.rs:3403`, `crates/bevy_pbr/src/render/mesh.rs:2757`, `crates/bevy_pbr/src/render/mesh.rs:361`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a mesh with normals and UVs but no tangents
- **WHEN** its pipeline is specialised
- **THEN** the shader defines VERTEX_NORMALS and VERTEX_UVS and not VERTEX_TANGENTS

#### Scenario: Joint weights without joint indices

- **GIVEN** a mesh layout with joint weights but no joint indices
- **WHEN** its pipeline is specialised
- **THEN** the shader does not define SKINNED

#### Scenario: Custom attribute

- **GIVEN** a mesh with positions and one custom vertex attribute
- **WHEN** its pipeline is specialised
- **THEN** the vertex layout holds only the position input and no definition names the custom attribute

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that always defines VERTEX_TANGENTS
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-069 fails

### Requirement: HTD-070 Mesh draw commands and bind groups

When a mesh phase item is drawn with the material draw command, the Hearth PBR renderer shall bind the view, view binding array, mesh and material bind groups and issue an indexed or non-indexed draw over the item batch range in direct mode, or a multi-draw indirect call in indirect mode, and skip items whose mesh, buffers or preprocessing pipelines are not ready.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/material.rs:588`, `crates/bevy_pbr/src/render/mesh.rs:3998`, `crates/bevy_pbr/src/render/mesh.rs:4432`, `crates/bevy_pbr/src/render/mesh.rs:4657`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-03, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a batch of 3 instances of one indexed mesh drawn in direct mode
- **WHEN** the item is drawn
- **THEN** one indexed draw with instance range of length 3 is recorded

#### Scenario: Mesh not ready

- **GIVEN** a phase item whose mesh asset is not yet prepared
- **WHEN** the item is drawn
- **THEN** no draw is recorded for it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that records 3 draws
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-070 fails

### Requirement: HTD-071 Mesh bind group layouts

The Hearth PBR renderer shall provide mesh bind group layouts for plain, lightmapped, skinned, skinned with motion vectors, morphed, morphed with motion vectors, morphed and skinned, and morphed and skinned with motion vectors meshes, choosing a skinned or morphed layout over the lightmapped one.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/mesh_bindings.rs:207`, `crates/bevy_pbr/src/render/mesh_bindings.rs:246`, `crates/bevy_pbr/src/render/mesh_bindings.rs:536`, `crates/bevy_pbr/src/render/mesh_bindings.rs:667`, `crates/bevy_pbr/src/render/mesh.rs:3327`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a skinned mesh with motion vectors
- **WHEN** its bind group is built
- **THEN** it uses the skinned motion layout with current joints at binding 1 and previous joints at binding 6

#### Scenario: No previous joints

- **GIVEN** a skinned mesh with motion vectors on its first frame
- **WHEN** its bind group is built
- **THEN** bindings 1 and 6 reference the same joint buffer

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that omits previous joints
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-071 fails

### Requirement: HTD-072 Mesh view bindings

When a view is prepared, the Hearth PBR renderer shall bind the view uniform, lights, shadow maps, clusters, globals, light probes and visibility ranges, plus the fog, screen-space reflection, contact shadow and ambient occlusion data that the view uses, the prepass textures at bindings 20 to 23 on every target except the WebGL2 render backend with a view using more than one MSAA sample, and for views that tonemap in the shader the tonemapping lookup texture and sampler at bindings 18 and 19.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/mesh_view_bindings.rs:71`, `crates/bevy_pbr/src/render/mesh_view_bindings.rs:632`, `crates/bevy_pbr/src/render/mesh_view_bindings.rs:762`, `crates/bevy_pbr/src/render/mesh_view_bindings.rs:851`, `crates/bevy_pbr/src/render/mesh_view_bindings.rs:884`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-04, BG-09, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a non-HDR view with tonemapping TonyMcMapface
- **WHEN** view bind groups are prepared
- **THEN** binding 18 holds the lookup texture and binding 19 its sampler

#### Scenario: HDR view

- **GIVEN** an HDR view with tonemapping TonyMcMapface
- **WHEN** view bind groups are prepared
- **THEN** bindings 18 and 19 are absent

#### Scenario: WebGL2 with MSAA

- **GIVEN** the WebGL2 render backend, a depth prepass and a view with 4 MSAA samples
- **WHEN** view bind groups are prepared
- **THEN** bindings 20 to 23 are absent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that binds the lookup texture at 20
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-072 fails

### Requirement: HTD-073 Skinning

When a skinned mesh is rendered, the Hearth PBR renderer shall transform each vertex by the sum of its 4 joint matrices, each the joint global transform times its inverse bind pose, scaled by the vertex joint weights, reading joints from a storage buffer at the mesh skin index, or, where the device allows no storage buffers per shader stage as on the WebGL2 backend, from a 256-joint uniform buffer bound at the skin byte offset as a dynamic offset.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/skin.rs:28`, `crates/bevy_pbr/src/render/skin.rs:171`, `crates/bevy_render/src/lib.rs:625`, `crates/bevy_pbr/src/render/skin.rs:176`, `crates/bevy_pbr/src/render/skin.rs:410`, `crates/bevy_pbr/src/render/skinning.wesl:21`, `crates/bevy_pbr/src/render/mesh.rs:4621`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a two-joint skin with joint 1 rotated 90 degrees and a vertex weighted fully to joint 1
- **WHEN** the mesh renders
- **THEN** the vertex is rotated 90 degrees

#### Scenario: WebGL2 uniform-buffer skinning

- **GIVEN** the WebGL2 render backend, which allows no storage buffers per shader stage, and the same two-joint skin
- **WHEN** the mesh renders
- **THEN** the shader defines SKINS_USE_UNIFORM_BUFFERS, the joints are bound as a uniform buffer at the skin byte offset and the vertex is rotated 90 degrees

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores weights
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-073 fails

### Requirement: HTD-074 Morph targets

When a mesh with morph targets is rendered, the Hearth PBR renderer shall add to the base vertex, before skinning, the sum over each target with a non-zero current weight of the weight times that target position displacement, and likewise for the normals and tangents present on the mesh.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/mesh.wesl:13`, `crates/bevy_pbr/src/render/morph.rs:249`, `crates/bevy_pbr/src/render/morph.rs:350`, `crates/bevy_pbr/src/render/morph.wesl:1`, `crates/bevy_pbr/src/render/mesh_bindings.rs:21`.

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

Where GPU instance building is enabled and the device supports GPU preprocessing, the Hearth PBR renderer shall build mesh uniforms in a compute pass, and for views drawn indirectly, which need full GPU culling support and no no-indirect-drawing component, also frustum cull each instance without the no-frustum-culling flag and write indirect draw parameters, running a late pass only for such views with occlusion culling and a depth prepass.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/lib.rs:148`, `crates/bevy_pbr/src/render/gpu_preprocess.rs:502`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:1583`, `crates/bevy_render/src/camera.rs:691`, `crates/bevy_pbr/src/render/gpu_preprocess.rs:790`, `crates/bevy_pbr/src/render/gpu_preprocess.rs:842`, `crates/bevy_pbr/src/render/mesh_preprocess.wesl:201`, `crates/bevy_pbr/src/render/gpu_preprocess.rs:1006`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** 100 cubes, half outside the frustum, on a native device with GPU culling support
- **WHEN** preprocessing runs
- **THEN** 50 instances are drawn

#### Scenario: Preprocessing-only device

- **GIVEN** a device whose GPU preprocessing support is preprocessing only, and a camera
- **WHEN** the camera is extracted and preprocessing runs
- **THEN** the camera view gets the no-indirect-drawing component and its mesh uniforms are built by the direct preprocessing pipeline without GPU culling

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips culling
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-075 fails

### Requirement: HTD-076 CPU mesh building fallback

Where GPU instance building is disabled or the device lacks GPU preprocessing support, because the render backend is GL (including WebGL2), its maximum compute workgroup size is zero, or it is an Adreno 730 or older other than the 720 or a Mali with a driver below 48, the Hearth PBR renderer shall build mesh uniforms on the CPU, record no mesh preprocessing compute pass and draw only meshes whose CPU view visibility is set.

Source: Bevy v0.20.1 `crates/bevy_render/src/batching/gpu_preprocessing.rs:1583`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:1556`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:1585`, `crates/bevy_pbr/src/render/mesh.rs:249`, `crates/bevy_pbr/src/render/mesh.rs:298`, `crates/bevy_pbr/src/render/mesh.rs:1811`, `crates/bevy_pbr/src/render/gpu_preprocess.rs:502`.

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

While the wireframe config is global, the Hearth PBR renderer shall draw a wireframe for every visible 3D mesh without the no-wireframe component, and otherwise only for visible meshes with the wireframe component.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/wireframe.rs:904`, `crates/bevy_pbr/src/wireframe.rs:1223`, `crates/bevy_pbr/src/wireframe.rs:1266`, `crates/bevy_pbr/src/wireframe.rs:1029`, `crates/bevy_pbr/src/wireframe.rs:1041`.

Known Bevy quirk: a mesh holding both the wireframe and the no-wireframe component gains and loses its wireframe on alternate frames, because the insert query skips meshes that already hold the wireframe material and the removal query matches only those, `crates/bevy_pbr/src/wireframe.rs:1236`, `crates/bevy_pbr/src/wireframe.rs:1241`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** global wireframes on and two cubes, one with the no-wireframe component
- **WHEN** the frame renders on native
- **THEN** one cube has a wireframe

#### Scenario: Global off

- **GIVEN** global wireframes off and two cubes, one with the wireframe component
- **WHEN** the frame renders on native
- **THEN** only that cube has a wireframe

#### Scenario: Both wireframe components

- **GIVEN** global wireframes off and a cube with both the wireframe and the no-wireframe component
- **WHEN** four frames render on native
- **THEN** the cube has a wireframe on the first and third frames and none on the second and fourth

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws both
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-077 fails

### Requirement: HTD-078 Wireframe appearance

When a wireframe is drawn, the Hearth PBR renderer shall take its colour, line width, topology and x-ray mode from the entity wireframe components, falling back to the config defaults, draw lines wider than one pixel or quad topology by vertex pulling, and in x-ray mode disable face culling and depth writes and set the depth compare to always.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/wireframe.rs:1308`, `crates/bevy_pbr/src/wireframe.rs:743`, `crates/bevy_pbr/src/wireframe.rs:1574`, `crates/bevy_pbr/src/wireframe.rs:1699`, `crates/bevy_pbr/src/wireframe.rs:558`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a wireframe cube with a red wireframe colour and default config colour white
- **WHEN** the frame renders on native
- **THEN** the lines are red

#### Scenario: Wide lines

- **GIVEN** a wireframe cube with line width 3
- **WHEN** the frame renders on native
- **THEN** it is drawn with the wide vertex-pulling draw function

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses the config colour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-078 fails

### Requirement: HTD-079 Wireframe feature check

If the device lacks line polygon mode or immediates support, then the Hearth PBR renderer shall log a warning naming the required features and leave the wireframe render systems unregistered.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/wireframe.rs:67`, `crates/bevy_pbr/src/wireframe.rs:125`, `crates/bevy_pbr/src/wireframe.rs:130`, `crates/bevy_pbr/src/wireframe.rs:132`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a device without line polygon mode
- **WHEN** the wireframe plugin starts
- **THEN** one warning is logged and no wireframe pipeline is built

#### Scenario: WebGL2 backend

- **GIVEN** the WebGL2 render backend, which does not report line polygon mode
- **WHEN** the wireframe plugin starts
- **THEN** one warning is logged and meshes with the wireframe component render without wireframes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that panics
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-079 fails

### Requirement: HTD-165 Mesh re-extraction zero-bit iteration

When GPU mesh extraction checks the entities that may need re-extraction, the Hearth PBR renderer shall visit the zero bits of the seen-entity bitset in ascending index order and re-extract only the entities at those indices that the changed-mesh pass did not visit.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/render/mesh.rs:2104`, `crates/bevy_pbr/src/render/mesh.rs:2240`, `crates/bevy_pbr/src/render/mesh.rs:2263`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: atomic_u64_zero_bit_iter (`crates/bevy_pbr/src/render/mesh.rs:4890`).

#### Scenario: Acceptance

- **GIVEN** the bitset words of the Bevy zero-bit iterator test
- **WHEN** the zero bits are iterated
- **THEN** the indices equal the zero bit positions in ascending order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that yields set bits
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-165 fails
