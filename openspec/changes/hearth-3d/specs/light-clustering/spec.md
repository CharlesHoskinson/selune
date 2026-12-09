# Hearth 3D: Clustered lighting

## ADDED Requirements

### Requirement: HTD-028 Default cluster configuration

The Hearth light module shall default to a fixed-Z cluster configuration with at most 4096 clusters, 24 depth slices, a first slice depth of 5, a far Z taken from the farthest clusterable object range and dynamic resizing on.

Source: Bevy v0.20.1 `crates/bevy_light/src/cluster/mod.rs:107`, `crates/bevy_light/src/cluster/mod.rs:288`, `crates/bevy_light/src/cluster/mod.rs:297`, `crates/bevy_light/src/cluster/assign.rs:351`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera without a cluster config
- **WHEN** the default config is read
- **THEN** it is FixedZ with total 4096, 24 slices, first slice depth 5, far Z mode max clusterable object range and dynamic resizing on

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default of 16 slices
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-028 fails

### Requirement: HTD-029 Cluster tiling covers the screen

When clusters are sized for a non-zero screen, the Hearth light module shall choose tile sizes of at least 1 and dimensions whose product covers the screen in each axis, with no whole spare tile row or column, no tile 1 pixel smaller that still covers, no more tiles than pixels per axis and no more clusters than the configured total.

Source: Bevy v0.20.1 `crates/bevy_light/src/cluster/mod.rs:311`, `crates/bevy_light/src/cluster/mod.rs:398`, `crates/bevy_light/src/cluster/assign.rs:335`, `crates/bevy_light/src/cluster/assign.rs:385`, `crates/bevy_light/src/cluster/test.rs:5`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: test_default_cluster_setup_small_screensizes (`crates/bevy_light/src/cluster/test.rs:30`), test_default_cluster_setup_small_x (`crates/bevy_light/src/cluster/test.rs:42`).

#### Scenario: Acceptance

- **GIVEN** every screen size from 1x1 to 99x99 and 1..9 by 1..4999 in both orientations
- **WHEN** clusters are sized with the default config
- **THEN** each axis is covered, no spare tile remains, no smaller tile covers and the count is at most 4096

#### Scenario: Zero size

- **GIVEN** a camera whose physical viewport has a zero width
- **WHEN** cluster assignment runs
- **THEN** its clusters are cleared and no tiling is computed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that rounds tile size down
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-029 fails

### Requirement: HTD-030 Clusterable object assignment

While GPU clustering is off, when clusters are assigned, the Hearth light module shall add each view-visible clusterable object whose render layers meet the view and whose bounding sphere meets the frustum to every cluster its refined sphere touches, culling spot lights by cone and skipping rectangular lights and light probes without storage buffers and clustered decals on devices that cannot use them.

Source: Bevy v0.20.1 `crates/bevy_light/src/cluster/assign.rs:191`, `crates/bevy_light/src/cluster/assign.rs:297`, `crates/bevy_light/src/cluster/assign.rs:491`, `crates/bevy_light/src/cluster/assign.rs:724`, `crates/bevy_light/src/cluster/mod.rs:479`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a view-visible point light whose sphere covers two clusters
- **WHEN** assignment runs
- **THEN** both clusters list the light and the point light count of each is 1

#### Scenario: Uniform overflow

- **GIVEN** no storage buffers and 300 visible point lights
- **WHEN** assignment runs
- **THEN** the list is sorted by type, shadowed lights first, then entity, truncated to 204 and one warning is logged

#### Scenario: Hidden layer

- **GIVEN** a point light on a render layer the camera does not see
- **WHEN** assignment runs
- **THEN** no cluster lists the light

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds the light only to the centre cluster
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-030 fails

### Requirement: HTD-031 Clustered forward buffers

While the device offers fewer than 3 read-only storage buffer bindings, the Hearth PBR renderer shall pack clustered lights into uniform buffers of 204 lights padded to 204, at most 4096 offset entries and at most 16384 index entries, and otherwise use storage buffers.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/cluster/mod.rs:31`, `crates/bevy_pbr/src/cluster/mod.rs:39`, `crates/bevy_pbr/src/cluster/mod.rs:310`, `crates/bevy_pbr/src/cluster/mod.rs:513`, `crates/bevy_pbr/src/cluster/mod.rs:585`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the WebGL2 path and 300 point lights in view
- **WHEN** clusters are prepared
- **THEN** 204 lights are uploaded, chosen by type, shadowed first, then entity

#### Scenario: Index overflow

- **GIVEN** the uniform path and more than 16384 cluster index entries
- **WHEN** clusters are prepared
- **THEN** index writing stops at 16384 and a warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes 300 entries into the uniform buffer
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-031 fails

### Requirement: HTD-032 CPU clustering fallback

If the target is Android or the iOS simulator, the adapter lacks compute shaders, the device allows no storage buffers per shader stage or the application clears the GPU clustering settings, then the Hearth PBR renderer shall assign clusters on the CPU and upload per-cluster offsets, type counts and object indices.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/cluster/mod.rs:79`, `crates/bevy_light/src/cluster/assign.rs:191`, `crates/bevy_pbr/src/cluster/mod.rs:380`, `crates/bevy_pbr/src/cluster/mod.rs:394`, `crates/bevy_pbr/src/cluster/mod.rs:478`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a device without compute shaders and a scene of 20 point lights
- **WHEN** a frame is rendered
- **THEN** the main-world clusters hold CPU object lists and the view has cluster offsets, counts and indices for those lights

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a CPU path that drops spot lights
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-032 fails

### Requirement: HTD-033 GPU clustering

Where GPU clustering settings are present and the device allows storage buffers, the Hearth PBR renderer shall cluster objects on the GPU before the early prepass in five passes, Z slicing, count raster, local allocation, global allocation and populate raster, with initial capacities of 1024 Z slices and 65536 indices that grow after a readback overflow.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/cluster/gpu.rs:136`, `crates/bevy_pbr/src/cluster/gpu.rs:181`, `crates/bevy_pbr/src/cluster/gpu.rs:888`, `crates/bevy_pbr/src/cluster/mod.rs:52`, `crates/bevy_pbr/src/cluster/mod.rs:58`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a native device with compute shaders and 20 point lights
- **WHEN** GPU clustering runs
- **THEN** the five clustering passes are recorded in order and every light lies in the clusters its sphere overlaps

#### Scenario: Capacity overflow

- **GIVEN** an index list capacity of 65536 and a frame that needs more indices
- **WHEN** the readback is processed
- **THEN** the index list capacity grows to the needed size and a warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips the Z-slicing pass
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-033 fails
