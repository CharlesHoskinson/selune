# Hearth 3D: Clustered lighting

## ADDED Requirements

### Requirement: HTD-028 Default cluster configuration

Where a camera has no cluster config, the Hearth light module shall use a fixed-Z cluster configuration with at most 4096 clusters, 24 depth slices, a first slice depth of 5, the farthest clusterable object range as the far Z mode and dynamic resizing on.

Source: Bevy v0.20.1 `crates/bevy_light/src/cluster/mod.rs:107`, `crates/bevy_light/src/cluster/mod.rs:288`, `crates/bevy_light/src/cluster/mod.rs:297`, `crates/bevy_light/src/cluster/assign.rs:327`, `crates/bevy_light/src/cluster/assign.rs:351`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera without a cluster config
- **WHEN** the default config is read
- **THEN** it is FixedZ with total 4096, 24 slices, first slice depth 5, far Z mode max clusterable object range and dynamic resizing on

#### Scenario: Assignment default

- **GIVEN** a camera entity with no ClusterConfig component
- **WHEN** cluster assignment runs
- **THEN** the view is clustered with the default FixedZ config

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default of 16 slices
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-028 fails

### Requirement: HTD-029 Cluster tiling covers the screen

When clusters are sized for a non-zero screen, the Hearth light module shall choose tile sizes of at least 1 and dimensions whose product covers the screen in each axis, with no whole spare tile row or column, no tile 1 pixel smaller that still covers, no more tiles than pixels per axis and no more clusters than the configured total.

Source: Bevy v0.20.1 `crates/bevy_light/src/cluster/mod.rs:311`, `crates/bevy_light/src/cluster/mod.rs:398`, `crates/bevy_light/src/cluster/mod.rs:418`, `crates/bevy_light/src/cluster/assign.rs:329`, `crates/bevy_light/src/cluster/assign.rs:335`, `crates/bevy_light/src/cluster/test.rs:5`.

Deviation from Bevy v0.20.1: clearing a view while GPU clustering is on keeps its object list in GPU mode; Bevy flips a view already in GPU mode to an empty CPU list, contradicting the ClusterableObjects::Gpu doc (mod.rs:175) that GPU clustering keeps the lists off the CPU, citing crates/bevy_light/src/cluster/mod.rs:434.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

Bevy tests mapped as evidence: test_default_cluster_setup_small_screensizes (`crates/bevy_light/src/cluster/test.rs:30`), test_default_cluster_setup_small_x (`crates/bevy_light/src/cluster/test.rs:42`).

#### Scenario: Acceptance

- **GIVEN** every screen size from 1x1 to 99x99 and 1..9 by 1..4999 in both orientations
- **WHEN** clusters are sized with the default config
- **THEN** each axis is covered, no spare tile remains, no smaller tile covers and the count is at most 4096

#### Scenario: Zero size

- **GIVEN** a camera whose physical viewport has a zero width, or a camera whose cluster config is None
- **WHEN** cluster assignment runs
- **THEN** its clusters are cleared to tile size 1x1, dimensions 0x0x0 and near and far 0, and no tiling is computed

#### Scenario: Cleared view keeps GPU mode

- **GIVEN** GPU clustering settings present and a view whose object list is in GPU mode
- **WHEN** its viewport shrinks to zero width and cluster assignment runs
- **THEN** the view is cleared and its object list stays in GPU mode

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that rounds tile size down
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-029 fails

### Requirement: HTD-030 Clusterable object assignment

While GPU clustering is off, when clusters are assigned, the Hearth light module shall add each view-visible clusterable object whose render layers meet the view and whose bounding sphere meets the frustum to every cluster its refined sphere touches, culling spot lights by cone, and skipping rectangular lights and light probes on devices without 3 read-only storage buffer bindings and clustered decals on devices that cannot use them.

Source: Bevy v0.20.1 `crates/bevy_light/src/cluster/assign.rs:191`, `crates/bevy_light/src/cluster/assign.rs:232`, `crates/bevy_light/src/cluster/assign.rs:279`, `crates/bevy_light/src/cluster/assign.rs:297`, `crates/bevy_light/src/cluster/assign.rs:115`, `crates/bevy_light/src/cluster/assign.rs:724`, `crates/bevy_light/src/cluster/mod.rs:479`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a view-visible point light whose sphere covers two clusters
- **WHEN** assignment runs
- **THEN** both clusters list the light and the point light count of each is 1

#### Scenario: Uniform overflow

- **GIVEN** a device without 3 read-only storage buffer bindings and 300 visible point lights
- **WHEN** assignment runs
- **THEN** the list is sorted by type, shadowed lights first, then volumetric lights first, then entity, truncated to 204, and a warning is logged on the first overflow only

#### Scenario: Hidden layer

- **GIVEN** a point light on a render layer the camera does not see
- **WHEN** assignment runs
- **THEN** no cluster lists the light

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that adds the light only to the centre cluster
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-030 fails

### Requirement: HTD-031 Clustered forward buffers

Where the render backend is WebGL2 or the device otherwise offers fewer than 3 read-only storage buffer bindings per shader stage, the Hearth PBR renderer shall pack clustered lights into uniform buffers holding the first 204 lights in render order padded to 204, at most 4096 cluster offset-and-count entries and at most 16384 8-bit object indices, and otherwise use storage buffers.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/cluster/mod.rs:31`, `crates/bevy_pbr/src/cluster/mod.rs:39`, `crates/bevy_pbr/src/cluster/mod.rs:310`, `crates/bevy_pbr/src/cluster/mod.rs:316`, `crates/bevy_pbr/src/cluster/mod.rs:513`, `crates/bevy_pbr/src/cluster/mod.rs:585`, `crates/bevy_pbr/src/render/light.rs:1274`, `crates/bevy_render/src/renderer/render_device.rs:302`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the WebGL2 backend and 300 point lights in view
- **WHEN** clusters are prepared
- **THEN** 204 lights are uploaded, chosen by type, shadowed first, then volumetric first, then entity

#### Scenario: Index overflow

- **GIVEN** the uniform path and more than 16384 cluster index entries
- **WHEN** clusters are prepared
- **THEN** index writing stops at 16384, the remaining clusters of the view keep zero counts and a warning is logged

#### Scenario: Offset overflow

- **GIVEN** the uniform path and more than 4096 clusters
- **WHEN** clusters are prepared
- **THEN** offsets past 4096 are dropped and a warning is logged for each

#### Scenario: Storage path

- **GIVEN** a native device with at least 3 read-only storage buffer bindings and 300 point lights
- **WHEN** clusters are prepared
- **THEN** all 300 lights are uploaded to storage buffers

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that writes 300 entries into the uniform buffer
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-031 fails

### Requirement: HTD-032 CPU clustering fallback

Where the render backend is WebGL2, the target is Android or the iOS simulator, the adapter lacks compute shaders, the device allows no storage buffers per shader stage or the application has cleared the GPU clustering settings, the Hearth PBR renderer shall assign clusters on the CPU and, for each active camera, upload per-cluster offsets, type counts and object indices.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/cluster/mod.rs:79`, `crates/bevy_light/src/cluster/assign.rs:191`, `crates/bevy_pbr/src/cluster/mod.rs:380`, `crates/bevy_pbr/src/cluster/mod.rs:394`, `crates/bevy_pbr/src/cluster/mod.rs:478`, `crates/bevy_pbr/src/lib.rs:395`, `crates/bevy_pbr/src/lib.rs:439`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the WebGL2 backend and a scene of 20 point lights
- **WHEN** a frame is rendered
- **THEN** the main-world clusters hold CPU object lists and the view has cluster offsets, counts and indices for those lights

#### Scenario: Settings cleared

- **GIVEN** a native device with compute shaders whose application sets the GPU clustering settings to none
- **WHEN** a frame is rendered
- **THEN** clusters are assigned on the CPU and no GPU clustering pass runs

#### Scenario: Inactive camera

- **GIVEN** an inactive camera
- **WHEN** clusters are extracted
- **THEN** the view carries no extracted clusterable objects or cluster config

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a CPU path that drops spot lights
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-032 fails

### Requirement: HTD-033 GPU clustering

Where GPU clustering settings are present and the render backend is not WebGL2 and allows storage buffers per shader stage, the Hearth PBR renderer shall cluster objects on the GPU before the early prepass in five passes, Z slicing, count raster, local allocation, global allocation and populate raster, with initial capacities of 1024 Z slices and 65536 indices that grow to the next power of two of the need, with a warning, after a readback overflow.

Source: Bevy v0.20.1 `crates/bevy_pbr/src/cluster/gpu.rs:136`, `crates/bevy_pbr/src/cluster/gpu.rs:181`, `crates/bevy_pbr/src/cluster/gpu.rs:398`, `crates/bevy_pbr/src/cluster/gpu.rs:887`, `crates/bevy_pbr/src/cluster/mod.rs:52`, `crates/bevy_pbr/src/cluster/mod.rs:58`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a native device with compute shaders and 20 point lights
- **WHEN** GPU clustering runs
- **THEN** the five clustering passes are recorded in order and every light lies in the clusters its sphere overlaps

#### Scenario: Capacity overflow

- **GIVEN** an index list capacity of 65536 and a frame whose readback reports 70000 indices
- **WHEN** the readback is processed
- **THEN** the index list capacity grows to 131072 and a warning is logged

#### Scenario: No storage buffers

- **GIVEN** a device with zero storage buffers per shader stage
- **WHEN** the renderer starts
- **THEN** no GPU clustering pipeline or pass is set up

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips the Z-slicing pass
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-033 fails

### Requirement: HTD-172 Cluster depth slicing

When clusters are sized for a view, the Hearth light module shall take the first slice depth from the orthographic near plane, from the larger of the configured depth and far Z for one perspective slice, or else from the configured depth, scaled by the inverse camera Z scale, take far Z from the constant or the previous frame's farthest object depth with a default of 1000, but no nearer than the first slice, and space perspective slices logarithmically and orthographic slices linearly.

Source: Bevy v0.20.1 `crates/bevy_light/src/cluster/assign.rs:38`, `crates/bevy_light/src/cluster/assign.rs:350`, `crates/bevy_light/src/cluster/assign.rs:356`, `crates/bevy_light/src/cluster/assign.rs:374`, `crates/bevy_light/src/cluster/assign.rs:819`, `crates/bevy_light/src/cluster/assign.rs:905`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a perspective camera with unit scale, the default config and no previous frame
- **WHEN** clusters are sized
- **THEN** near is 5, far is 1000, slice 0 spans 0 to 5 and slice k for k of 1 to 23 ends at 5 times 200 to the power k over 23

#### Scenario: Orthographic

- **GIVEN** an orthographic camera with near 0.1 and far 100 and a constant far Z of 100
- **WHEN** clusters are sized
- **THEN** the 24 slices split the depth from 0.1 to 100 into equal parts

#### Scenario: Single slice

- **GIVEN** a perspective FixedZ config with one slice and a constant far Z of 50
- **WHEN** clusters are sized
- **THEN** the first slice depth and far Z are both 50

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that spaces perspective slices linearly
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-172 fails

### Requirement: HTD-173 Dynamic cluster resizing

Where the render backend is WebGL2 or the device otherwise offers fewer than 3 read-only storage buffer bindings per shader stage, while dynamic resizing is on, when the previous frame's total cluster index count exceeds 16384, the Hearth light module shall scale the requested X and Y cluster counts by the square root of 16384 over that count, rounded down to at least 1, before tiling.

Source: Bevy v0.20.1 `crates/bevy_light/src/cluster/assign.rs:385`, `crates/bevy_light/src/cluster/assign.rs:400`, `crates/bevy_pbr/src/cluster/mod.rs:587`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the WebGL2 backend, a 1920x1080 view with the default config requesting 17x9x24 clusters and a previous frame index count of 65536
- **WHEN** clusters are sized
- **THEN** the requested counts become 8x4x24 and the tiles are 240x270 pixels

#### Scenario: Storage buffers

- **GIVEN** a device with 3 read-only storage buffer bindings and a previous frame index count of 65536
- **WHEN** clusters are sized
- **THEN** the requested counts stay 17x9x24

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that resizes when storage buffers are available
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-173 fails
