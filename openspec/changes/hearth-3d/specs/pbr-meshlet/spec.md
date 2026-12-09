# Hearth 3D: Meshlets

## ADDED Requirements

### Requirement: HTD-094 Meshlet mesh asset round trip

When a meshlet mesh is saved and loaded again, the Hearth PBR renderer shall write the magic number, version 3, bounding box and hierarchy depth followed by LZ4-framed vertex, index, hierarchy, meshlet and cull data, and load back an equal meshlet mesh.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/asset.rs:20`, `crates/bevy_pbr/src/meshlet/asset.rs:149`, `crates/bevy_pbr/src/meshlet/asset.rs:196`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a meshlet mesh built from a cube
- **WHEN** it is saved to bytes and loaded
- **THEN** the loaded mesh equals the original

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that skips the hierarchy depth
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-094 fails

### Requirement: HTD-095 Meshlet asset load errors

If a meshlet mesh file has the wrong magic number or a version other than 3, then the Hearth PBR renderer shall reject the load with a wrong-file-type or wrong-version error that names the version found.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/asset.rs:210`, `crates/bevy_pbr/src/meshlet/asset.rs:216`, `crates/bevy_pbr/src/meshlet/asset.rs:257`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a meshlet file whose version field is 2
- **WHEN** it is loaded
- **THEN** the load fails with WrongVersion found 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that accepts version 2
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-095 fails

### Requirement: HTD-096 Meshlet mesh from a mesh

When a triangle-list mesh with positions, normals, UVs and indices is converted to a meshlet mesh, the Hearth PBR renderer shall build meshlet clusters, a bounding volume hierarchy of simplified levels of detail and quantised positions with the given quantisation factor, 4 by default.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/from_mesh.rs:32`, `crates/bevy_pbr/src/meshlet/from_mesh.rs:64`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an indexed sphere mesh
- **WHEN** it is converted with factor 4
- **THEN** the result has at least one meshlet and a hierarchy depth above 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes unquantised positions
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-096 fails

### Requirement: HTD-097 Meshlet conversion errors

If a mesh to convert is not a triangle list, lacks indices, or has attributes other than position, normal and UV, then the Hearth PBR renderer shall reject the conversion with the matching error.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/from_mesh.rs:1089`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a line-list mesh
- **WHEN** conversion runs
- **THEN** it fails with WrongMeshPrimitiveTopology

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that converts lines
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-097 fails

### Requirement: HTD-098 Meshlet rendering

While a mesh entity holds a meshlet mesh component, the Hearth PBR renderer shall cull its clusters on the GPU, rasterise visible clusters into a visibility buffer and shade them with the entity's material in the main, prepass and deferred G-buffer passes.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/mod.rs:106`, `crates/bevy_pbr/src/meshlet/mod.rs:235`, `crates/bevy_pbr/src/meshlet/visibility_buffer_raster_node.rs:21`, `crates/bevy_pbr/src/meshlet/material_shade_nodes.rs:29`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: on wasm-gc this behaviour is listed as parity exception EXC-HTD-003 (awaiting owner sign-off); the requirement holds on native.

#### Scenario: Acceptance

- **GIVEN** a meshlet sphere with a red standard material on a supported native device
- **WHEN** the frame renders
- **THEN** the sphere is drawn red

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips culling and draws nothing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-098 fails

### Requirement: HTD-099 Meshlet persistent GPU buffer

When meshlet data is queued for upload to a persistent GPU buffer, the Hearth PBR renderer shall place it in a free range of the buffer, grow the buffer by the larger of its current size and the data size for data that fits no free range, and make a range reusable once it is marked unused.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/persistent_buffer.rs:41`, `crates/bevy_pbr/src/meshlet/persistent_buffer.rs:51`, `crates/bevy_pbr/src/meshlet/persistent_buffer.rs:85`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15 (groups and gaps are defined in design.md).

Target note: on wasm-gc this behaviour is listed as parity exception EXC-HTD-003 (awaiting owner sign-off); the requirement holds on native.

#### Scenario: Acceptance

- **GIVEN** two queued writes of 100 bytes, then the first marked unused and a third write of 100 bytes
- **WHEN** writes are performed
- **THEN** the third write reuses the first range

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that never reuses ranges
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-099 fails

### Requirement: HTD-100 Meshlet plugin requirements

If the device lacks the meshlet features (64-bit texture atomics, texture atomics, 64-bit shader integers, subgroups, depth clip control and immediates), then the Hearth PBR renderer shall log an error naming the missing features and leave the meshlet render systems unregistered.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/mod.rs:120`, `crates/bevy_pbr/src/meshlet/mod.rs:218`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a device without 64-bit texture atomics
- **WHEN** the meshlet plugin finishes
- **THEN** one error names the missing feature and no meshlet node runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that panics
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-100 fails

### Requirement: HTD-101 Meshlet plugin with MSAA

If a camera uses MSAA while the meshlet plugin is active, then the Hearth PBR renderer shall log an error that tells the user to set MSAA off.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/mod.rs:261`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-07, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with 4x MSAA and the meshlet plugin
- **WHEN** the frame runs
- **THEN** one error names Msaa::Off

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that renders silently
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-101 fails
