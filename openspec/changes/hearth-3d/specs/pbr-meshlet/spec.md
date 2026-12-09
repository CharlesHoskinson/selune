# Hearth 3D: Meshlets

## ADDED Requirements

### Requirement: HTD-094 Meshlet mesh asset round trip

When a meshlet mesh is saved and loaded again, the Hearth PBR renderer shall write the little-endian u64 magic number 1717551717668, the u64 version 3, the bounding box and the u32 hierarchy depth uncompressed, followed by one LZ4 frame holding length-prefixed vertex position, normal, UV, index, hierarchy, meshlet and cull data slices, and load back an equal meshlet mesh.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/asset.rs:17`, `crates/bevy_pbr/src/meshlet/asset.rs:20`, `crates/bevy_pbr/src/meshlet/asset.rs:157`, `crates/bevy_pbr/src/meshlet/asset.rs:203`, `crates/bevy_pbr/src/meshlet/asset.rs:280`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a meshlet mesh built from a cube
- **WHEN** it is saved to bytes and loaded
- **THEN** every field of the loaded mesh equals the original

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that skips the hierarchy depth
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-094 fails

### Requirement: HTD-095 Meshlet asset load errors

If a meshlet mesh file has the wrong magic number or a version other than 3, then the Hearth PBR renderer shall reject the load with a wrong-file-type error for the magic number or a wrong-version error that names the version found.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/asset.rs:211`, `crates/bevy_pbr/src/meshlet/asset.rs:217`, `crates/bevy_pbr/src/meshlet/asset.rs:259`, `crates/bevy_pbr/src/meshlet/asset.rs:261`.

Bridge ops: OP-IO; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a meshlet file whose version field is 2
- **WHEN** it is loaded
- **THEN** the load fails with WrongVersion found 2

#### Scenario: Wrong magic

- **GIVEN** a file whose first 8 bytes are not the meshlet magic number
- **WHEN** it is loaded
- **THEN** the load fails with WrongFileType

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a loader that accepts version 2
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-095 fails

### Requirement: HTD-096 Meshlet mesh from a mesh

Where the meshlet processor feature is enabled, when an indexed triangle-list mesh with exactly position, normal and UV attributes is converted to a meshlet mesh, the Hearth PBR renderer shall build meshlet clusters, a bounding volume hierarchy of simplified levels of detail with depth at least 1, and positions snapped to 1/2^x centimetre for the given quantisation factor x, whose recommended default is 4.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/from_mesh.rs:32`, `crates/bevy_pbr/src/meshlet/from_mesh.rs:64`, `crates/bevy_pbr/src/meshlet/from_mesh.rs:204`, `crates/bevy_pbr/src/meshlet/from_mesh.rs:601`, `crates/bevy_pbr/src/meshlet/from_mesh.rs:959`.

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

If a mesh to convert is not a triangle list, does not have exactly the position, normal and UV attributes in that order and format, or lacks indices, then the Hearth PBR renderer shall reject the conversion with the matching error, checking topology, then attributes, then indices.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/from_mesh.rs:246`, `crates/bevy_pbr/src/meshlet/from_mesh.rs:1089`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a line-list mesh
- **WHEN** conversion runs
- **THEN** it fails with WrongMeshPrimitiveTopology

#### Scenario: Missing normals

- **GIVEN** an indexed triangle-list mesh with positions and UVs only
- **WHEN** conversion runs
- **THEN** it fails with WrongMeshVertexAttributes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that converts lines
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-097 fails

### Requirement: HTD-098 Meshlet rendering

While the meshlet plugin is active and not disabled by HTD-100 or HTD-101, and a visible entity holds a meshlet mesh component, the Hearth PBR renderer shall cull its clusters on the GPU, rasterise visible clusters into a visibility buffer and shade them with the entity material in the main opaque pass, plus the prepass and deferred G-buffer passes for views with a normal, motion vector or deferred prepass.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/mod.rs:201`, `crates/bevy_pbr/src/meshlet/mod.rs:249`, `crates/bevy_pbr/src/meshlet/visibility_buffer_raster_node.rs:21`, `crates/bevy_pbr/src/meshlet/material_shade_nodes.rs:29`, `crates/bevy_pbr/src/meshlet/material_shade_nodes.rs:115`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: per council ruling Q1/EXC-HTD-003 (modify), GPU meshlet rendering is excluded where the render backend is WebGL2, whose device lacks the meshlet features of HTD-100; there HTD-100 disables it and HTD-174 holds.

#### Scenario: Acceptance

- **GIVEN** a meshlet sphere with a red standard material on a supported native device
- **WHEN** the frame renders
- **THEN** the sphere is drawn red

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips culling and draws nothing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-098 fails

### Requirement: HTD-099 Meshlet persistent GPU buffer

When meshlet data is queued for upload to a persistent GPU buffer, the Hearth PBR renderer shall place it in a free range of the buffer, extend the buffer by the larger of twice its current size and the data size for data that fits no free range, copy the old contents into the larger buffer before writing, and make a range reusable once it is marked unused.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/persistent_buffer.rs:41`, `crates/bevy_pbr/src/meshlet/persistent_buffer.rs:52`, `crates/bevy_pbr/src/meshlet/persistent_buffer.rs:62`, `crates/bevy_pbr/src/meshlet/persistent_buffer.rs:85`, `crates/bevy_pbr/src/meshlet/persistent_buffer.rs:94`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15 (groups and gaps are defined in design.md).

Target note: per council ruling Q1/EXC-HTD-003 (modify), GPU meshlet rendering is excluded where the render backend is WebGL2, whose device lacks the meshlet features of HTD-100; there HTD-100 disables it and HTD-174 holds.

#### Scenario: Acceptance

- **GIVEN** an empty buffer, one queued write of 100 bytes, then that range marked unused and a second write of 100 bytes
- **WHEN** writes are performed
- **THEN** the second write gets range 0 to 100 and the buffer stays 100 bytes long

#### Scenario: Growth

- **GIVEN** a 100-byte buffer with no free range and a queued write of 40 bytes
- **WHEN** the write is queued
- **THEN** the buffer range grows to 300 bytes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that never reuses ranges
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-099 fails

### Requirement: HTD-100 Meshlet plugin requirements

If the device lacks any meshlet feature (64-bit texture atomics, texture atomics, 64-bit shader integers, subgroups, depth clip control or immediates) at render startup, then the Hearth PBR renderer shall log one error naming the missing features, report meshlet rendering as disabled to the app, stop running the meshlet render systems and keep the process running.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/mod.rs:120`, `crates/bevy_pbr/src/meshlet/mod.rs:174`, `crates/bevy_pbr/src/meshlet/mod.rs:217`, `crates/bevy_pbr/src/meshlet/mod.rs:220`, `crates/bevy_pbr/src/meshlet/mod.rs:224`.

Deviation from Bevy v0.20.1: Bevy calls std::process::exit(1) after the error; council rulings Q5e and Q6d/D14 (Q5-rule: never terminate the host process) replace the exit with a recoverable meshlet-disabled state, citing crates/bevy_pbr/src/meshlet/mod.rs:224.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a device without 64-bit texture atomics
- **WHEN** the meshlet plugin starts rendering
- **THEN** one error names the missing feature, meshlet rendering is reported disabled, no meshlet render system runs and the process keeps running

#### Scenario: WebGL2 backend

- **GIVEN** the meshlet plugin on the WebGL2 render backend, whose device reports none of the meshlet features
- **WHEN** render startup runs
- **THEN** one error names the missing features, the process does not exit and the next frame still renders

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that exits the process with code 1 when the feature is missing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-100 fails

### Requirement: HTD-101 Meshlet plugin with MSAA

If any 3D view uses MSAA other than off while the meshlet plugin is active, then the Hearth PBR renderer shall log one error that tells the user to add Msaa::Off to the camera, report meshlet rendering as disabled to the app, stop running the meshlet render systems and keep the process running.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/mod.rs:187`, `crates/bevy_pbr/src/meshlet/mod.rs:249`, `crates/bevy_pbr/src/meshlet/mod.rs:260`, `crates/bevy_pbr/src/meshlet/mod.rs:261`, `crates/bevy_pbr/src/meshlet/mod.rs:262`.

Deviation from Bevy v0.20.1: Bevy calls std::process::exit(1) after the error; council rulings Q5e and Q6d/D14 (Q5-rule: never terminate the host process) replace the exit with a recoverable meshlet-disabled state, citing crates/bevy_pbr/src/meshlet/mod.rs:262.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-07, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with 4x MSAA and the meshlet plugin
- **WHEN** the frame runs
- **THEN** one error names Msaa::Off, meshlet rendering is reported disabled, no meshlet render system runs and the process keeps running

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that renders silently or exits the process with code 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-101 fails

### Requirement: HTD-174 Meshlet assets and standard meshes without meshlet rendering

While meshlet rendering is unavailable because the device lacks a required meshlet feature, as on the WebGL2 render backend, the Hearth PBR renderer shall still load meshlet mesh assets, still convert meshes to meshlet meshes where the meshlet processor feature is enabled, and render Mesh3d entities through the standard mesh pipeline.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/mod.rs:154`, `crates/bevy_pbr/src/meshlet/mod.rs:155`, `crates/bevy_pbr/src/meshlet/mod.rs:157`, `crates/bevy_pbr/src/meshlet/from_mesh.rs:64`, `crates/bevy_pbr/Cargo.toml:30`, `crates/bevy_mesh/src/components.rs:103`, `crates/bevy_pbr/src/material.rs:1189`.

Deviation from Bevy v0.20.1: Bevy exits the process at render startup when features are missing, so this state never arises there; under council rulings Q1/EXC-HTD-003, Q5e and Q6d/D14 the app keeps running with the loader (registered in the main app before the render app check) and the CPU-only converter intact, citing crates/bevy_pbr/src/meshlet/mod.rs:224.

Bridge ops: OP-IO, OP-CAPS; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the meshlet plugin on the WebGL2 render backend, a saved meshlet mesh file and a Mesh3d cube with a red standard material
- **WHEN** the meshlet file is loaded and the frame renders
- **THEN** the meshlet mesh asset loads equal to the saved one and the cube is drawn red

#### Scenario: Conversion without meshlet rendering

- **GIVEN** a device without 64-bit texture atomics and the meshlet processor feature enabled
- **WHEN** an indexed triangle-list sphere with position, normal and UV attributes is converted with factor 4
- **THEN** the conversion returns a meshlet mesh with at least one meshlet

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips the asset loader and the standard mesh pipeline when meshlet features are missing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-174 fails

### Requirement: HTD-175 Meshlet cluster buffer slot limit

If the meshlet plugin is built with more than 2^25 cluster buffer slots, then the Hearth PBR renderer shall log one error that states the 2^25 cluster buffer slot limit, report meshlet rendering as disabled to the app, skip the meshlet render setup and keep the process running.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/meshlet/mod.rs:114`, `crates/bevy_pbr/src/meshlet/mod.rs:135`, `crates/bevy_pbr/src/meshlet/mod.rs:136`, `crates/bevy_pbr/src/meshlet/mod.rs:137`.

Deviation from Bevy v0.20.1: Bevy calls std::process::exit(1) after the error in MeshletPlugin::build; Q5-rule (terminating the process is a fix case, as in Q5e) replaces the exit with a recoverable meshlet-disabled state, citing crates/bevy_pbr/src/meshlet/mod.rs:137.

Bridge ops: OP-CAPS; bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a meshlet plugin with 2^25 + 1 cluster buffer slots
- **WHEN** the app is built
- **THEN** one error names the 2^25 limit, meshlet rendering is reported disabled and the process keeps running

#### Scenario: Limit allowed

- **GIVEN** a meshlet plugin with exactly 2^25 cluster buffer slots on a device with every meshlet feature
- **WHEN** the app is built
- **THEN** no cluster buffer slot error is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that exits the process with code 1 on the limit
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-175 fails
