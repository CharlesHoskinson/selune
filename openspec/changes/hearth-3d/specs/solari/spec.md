# Hearth 3D: Solari ray-traced lighting

## ADDED Requirements

### Requirement: HTD-150 Solari plugin group and features

When the Solari plugins are added, the Hearth Solari module shall register the ray tracing scene plugin and the Solari lighting plugin, without the path tracer plugin, and report ray queries, buffer and texture binding arrays, non-uniform indexing and partially bound binding arrays as its required device features.

Source: Bevy v0.20.1 `crates/bevy_solari/src/lib.rs:42`, `crates/bevy_solari/src/lib.rs:51`.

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

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/mod.rs:52`, `crates/bevy_solari/src/realtime/mod.rs:71`, `crates/bevy_solari/src/pathtracer/mod.rs:40`, `crates/bevy_solari/src/realtime/mod.rs:62`.

Known Bevy quirk: the Solari lighting plugin sets the deferred opaque renderer as the default in build, before the feature check, so the default still changes on a device without the features, crates/bevy_solari/src/realtime/mod.rs:62.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a device without ray queries and the Solari plugin group
- **WHEN** the plugins finish
- **THEN** the scene plugin and the lighting plugin each log one warning naming the missing ray query feature, and no Solari extract, prepare or lighting system runs

#### Scenario: Edge: path tracer

- **GIVEN** a device without ray queries and the path tracer plugin added
- **WHEN** the plugin finishes
- **THEN** it logs its own warning and registers no path tracer system, and the app does not panic

#### Scenario: Edge: WebGL2 backend

- **GIVEN** a WebGL2 render backend, which reports none of the Solari features, and the Solari plugin group
- **WHEN** the app starts and renders a frame
- **THEN** each plugin logs its warning, no Solari system runs, the default opaque renderer is deferred, and the frame is drawn by the raster PBR path

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that panics
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-151 fails

### Requirement: HTD-152 Solari lighting defaults

When Solari lighting is created with default values, the Hearth Solari module shall set ReSTIR off, a confidence weight cap of 8, 8 primary and 4 secondary direct-light samples, 3 bounces, 32 world cache temporal samples, 32 world cache direct-light samples, a world cache GI ray distance of 50, a cell update soft target of 40000, a base cell size of 0.15, a LOD scale of 15 and reset on for the first frame.

Source: Bevy v0.20.1 `crates/bevy_solari/src/realtime/mod.rs:220`, `crates/bevy_solari/src/realtime/extract.rs:18`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default Solari lighting component
- **WHEN** its fields are read
- **THEN** max bounces is 3, primary samples is 8, the cell update soft target is 40000, the base cell size is 0.15 and reset is on

#### Scenario: Edge: reset clears

- **GIVEN** an active camera with a default Solari lighting component
- **WHEN** one frame is extracted
- **THEN** the main-world reset flag is false afterwards

#### Scenario: Edge: inactive camera keeps reset

- **GIVEN** an inactive camera with a default Solari lighting component
- **WHEN** one frame is extracted
- **THEN** the main-world reset flag is still true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default of 1 bounce
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-152 fails

### Requirement: HTD-153 Solari real-time lighting

While an active camera holds Solari lighting on a device with the required features, the Hearth Solari module shall compute direct and indirect diffuse and specular lighting in the main pass before the opaque pass by ray-traced light sampling with a world radiance cache of 2^20 cells, reuse reservoirs temporally and spatially for a view with ReSTIR on and both previous deferred and depth prepass views, and write the result to the view target.

Source: Bevy v0.20.1 `crates/bevy_solari/src/realtime/mod.rs:96`, `crates/bevy_solari/src/realtime/extract.rs:14`, `crates/bevy_solari/src/realtime/node.rs:119`, `crates/bevy_solari/src/realtime/prepare.rs:46`, `crates/bevy_solari/src/realtime/prepare.rs:172`.

Feature note: Bevy's dlss feature paths (DLSS ray reconstruction pipelines and textures, `crates/bevy_solari/src/realtime/node.rs:63`) are outside this requirement.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: under accepted parity exception EXC-HTD-001 (council Q1) this behaviour is excluded from the WebGL2 profile, where the HTD-151 warning and skip applies; Bevy v0.20.1 has no webgl gate in bevy_solari, only the device feature check; the requirement holds on capable native devices.

#### Scenario: Acceptance

- **GIVEN** a supported native device, an emissive cube and a white floor
- **WHEN** the frame renders with Solari lighting
- **THEN** the floor near the cube is lit by the cube

#### Scenario: Edge: settings change

- **GIVEN** a Solari lighting camera that toggles ReSTIR on
- **WHEN** the next frame is prepared
- **THEN** its lighting resources are recreated with reservoir buffers and the frame is rendered with history reset

#### Scenario: Edge: no previous prepass

- **GIVEN** a Solari lighting camera with ReSTIR on whose previous deferred or depth prepass view is missing
- **WHEN** the lighting node runs
- **THEN** it shades without reservoir reuse

#### Scenario: Edge: pipelines not ready

- **GIVEN** a Solari lighting camera whose pipelines are still compiling or whose scene has no lights
- **WHEN** the lighting node runs
- **THEN** it writes nothing to the view target for that frame

#### Scenario: Edge: inactive camera

- **GIVEN** a Solari lighting camera that is made inactive
- **WHEN** the next frame is extracted
- **THEN** its Solari lighting, lighting resources and skip-deferred-lighting marker are removed from the render world

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips indirect light
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-153 fails

### Requirement: HTD-154 Solari path tracer

Where the path tracer plugin is added, while an active camera holds a path tracer component, the Hearth Solari module shall accumulate a running average of path-traced samples into a viewport-sized RGBA32 float texture after the main pass and before tonemapping, write the average to the view target, and clear the texture first on frames where reset is set or the camera global transform changed.

Source: Bevy v0.20.1 `crates/bevy_solari/src/pathtracer/mod.rs:58`, `crates/bevy_solari/src/pathtracer/extract.rs:30`, `crates/bevy_solari/src/pathtracer/prepare.rs:19`, `crates/bevy_solari/src/pathtracer/node.rs:103`, `crates/bevy_solari/src/pathtracer/pathtracer.wesl:97`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: under accepted parity exception EXC-HTD-001 (council Q1) this behaviour is excluded from the WebGL2 profile, where the HTD-151 warning and skip applies; Bevy v0.20.1 has no webgl gate in bevy_solari, only the device feature check; the requirement holds on capable native devices.

#### Scenario: Acceptance

- **GIVEN** a static scene and a path tracer camera that moves after 10 frames
- **WHEN** frames render
- **THEN** the accumulation texture is cleared on the frame the move is extracted, the running average restarts from that frame, and each frame the view target shows the current average

#### Scenario: Edge: reset left on

- **GIVEN** a path tracer camera whose reset field stays true in the main world
- **WHEN** three frames render
- **THEN** the accumulation texture is cleared on each of them, because extraction never clears the main-world reset field

#### Scenario: Edge: inactive camera

- **GIVEN** a path tracer camera that is made inactive
- **WHEN** the next frame is extracted
- **THEN** its path tracer and accumulation texture are removed from the render world

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps accumulating after the camera moves
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-154 fails

### Requirement: HTD-155 Ray tracing scene extraction

When the ray tracing scene is extracted, the Hearth Solari module shall apply ray tracing mesh removals before additions, copy each added entity's ray tracing mesh, material, transform and previous transform (defaulting to the current one), update the mesh and material of changed entities, write moved entities' transforms into the scene buffers, mirror standard material assets, and take the environment map light from the first active camera that has one, preferring a generated map.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/extract.rs:22`, `crates/bevy_solari/src/scene/extract.rs:60`, `crates/bevy_solari/src/scene/extract.rs:88`, `crates/bevy_solari/src/scene/extract.rs:129`, `crates/bevy_solari/src/scene/extract.rs:164`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two ray tracing meshes and one plain mesh
- **WHEN** extraction runs
- **THEN** two instances are extracted

#### Scenario: Edge: same-frame reinsert

- **GIVEN** an entity whose ray tracing mesh is removed and inserted again in one frame
- **WHEN** extraction runs
- **THEN** the render entity holds the new ray tracing mesh

#### Scenario: Edge: moved instance

- **GIVEN** an extracted instance without a previous transform whose global transform changes
- **WHEN** extraction runs
- **THEN** its slot transform and previous transform are both written as the new transform

#### Scenario: Edge: environment maps

- **GIVEN** two active cameras with different environment map lights, the first with both a generated and a pregenerated map
- **WHEN** extraction runs
- **THEN** the first camera's generated map is used and a warning is logged once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that extracts the plain mesh
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-155 fails

### Requirement: HTD-156 Bottom-level acceleration structures

When a mesh asset is extracted, modified or removed, the Hearth Solari module shall drop its old bottom-level acceleration structure, build a compactable one only for meshes with ray tracing enabled, a triangle list, exactly position, normal, uv0 and tangent attributes and u32 indices, start no further compaction in a frame once 400000 vertices have been compacted, and free a retired structure only after two later top-level builds.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/blas.rs:22`, `crates/bevy_solari/src/scene/blas.rs:27`, `crates/bevy_solari/src/scene/blas.rs:83`, `crates/bevy_solari/src/scene/blas.rs:169`, `crates/bevy_solari/src/scene/blas.rs:205`, `crates/bevy_solari/src/scene/blas.rs:249`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: under accepted parity exception EXC-HTD-001 (council Q1) this behaviour is excluded from the WebGL2 profile, where the HTD-151 warning and skip applies; Bevy v0.20.1 has no webgl gate in bevy_solari, only the device feature check; the requirement holds on capable native devices.

#### Scenario: Acceptance

- **GIVEN** a ray tracing mesh asset that is removed
- **WHEN** the BLAS systems run over the following frames
- **THEN** its BLAS leaves the manager at once and is dropped after two later TLAS builds

#### Scenario: Edge: incompatible mesh

- **GIVEN** a mesh with 16-bit indices or ray tracing disabled
- **WHEN** the mesh is extracted
- **THEN** no BLAS is built for it

#### Scenario: Edge: compaction budget

- **GIVEN** three queued BLAS of 300000, 300000 and 10000 vertices, all ready for compaction
- **WHEN** the compaction system runs once
- **THEN** the first two are compacted (600000 vertices) and the third stays queued for a later frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaks the BLAS
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-156 fails

### Requirement: HTD-157 Top-level acceleration structure capacity

When the top-level acceleration structure is sized for an instance slot high water mark, the Hearth Solari module shall start at a capacity of 128, grow by half the current capacity, rounded up and saturating, until the count fits, and keep the current structure until the count exceeds its capacity.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/tlas.rs:84`, `crates/bevy_solari/src/scene/binder/tlas.rs:312`, `crates/bevy_solari/src/scene/binder/allocator.rs:22`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: tlas_capacity_grows_geometrically_at_boundaries (`crates/bevy_solari/src/scene/binder/tlas.rs:528`).

#### Scenario: Acceptance

- **GIVEN** instance counts 0, 128, 129, 192 and 193
- **WHEN** capacities are computed
- **THEN** they are 128, 128, 192, 192 and 288

#### Scenario: Edge: no shrink

- **GIVEN** a TLAS of capacity 192 for a slot high water mark of 150
- **WHEN** 140 instances are removed
- **THEN** the high water mark stays 150 and the TLAS is not reallocated

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that doubles capacity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-157 fails

### Requirement: HTD-158 Top-level acceleration structure build

While the instance slot high water mark is above zero and the build can be recorded, the Hearth Solari module shall rebuild the top-level acceleration structure every frame, on Vulkan (Windows, Linux, Android, FreeBSD) and DX12 (Windows) by writing per-slot transforms and BLAS addresses into 64-byte instance descriptors with a compute pass and building through wgpu-hal, and on other backends by filling instances on the CPU through wgpu-core.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/tlas.rs:167`, `crates/bevy_solari/src/scene/binder/tlas.rs:332`, `crates/bevy_solari/src/scene/binder/tlas.rs:361`, `crates/bevy_solari/src/scene/binder/tlas.rs:480`, `crates/bevy_solari/src/scene/binder/tlas_build.rs:92`, `crates/bevy_solari/src/scene/binder/mod.rs:184`.

Debug-only check: Bevy debug builds assert that the slot high water mark is below 2^24, the TLAS custom data width, `crates/bevy_solari/src/scene/binder/tlas.rs:171`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: under accepted parity exception EXC-HTD-001 (council Q1) this behaviour is excluded from the WebGL2 profile, where the HTD-151 warning and skip applies; Bevy v0.20.1 has no webgl gate in bevy_solari, only the device feature check; the requirement holds on capable native devices.

#### Scenario: Acceptance

- **GIVEN** one instance moved
- **WHEN** the TLAS build runs
- **THEN** the moved instance transform is in its descriptor

#### Scenario: Edge: empty scene

- **GIVEN** a scene with no instance slots
- **WHEN** a frame renders
- **THEN** no TLAS is allocated or built

#### Scenario: Edge: setup pipeline not ready

- **GIVEN** a Vulkan device whose TLAS instance setup pipeline is still compiling
- **WHEN** a frame is prepared
- **THEN** no TLAS is allocated, swapped or built that frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the stale transform
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-158 fails

### Requirement: HTD-159 Index allocator reuse

When an index is released, the Hearth Solari module shall hand the most recently released index out on the next allocation without raising the high water mark.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/allocator.rs:26`, `crates/bevy_solari/src/scene/binder/allocator.rs:34`, `crates/bevy_solari/src/scene/binder/allocator.rs:70`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: index_allocator_reuses_released_slots_without_growing (`crates/bevy_solari/src/scene/binder/allocator.rs:210`).

#### Scenario: Acceptance

- **GIVEN** two allocations 0 and 1 and a release of 0
- **WHEN** the next allocation runs
- **THEN** it returns 0 and the high water mark stays 2

#### Scenario: Edge: last released first

- **GIVEN** allocations 0, 1 and 2 and releases of 0 then 1
- **WHEN** two allocations run
- **THEN** they return 1 and then 0, and the high water mark stays 3

#### Scenario: Edge: live key

- **GIVEN** a slot allocator that holds key 5 at index 0
- **WHEN** key 5 is requested again
- **THEN** index 0 is returned and no index is allocated

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that returns 2
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-159 fails

### Requirement: HTD-160 Retained binding array reference counts

When a key is acquired again or released while other holders remain, the Hearth Solari module shall keep its binding slot without marking the binding array dirty, and mark the array dirty on the first fill, the final free or an item replacement of a slot.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/allocator.rs:149`, `crates/bevy_solari/src/scene/binder/allocator.rs:175`, `crates/bevy_solari/src/scene/binder/allocator.rs:195`.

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

#### Scenario: Edge: replace

- **GIVEN** key 7 held twice at slot 0 with the dirty flag cleared
- **WHEN** its item is replaced
- **THEN** the dirty flag is set, key 7 stays at slot 0, and two releases are still needed to free it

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

When ray tracing scene lights are updated, the Hearth Solari module shall keep one GPU light source per resolved instance with non-zero emissive material and per directional light in a gap-free array, and write a previous-to-current id translation, with u32 max for removed lights, for each light whose id changed since the last frame whose table a ReSTIR view read, or, with no ReSTIR view, since the previous frame.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/lights.rs:175`, `crates/bevy_solari/src/scene/binder/lights.rs:234`, `crates/bevy_solari/src/scene/binder/lights.rs:257`, `crates/bevy_solari/src/scene/binder/instances.rs:344`, `crates/bevy_solari/src/scene/binder/assets.rs:193`.

Deviation from Bevy v0.20.1: an emissive mesh with more than 65535 triangles is left out of the light array with a one-time warning, matching Bevy's own over-limit path for mesh slabs (instances.rs:309), instead of panicking, because the panic terminates the process (council Q5-rule), citing crates/bevy_solari/src/scene/binder/lights.rs:91.

Deviation from Bevy v0.20.1: light sources past the 65535th are not added to the light array and a one-time warning is logged, instead of panicking, because the panic terminates the process (council Q5-rule), citing crates/bevy_solari/src/scene/binder/lights.rs:205.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** three emissive lights at ids 0, 1 and 2 and a ReSTIR view that reads the table
- **WHEN** the light at id 0 is removed
- **THEN** the translation table maps 0 to u32 max and 2 to 0, and both entries are identity again in the next frame

#### Scenario: Edge: moving light

- **GIVEN** an emissive mesh that moves without any light being added or removed
- **WHEN** lights update
- **THEN** no non-identity translation is written

#### Scenario: Edge: unread table

- **GIVEN** a ReSTIR view whose lighting node skips a frame while its pipelines compile, and a light removed in that frame
- **WHEN** the next frame's lights update
- **THEN** the translation is written from the ids of the last frame whose table was read

#### Scenario: Edge: triangle limit (deviation)

- **GIVEN** an emissive mesh with 65536 triangles
- **WHEN** lights update
- **THEN** the mesh is not in the light array, one warning is logged, and the app does not panic

#### Scenario: Edge: light count limit (deviation)

- **GIVEN** a scene with 65536 light sources
- **WHEN** lights update
- **THEN** the light array holds 65535 sources, one warning is logged, and the app does not panic

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops translations
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-162 fails

### Requirement: HTD-163 Ray tracing scene bindings

When the ray tracing scene is prepared with at least one live instance, at least one light and an allocated current top-level acceleration structure, the Hearth Solari module shall bind up to 500 vertex and 500 index slab buffers, up to 5000 textures and samplers, materials, transforms, geometry and material ids, light sources, directional lights, light id translations, the DFG lookup, both top-level structures and the environment map light in one bind group, and otherwise leave it unset.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/bind_group.rs:132`, `crates/bevy_solari/src/scene/binder/bind_group.rs:215`, `crates/bevy_solari/src/scene/binder/bind_group.rs:314`, `crates/bevy_solari/src/scene/binder/mod.rs:69`, `crates/bevy_solari/src/scene/binder/instances.rs:28`, `crates/bevy_solari/src/scene/binder/assets.rs:23`, `crates/bevy_solari/src/realtime/prepare.rs:100`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: under accepted parity exception EXC-HTD-001 (council Q1) this behaviour is excluded from the WebGL2 profile, where the HTD-151 warning and skip applies; Bevy v0.20.1 has no webgl gate in bevy_solari, only the device feature check; the requirement holds on capable native devices.

#### Scenario: Acceptance

- **GIVEN** a scene with 2 instances, 1 material and 1 directional light
- **WHEN** the scene is prepared
- **THEN** one bind group holds 2 instances and 1 material

#### Scenario: Edge: no lights

- **GIVEN** a scene with 2 instances and no light source
- **WHEN** the scene is prepared
- **THEN** the bind group is unset

#### Scenario: Edge: no environment map

- **GIVEN** a scene with no environment map light, or one whose cubemap is not loaded
- **WHEN** the scene is prepared
- **THEN** the fallback cube texture is bound with zero intensity

#### Scenario: Edge: texture limit

- **GIVEN** materials that together need more than 5000 textures
- **WHEN** the scene is prepared
- **THEN** materials past the limit are deferred and not rendered, and a warning is logged once

#### Scenario: Edge: previous structure not built

- **GIVEN** a double-buffered scene whose previous top-level structure has not been built yet
- **WHEN** the bind group is created
- **THEN** the previous slot binds the current top-level structure and the bind group is not cached

#### Scenario: Edge: previous frame data

- **GIVEN** two extracted Solari lighting views, one with ReSTIR on
- **WHEN** the scene is prepared, and then that view turns ReSTIR off
- **THEN** the previous-frame data flag is present and the previous top-level structure is retained exactly while some extracted view has ReSTIR on, and in the frame the last such view turns it off the flag is removed and the previous structure is dropped

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that binds no environment map
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-163 fails
