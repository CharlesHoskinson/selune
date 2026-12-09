# Hearth 3D: Solari ray-traced lighting

## ADDED Requirements

### Requirement: HTD-150 Solari plugin group and features

When the Solari plugins are added, the Hearth Solari module shall register the ray tracing scene plugin and the Solari lighting plugin, and report ray queries, buffer and texture binding arrays, non-uniform indexing and partially bound binding arrays as its required device features.

Source: Bevy v0.20.1 `crates/bevy_solari/src/lib.rs:39`, `crates/bevy_solari/src/lib.rs:51`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15, BG-16 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the Solari plugin group
- **WHEN** its plugins and required features are read
- **THEN** both plugins are listed and the five features are required

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that omits ray queries from the feature set
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-150 fails

### Requirement: HTD-151 Solari missing features

If the device lacks a Solari required feature, then the Hearth Solari module shall log a warning naming the missing features and leave the Solari lighting and path tracer render systems unregistered.

Source: Bevy v0.20.1 `crates/bevy_solari/src/realtime/mod.rs:71`, `crates/bevy_solari/src/pathtracer/mod.rs:40`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a device without ray queries
- **WHEN** the Solari lighting plugin finishes
- **THEN** one warning names the missing feature and no Solari node runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that panics
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-151 fails

### Requirement: HTD-152 Solari lighting defaults

When Solari lighting is created with default values, the Hearth Solari module shall set ReSTIR off, a confidence weight cap of 8, 8 primary and 4 secondary direct-light samples, 3 bounces, a world cache GI ray distance of 50 and reset on for the first frame.

Source: Bevy v0.20.1 `crates/bevy_solari/src/realtime/mod.rs:112`, `crates/bevy_solari/src/realtime/mod.rs:220`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default Solari lighting component
- **WHEN** its fields are read
- **THEN** max bounces is 3 and primary samples is 8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default of 1 bounce
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-152 fails

### Requirement: HTD-153 Solari real-time lighting

While a camera holds Solari lighting on a supported device, the Hearth Solari module shall compute direct and indirect diffuse and specular lighting by ray-traced light sampling against the scene, with a world radiance cache and temporal reuse, and write it to the view before the main pass completes.

Source: Bevy v0.20.1 `crates/bevy_solari/src/realtime/node.rs:86`, `crates/bevy_solari/src/realtime/prepare.rs:42`, `crates/bevy_solari/src/realtime/prepare.rs:46`, `crates/bevy_solari/src/realtime/prepare.rs:130`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: on wasm-gc this behaviour is listed as parity exception EXC-HTD-001 (awaiting owner sign-off); the requirement holds on native.

#### Scenario: Acceptance

- **GIVEN** a supported native device, an emissive cube and a white floor
- **WHEN** the frame renders with Solari lighting
- **THEN** the floor near the cube is lit by the cube

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips indirect light
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-153 fails

### Requirement: HTD-154 Solari path tracer

While a camera holds a path tracer component on a supported device, the Hearth Solari module shall accumulate path-traced samples into a viewport-sized accumulation texture and restart the accumulation on frames where reset is set or the camera transform changed.

Source: Bevy v0.20.1 `crates/bevy_solari/src/pathtracer/mod.rs:70`, `crates/bevy_solari/src/pathtracer/prepare.rs:19`, `crates/bevy_solari/src/pathtracer/extract.rs:30`, `crates/bevy_solari/src/pathtracer/node.rs:103`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: on wasm-gc this behaviour is listed as parity exception EXC-HTD-001 (awaiting owner sign-off); the requirement holds on native.

#### Scenario: Acceptance

- **GIVEN** a static scene and a path tracer camera that moves after 10 frames
- **WHEN** frames render
- **THEN** the accumulation restarts on the frame after the move

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps accumulating after the camera moves
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-154 fails

### Requirement: HTD-155 Ray tracing scene extraction

When the ray tracing scene is extracted, the Hearth Solari module shall include each entity with a ray tracing mesh and a standard material, its transform, material, emissive light sources, directional lights and environment map light.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/extract.rs:22`, `crates/bevy_solari/src/scene/extract.rs:88`, `crates/bevy_solari/src/scene/extract.rs:164`, `crates/bevy_solari/src/scene/types.rs:23`, `crates/bevy_solari/src/scene/mod.rs:37`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two ray tracing meshes and one plain mesh
- **WHEN** extraction runs
- **THEN** two instances are extracted

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that extracts the plain mesh
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-155 fails

### Requirement: HTD-156 Bottom-level acceleration structures

When a ray tracing mesh is added, changed or removed, the Hearth Solari module shall build, compact or delete its bottom-level acceleration structure and expose its device address to the top-level build.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/blas.rs:30`, `crates/bevy_solari/src/scene/blas.rs:83`, `crates/bevy_solari/src/scene/blas.rs:161`, `crates/bevy_solari/src/scene/blas.rs:201`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: on wasm-gc this behaviour is listed as parity exception EXC-HTD-001 (awaiting owner sign-off); the requirement holds on native.

#### Scenario: Acceptance

- **GIVEN** a ray tracing mesh that is removed
- **WHEN** the BLAS systems run
- **THEN** its BLAS is deleted

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaks the BLAS
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-156 fails

### Requirement: HTD-157 Top-level acceleration structure capacity

When the top-level acceleration structure is sized for an instance count, the Hearth Solari module shall start at a capacity of 128 and grow by half the current capacity, rounded up, until the count fits.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/tlas.rs:72`, `crates/bevy_solari/src/scene/binder/tlas.rs:84`, `crates/bevy_solari/src/scene/binder/tlas.rs:528`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: tlas_capacity_grows_geometrically_at_boundaries (`crates/bevy_solari/src/scene/binder/tlas.rs:528`).

#### Scenario: Acceptance

- **GIVEN** instance counts 0, 128, 129, 192 and 193
- **WHEN** capacities are computed
- **THEN** they are 128, 128, 192, 192 and 288

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that doubles capacity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-157 fails

### Requirement: HTD-158 Top-level acceleration structure build

When instances change, the Hearth Solari module shall write per-slot transforms and BLAS references into instance descriptors of 64 bytes with a compute pass and rebuild the top-level acceleration structure.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/tlas.rs:29`, `crates/bevy_solari/src/scene/binder/tlas.rs:332`, `crates/bevy_solari/src/scene/binder/tlas_build.rs:42`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: on wasm-gc this behaviour is listed as parity exception EXC-HTD-001 (awaiting owner sign-off); the requirement holds on native.

#### Scenario: Acceptance

- **GIVEN** one instance moved
- **WHEN** the TLAS build runs
- **THEN** the moved instance transform is in its descriptor

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that keeps the stale transform
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-158 fails

### Requirement: HTD-159 Index allocator reuse

When an index is released, the Hearth Solari module shall hand that index out on the next allocation without raising the high water mark.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/allocator.rs:5`, `crates/bevy_solari/src/scene/binder/allocator.rs:210`.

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

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/allocator.rs:105`, `crates/bevy_solari/src/scene/binder/allocator.rs:149`, `crates/bevy_solari/src/scene/binder/allocator.rs:175`, `crates/bevy_solari/src/scene/binder/allocator.rs:223`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: retained_binding_array_only_dirties_on_binding_changes (`crates/bevy_solari/src/scene/binder/allocator.rs:223`).

#### Scenario: Acceptance

- **GIVEN** key 7 acquired twice and released once
- **WHEN** the dirty flag is read after each step
- **THEN** it is set after the first acquire only and set again after the second release

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that marks dirty on every acquire
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-160 fails

### Requirement: HTD-161 Light index per source

When light sources are inserted into the light index, the Hearth Solari module shall give each distinct source id one dense slot, keep emissive and directional sources on the same entity separate, and on removal move the last slot into the freed slot.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/lights.rs:31`, `crates/bevy_solari/src/scene/binder/lights.rs:37`, `crates/bevy_solari/src/scene/binder/lights.rs:291`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: light_index_keeps_sources_on_the_same_entity_independent (`crates/bevy_solari/src/scene/binder/lights.rs:291`).

#### Scenario: Acceptance

- **GIVEN** an emissive source and a directional source on one entity
- **WHEN** both are inserted and the emissive one removed
- **THEN** the directional source moves to slot 0 and the length is 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that merges sources by entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-161 fails

### Requirement: HTD-162 Ray tracing scene lights

When ray tracing scene lights are updated, the Hearth Solari module shall upload one GPU light source per emissive mesh and directional light, and record light translations so that the realtime pass can invalidate stale reservoirs.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/lights.rs:21`, `crates/bevy_solari/src/scene/binder/lights.rs:138`, `crates/bevy_solari/src/scene/binder/lights.rs:251`, `crates/bevy_solari/src/scene/binder/mod.rs:60`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an emissive mesh that moves
- **WHEN** lights update
- **THEN** its translation is recorded once and consumed by the realtime pass

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that drops translations
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-162 fails

### Requirement: HTD-163 Ray tracing scene bindings

When the ray tracing scene is prepared, the Hearth Solari module shall bind instance geometry ids, transforms, materials with up to 5000 textures, light sources, the environment map and the TLAS in one bind group, and set the needs-previous-frame-data flag for realtime lighting.

Source: Bevy v0.20.1 `crates/bevy_solari/src/scene/binder/assets.rs:23`, `crates/bevy_solari/src/scene/binder/bind_group.rs:281`, `crates/bevy_solari/src/scene/binder/mod.rs:45`, `crates/bevy_solari/src/scene/binder/mod.rs:127`, `crates/bevy_solari/src/scene/binder/instances.rs:28`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: on wasm-gc this behaviour is listed as parity exception EXC-HTD-001 (awaiting owner sign-off); the requirement holds on native.

#### Scenario: Acceptance

- **GIVEN** a scene with 2 instances and 1 material
- **WHEN** the scene is prepared
- **THEN** one bind group holds 2 instances and 1 material

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that binds no environment map
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-163 fails
