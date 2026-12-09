# Hearth 3D: Solari ray-traced lighting

## ADDED Requirements

### Requirement: HTD-150 Solari plugin group and features

When the Solari plugins are added, the Hearth Solari module shall register the ray tracing scene plugin and the Solari lighting plugin, without the path tracer plugin, and report ray queries, buffer and texture binding arrays, non-uniform indexing and partially bound binding arrays as its required device features.

Source: Bevy v0.20.1 `crates/bevy_solari/src/lib.rs:39`, `crates/bevy_solari/src/lib.rs:42`, `crates/bevy_solari/src/lib.rs:51`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15, BG-16 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the Solari plugin group
- **WHEN** its plugins and required features are read
- **THEN** the ray tracing scene plugin and the Solari lighting plugin are listed, the path tracer plugin is not, and exactly the five features are required

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that omits ray queries from the feature set
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-150 fails

### Requirement: HTD-151 Solari missing features

If the device lacks a Solari required feature, then the Hearth Solari module shall have each added Solari plugin log its own warning naming the missing features and register none of its render systems.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/mod.rs:52`, `crates/bevy_solari/src/realtime/mod.rs:71`, `crates/bevy_solari/src/pathtracer/mod.rs:40`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a device without ray queries and the Solari plugin group
- **WHEN** the plugins finish
- **THEN** the scene plugin and the lighting plugin each log one warning naming the missing ray query feature, and no Solari extract, prepare or lighting system runs

#### Scenario: Edge: path tracer

- **GIVEN** a device without ray queries and the path tracer plugin added
- **WHEN** the plugin finishes
- **THEN** it logs its own warning and registers no path tracer system, and the app does not panic

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that panics
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-151 fails

### Requirement: HTD-152 Solari lighting defaults

When Solari lighting is created with default values, the Hearth Solari module shall set ReSTIR off, a confidence weight cap of 8, 8 primary and 4 secondary direct-light samples, 3 bounces, 32 world cache temporal samples, 32 world cache direct-light samples, a world cache GI ray distance of 50, a cell update soft target of 40000, a base cell size of 0.15, a LOD scale of 15 and reset on for the first frame.

Source: Bevy v0.20.1 `crates/bevy_solari/src/realtime/mod.rs:112`, `crates/bevy_solari/src/realtime/mod.rs:220`, `crates/bevy_solari/src/realtime/extract.rs:18`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default Solari lighting component
- **WHEN** its fields are read
- **THEN** max bounces is 3, primary samples is 8, the cell update soft target is 40000, the base cell size is 0.15 and reset is on

#### Scenario: Edge: reset clears

- **GIVEN** a camera with a default Solari lighting component
- **WHEN** one frame is extracted
- **THEN** the main-world reset flag is false afterwards

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default of 1 bounce
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-152 fails

### Requirement: HTD-153 Solari real-time lighting

While an active camera holds Solari lighting on a device with the required features, the Hearth Solari module shall compute direct and indirect diffuse and specular lighting in the main pass before the opaque pass by ray-traced light sampling with a world radiance cache of 2^20 cells, reuse reservoirs temporally and spatially only when ReSTIR is on, and write the result to the view target.

Source: Bevy v0.20.1 `crates/bevy_solari/src/realtime/mod.rs:96`, `crates/bevy_solari/src/realtime/node.rs:86`, `crates/bevy_solari/src/realtime/node.rs:317`, `crates/bevy_solari/src/realtime/prepare.rs:130`, `crates/bevy_solari/src/realtime/prepare.rs:46`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: on wasm-gc this behaviour is listed as parity exception EXC-HTD-001 (awaiting owner sign-off); the requirement holds on native.

#### Scenario: Acceptance

- **GIVEN** a supported native device, an emissive cube and a white floor
- **WHEN** the frame renders with Solari lighting
- **THEN** the floor near the cube is lit by the cube

#### Scenario: Edge: settings change

- **GIVEN** a Solari lighting camera that toggles ReSTIR on
- **WHEN** the next frame is prepared
- **THEN** its lighting resources are recreated with reservoir buffers and the frame is rendered with history reset

#### Scenario: Edge: pipelines not ready

- **GIVEN** a Solari lighting camera whose pipelines are still compiling or whose scene has no lights
- **WHEN** the lighting node runs
- **THEN** it writes nothing to the view target for that frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips indirect light
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-153 fails

### Requirement: HTD-154 Solari path tracer

Where the path tracer plugin is added, while an active camera holds a path tracer component, the Hearth Solari module shall accumulate a running average of path-traced samples into a viewport-sized RGBA32 float texture after the main pass and before tonemapping, and clear it first on frames where reset is set or the camera global transform changed.

Source: Bevy v0.20.1 `crates/bevy_solari/src/pathtracer/mod.rs:35`, `crates/bevy_solari/src/pathtracer/extract.rs:26`, `crates/bevy_solari/src/pathtracer/prepare.rs:19`, `crates/bevy_solari/src/pathtracer/node.rs:103`, `crates/bevy_solari/src/pathtracer/pathtracer.wesl:97`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: on wasm-gc this behaviour is listed as parity exception EXC-HTD-001 (awaiting owner sign-off); the requirement holds on native.

#### Scenario: Acceptance

- **GIVEN** a static scene and a path tracer camera that moves after 10 frames
- **WHEN** frames render
- **THEN** the accumulation texture is cleared on the frame the move is extracted and the running average restarts from that frame

#### Scenario: Edge: inactive camera

- **GIVEN** a path tracer camera that is made inactive
- **WHEN** the next frame is extracted
- **THEN** its path tracer and accumulation texture are removed from the render world

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps accumulating after the camera moves
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-154 fails

### Requirement: HTD-155 Ray tracing scene extraction

When the ray tracing scene is extracted, the Hearth Solari module shall apply ray tracing mesh removals before additions, copy each added entity with its ray tracing mesh, standard material, global transform and previous transform defaulting to the current one, mirror standard material assets, and take the environment map light from the first active camera that has one.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/extract.rs:22`, `crates/bevy_solari/src/scene/extract.rs:88`, `crates/bevy_solari/src/scene/extract.rs:129`, `crates/bevy_solari/src/scene/extract.rs:164`, `crates/bevy_solari/src/scene/types.rs:23`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two ray tracing meshes and one plain mesh
- **WHEN** extraction runs
- **THEN** two instances are extracted

#### Scenario: Edge: same-frame reinsert

- **GIVEN** an entity whose ray tracing mesh is removed and inserted again in one frame
- **WHEN** extraction runs
- **THEN** the render entity holds the new ray tracing mesh

#### Scenario: Edge: environment maps

- **GIVEN** two active cameras with different environment map lights
- **WHEN** extraction runs
- **THEN** the first camera map is used and one warning is logged once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that extracts the plain mesh
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-155 fails

### Requirement: HTD-156 Bottom-level acceleration structures

When a mesh asset is extracted, modified or removed, the Hearth Solari module shall build a compacting bottom-level acceleration structure only for meshes with ray tracing enabled, a triangle list, exactly position, normal, uv0 and tangent attributes and u32 indices, compact at most 400000 vertices per frame, and free a retired structure only after two later top-level builds.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/blas.rs:83`, `crates/bevy_solari/src/scene/blas.rs:161`, `crates/bevy_solari/src/scene/blas.rs:201`, `crates/bevy_solari/src/scene/blas.rs:249`, `crates/bevy_solari/src/scene/blas.rs:45`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: on wasm-gc this behaviour is listed as parity exception EXC-HTD-001 (awaiting owner sign-off); the requirement holds on native.

#### Scenario: Acceptance

- **GIVEN** a ray tracing mesh asset that is removed
- **WHEN** the BLAS systems run over the following frames
- **THEN** its BLAS leaves the manager at once and is dropped after two later TLAS builds

#### Scenario: Edge: incompatible mesh

- **GIVEN** a mesh with 16-bit indices or ray tracing disabled
- **WHEN** the mesh is extracted
- **THEN** no BLAS is built for it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaks the BLAS
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-156 fails

### Requirement: HTD-157 Top-level acceleration structure capacity

When the top-level acceleration structure is sized for an instance slot count, the Hearth Solari module shall start at a capacity of 128 and grow by half the current capacity, rounded up and saturating, until the count fits.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/tlas.rs:72`, `crates/bevy_solari/src/scene/binder/tlas.rs:84`, `crates/bevy_solari/src/scene/binder/tlas.rs:305`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: tlas_capacity_grows_geometrically_at_boundaries (`crates/bevy_solari/src/scene/binder/tlas.rs:528`).

#### Scenario: Acceptance

- **GIVEN** instance counts 0, 128, 129, 192 and 193
- **WHEN** capacities are computed
- **THEN** they are 128, 128, 192, 192 and 288

#### Scenario: Edge: no shrink

- **GIVEN** a TLAS sized for 192 slots
- **WHEN** the slot count drops to 10
- **THEN** the TLAS is not reallocated

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that doubles capacity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-157 fails

### Requirement: HTD-158 Top-level acceleration structure build

While the scene has at least one instance slot, the Hearth Solari module shall rebuild the top-level acceleration structure every frame, on Vulkan and DX12 by writing per-slot transforms and BLAS addresses into 64-byte instance descriptors with a compute pass and building through wgpu-hal, and on other backends by filling instances on the CPU through wgpu-core.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/tlas.rs:152`, `crates/bevy_solari/src/scene/binder/tlas.rs:332`, `crates/bevy_solari/src/scene/binder/tlas.rs:361`, `crates/bevy_solari/src/scene/binder/tlas.rs:480`, `crates/bevy_solari/src/scene/binder/tlas_build.rs:92`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: on wasm-gc this behaviour is listed as parity exception EXC-HTD-001 (awaiting owner sign-off); the requirement holds on native.

#### Scenario: Acceptance

- **GIVEN** one instance moved
- **WHEN** the TLAS build runs
- **THEN** the moved instance transform is in its descriptor

#### Scenario: Edge: empty scene

- **GIVEN** a scene with no instance slots
- **WHEN** a frame renders
- **THEN** no TLAS is allocated or built

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the stale transform
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-158 fails

### Requirement: HTD-159 Index allocator reuse

When an index is released, the Hearth Solari module shall hand the most recently released index out on the next allocation without raising the high water mark.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/allocator.rs:5`, `crates/bevy_solari/src/scene/binder/allocator.rs:26`, `crates/bevy_solari/src/scene/binder/allocator.rs:34`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: index_allocator_reuses_released_slots_without_growing (`crates/bevy_solari/src/scene/binder/allocator.rs:210`).

#### Scenario: Acceptance

- **GIVEN** two allocations 0 and 1 and a release of 0
- **WHEN** the next allocation runs
- **THEN** it returns 0 and the high water mark stays 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns 2
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-159 fails

### Requirement: HTD-160 Retained binding array reference counts

When a key is acquired again or released while other holders remain, the Hearth Solari module shall keep its binding slot without marking the binding array dirty, and mark the array dirty only when a slot is first filled or finally freed.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/allocator.rs:105`, `crates/bevy_solari/src/scene/binder/allocator.rs:149`, `crates/bevy_solari/src/scene/binder/allocator.rs:175`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: retained_binding_array_only_dirties_on_binding_changes (`crates/bevy_solari/src/scene/binder/allocator.rs:223`).

#### Scenario: Acceptance

- **GIVEN** key 7 acquired twice and then released twice
- **WHEN** the dirty flag is read and cleared after each step
- **THEN** it is set after the first acquire, unset after the second acquire and the first release, and set after the second release

#### Scenario: Edge: full array

- **GIVEN** a binding array whose slots below the capacity are all taken
- **WHEN** a new key is acquired
- **THEN** acquire returns no slot and the dirty flag is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that marks dirty on every acquire
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-160 fails

### Requirement: HTD-161 Light index per source

When light sources are inserted into the light index, the Hearth Solari module shall give each distinct source id one dense slot, keep emissive and directional sources on the same entity separate, and on removal move the last slot into the freed slot.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/lights.rs:31`, `crates/bevy_solari/src/scene/binder/lights.rs:56`, `crates/bevy_solari/src/scene/binder/lights.rs:72`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: light_index_keeps_sources_on_the_same_entity_independent (`crates/bevy_solari/src/scene/binder/lights.rs:291`).

#### Scenario: Acceptance

- **GIVEN** an emissive source and a directional source on one entity
- **WHEN** both are inserted and the emissive one removed
- **THEN** the directional source moves to slot 0 and the length is 1

#### Scenario: Edge: duplicate insert

- **GIVEN** an emissive source already in the index at slot 0
- **WHEN** it is inserted again
- **THEN** slot 0 is returned and the length is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that merges sources by entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-161 fails

### Requirement: HTD-162 Ray tracing scene lights

When ray tracing scene lights are updated, the Hearth Solari module shall keep one GPU light source per resolved instance with non-zero emissive material and per directional light in a gap-free array, and write a previous-to-current id translation, with u32 max for removed lights, for each light whose id changed since the last frame whose table was read.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/lights.rs:175`, `crates/bevy_solari/src/scene/binder/lights.rs:234`, `crates/bevy_solari/src/scene/binder/lights.rs:257`, `crates/bevy_solari/src/scene/binder/instances.rs:344`, `crates/bevy_solari/src/scene/binder/assets.rs:193`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** three emissive lights at ids 0, 1 and 2 and a ReSTIR view that reads the table
- **WHEN** the light at id 0 is removed
- **THEN** the translation table maps 0 to u32 max and 2 to 0

#### Scenario: Edge: moving light

- **GIVEN** an emissive mesh that moves without any light being added or removed
- **WHEN** lights update
- **THEN** no non-identity translation is written

#### Scenario: Edge: limits

- **GIVEN** a scene with more than 65535 lights, or an emissive mesh with more than 65535 triangles
- **WHEN** lights update
- **THEN** the update panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops translations
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-162 fails

### Requirement: HTD-163 Ray tracing scene bindings

When the ray tracing scene is prepared with at least one live instance, at least one light and a current top-level acceleration structure, the Hearth Solari module shall bind up to 500 vertex and index slab buffers, up to 5000 textures and samplers, materials, transforms, light sources, the current and previous top-level structures and the environment map light in one bind group, and otherwise leave the bind group unset.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/bind_group.rs:132`, `crates/bevy_solari/src/scene/binder/bind_group.rs:281`, `crates/bevy_solari/src/scene/binder/assets.rs:23`, `crates/bevy_solari/src/scene/binder/instances.rs:28`, `crates/bevy_solari/src/realtime/prepare.rs:100`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: on wasm-gc this behaviour is listed as parity exception EXC-HTD-001 (awaiting owner sign-off); the requirement holds on native.

#### Scenario: Acceptance

- **GIVEN** a scene with 2 instances, 1 material and 1 directional light
- **WHEN** the scene is prepared
- **THEN** one bind group holds 2 instances and 1 material

#### Scenario: Edge: no lights

- **GIVEN** a scene with 2 instances and no light source
- **WHEN** the scene is prepared
- **THEN** the bind group is unset

#### Scenario: Edge: no environment map

- **GIVEN** a scene with no environment map light
- **WHEN** the scene is prepared
- **THEN** the fallback cube texture is bound with zero intensity

#### Scenario: Edge: previous frame data

- **GIVEN** a Solari lighting view with ReSTIR on
- **WHEN** the scene is prepared
- **THEN** the previous-frame data flag is set and the previous top-level structure is retained, and it is cleared once no view has ReSTIR on

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that binds no environment map
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-163 fails
