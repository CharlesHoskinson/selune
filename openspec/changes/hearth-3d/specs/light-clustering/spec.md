# Hearth 3D: Clustered lighting

## ADDED Requirements

### Requirement: HTD-028 Default cluster configuration

The Hearth light module shall default to a fixed-Z cluster configuration with at most 4096 clusters, 24 depth slices and dynamic resizing on.

Source: Bevy v0.20.1 `crates/bevy_light/src/cluster/mod.rs:107`, `crates/bevy_light/src/cluster/mod.rs:297`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera without a cluster config
- **WHEN** the default config is read
- **THEN** it is FixedZ with total 4096 and 24 slices

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default of 16 slices
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-028 fails

### Requirement: HTD-029 Cluster tiling covers the screen

When clusters are sized for a screen, the Hearth light module shall choose tile sizes and dimensions whose product covers the screen in each axis, with no whole spare tile row or column, and no more clusters than the configured total.

Source: Bevy v0.20.1 `crates/bevy_light/src/cluster/test.rs:5`, `crates/bevy_light/src/cluster/test.rs:30`, `crates/bevy_light/src/cluster/test.rs:42`, `crates/bevy_light/src/cluster/assign.rs:819`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: test_default_cluster_setup_small_screensizes (`crates/bevy_light/src/cluster/test.rs:30`), test_default_cluster_setup_small_x (`crates/bevy_light/src/cluster/test.rs:42`).

#### Scenario: Acceptance

- **GIVEN** every screen size from 1x1 to 99x99 and 1..9 by 1..4999
- **WHEN** clusters are sized with the default config
- **THEN** each axis is covered, no spare tile remains and the count is at most 4096

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that rounds tile size down
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-029 fails

### Requirement: HTD-030 Clusterable object assignment

When clusters are assigned, the Hearth light module shall add each point light, spot light, rectangular light, reflection probe, irradiance volume and clustered decal to every cluster its bounding volume intersects, ordered by object type.

Source: Bevy v0.20.1 `crates/bevy_light/src/cluster/assign.rs:53`, `crates/bevy_light/src/cluster/assign.rs:64`, `crates/bevy_light/src/cluster/assign.rs:115`, `crates/bevy_light/src/cluster/mod.rs:473`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a point light whose sphere covers two clusters
- **WHEN** assignment runs
- **THEN** both clusters list the light and no other cluster does

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds the light only to the centre cluster
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-030 fails

### Requirement: HTD-031 Clustered forward buffers

While storage buffers are unavailable, the Hearth PBR renderer shall pack clustered objects into uniform buffers of at most 204 objects, 4096 offset entries and 16384 index entries, and otherwise use storage buffers.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/cluster/mod.rs:31`, `crates/bevy_pbr/src/cluster/mod.rs:39`, `crates/bevy_pbr/src/cluster/mod.rs:585`, `crates/bevy_pbr/src/cluster/mod.rs:587`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the WebGL2 path and 300 point lights in view
- **WHEN** clusters are prepared
- **THEN** 204 lights are uploaded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes 300 entries into the uniform buffer
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-031 fails

### Requirement: HTD-032 CPU clustering fallback

If the device lacks compute shaders or storage buffers, then the Hearth PBR renderer shall assign clusters on the CPU and produce the same per-cluster object lists that GPU clustering produces.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/cluster/mod.rs:64`, `crates/bevy_pbr/src/cluster/mod.rs:380`, `crates/bevy_pbr/src/cluster/mod.rs:394`, `crates/bevy_pbr/src/cluster/mod.rs:478`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a scene of 20 point lights rendered once with GPU clustering and once with CPU clustering
- **WHEN** the cluster lists are compared
- **THEN** they are equal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a CPU path that drops spot lights
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-032 fails

### Requirement: HTD-033 GPU clustering

Where the device supports compute shaders and storage buffers, the Hearth PBR renderer shall assign clusterable objects to clusters on the GPU by Z-slicing, allocation and rasterisation passes with initial capacities of 1024 Z slices and 65536 indices.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/cluster/gpu.rs:122`, `crates/bevy_pbr/src/cluster/mod.rs:52`, `crates/bevy_pbr/src/cluster/mod.rs:58`, `crates/bevy_pbr/src/cluster/gpu.rs:1559`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a native device with compute shaders and 20 point lights
- **WHEN** GPU clustering runs
- **THEN** the cluster lists equal the CPU reference

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips the Z-slicing pass
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-033 fails
