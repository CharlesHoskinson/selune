# Hearth render phases, draw functions and batching

## ADDED Requirements

### Requirement: HRN-091 Phase items and draw functions

The Hearth renderer shall draw each phase item by looking up its draw function id in the DrawFunctions registry of its phase item type and running that draw function with the tracked render pass, the view and the item.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/draw.rs:24`, `crates/bevy_render/src/render_phase/draw.rs:114`, `crates/bevy_render/src/render_phase/mod.rs:2035`.

Bridge ops: `gl_draw_arrays`, `gl_draw_elements`.

#### Scenario: Acceptance

- **GIVEN** a draw function registered for a phase item type and one item that names it
- **WHEN** the phase renders
- **THEN** the draw function runs once with that item

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-091 fails

### Requirement: HRN-092 Render command composition

The Hearth renderer shall run the render commands of a composed draw function in tuple order and stop the draw at the first command that returns Skip or Failure.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/draw.rs:181`, `crates/bevy_render/src/render_phase/draw.rs:224`, `crates/bevy_render/src/render_phase/draw.rs:293`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a draw function of three commands where the second returns Skip
- **WHEN** an item draws
- **THEN** the first two commands run and the third does not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-092 fails

### Requirement: HRN-093 Missing draw function

If a phase item names a draw function id that is not registered, then the Hearth renderer shall skip that item and report a draw error naming the id.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/draw.rs:45`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a phase item with an unregistered draw function id
- **WHEN** the phase renders
- **THEN** no draw call is issued for the item and a draw error is reported

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-093 fails

### Requirement: HRN-094 Tracked render pass state

The Hearth tracked render pass shall skip a set-pipeline, set-bind-group, set-vertex-buffer or set-index-buffer call whose arguments equal the currently bound state and forward every other call to the GPU pass.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/draw_state.rs:132`, `crates/bevy_render/src/render_phase/draw_state.rs:165`, `crates/bevy_render/src/render_phase/draw_state.rs:182`, `crates/bevy_render/src/render_phase/draw_state.rs:111`.

Bridge ops: `gl_use_program`, `gl_bind_vertex_array`, `gl_bind_buffer`.

#### Scenario: Acceptance

- **GIVEN** a tracked pass that sets the same pipeline twice
- **WHEN** the calls run
- **THEN** the GPU pass receives one set-pipeline call

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-094 fails

### Requirement: HRN-095 Tracked render pass draws

The Hearth tracked render pass shall issue direct, indexed, instanced and indirect draw calls with the given vertex, index and instance ranges against the bound state.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/draw_state.rs:275`, `crates/bevy_render/src/render_phase/draw_state.rs:398`, `crates/bevy_render/src/render_phase/draw_state.rs:426`.

Bridge ops: `gl_draw_arrays`, `gl_draw_elements`, `gl_draw_arrays_instanced`; bridge gaps: `gl_draw_elements_instanced`.

#### Scenario: Acceptance

- **GIVEN** a bound mesh of 6 indices
- **WHEN** draw_indexed runs with indices 0 to 6 and instances 0 to 2
- **THEN** one indexed draw of 6 indices and 2 instances is issued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-095 fails

### Requirement: HRN-096 Indirect and multi-draw calls

The Hearth tracked render pass shall forward indirect and multi-draw indirect calls with their buffer, offset and count, issuing count single indirect draws on a device without multi-draw indirect support.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/draw_state.rs:479`, `crates/bevy_render/src/render_phase/draw_state.rs:518`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`.

#### Scenario: Acceptance

- **GIVEN** a device without multi-draw indirect and a multi-draw of 3 indirect draws
- **WHEN** the call runs
- **THEN** three single indirect draws are issued with the same arguments

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-096 fails

### Requirement: HRN-097 Mesh shader draws

Where the device reports mesh shader support, the Hearth tracked render pass shall issue direct and indirect mesh-task draws with the given group counts.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/draw_state.rs:288`, `crates/bevy_render/src/render_phase/draw_state.rs:314`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`.

#### Scenario: Acceptance

- **GIVEN** a native device with mesh shader support and a mesh pipeline
- **WHEN** draw_mesh_tasks runs with 4 by 1 by 1 groups
- **THEN** one mesh-task draw of 4 groups is issued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-097 fails

### Requirement: HRN-098 Pass state setters

The Hearth tracked render pass shall set the stencil reference, scissor rectangle, immediates, viewport, camera viewport, blend constant and debug markers on the GPU pass with the given values.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/draw_state.rs:633`, `crates/bevy_render/src/render_phase/draw_state.rs:642`, `crates/bevy_render/src/render_phase/draw_state.rs:660`, `crates/bevy_render/src/render_phase/draw_state.rs:686`.

Bridge ops: `gl_viewport`; bridge gaps: `gl_scissor`, `gl_stencil_func`, `gl_blend_color`.

#### Scenario: Acceptance

- **GIVEN** a camera with a viewport at 10, 20 of size 100 by 50
- **WHEN** set_camera_viewport runs
- **THEN** the GPU viewport is x 10, y 20, width 100, height 50

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-098 fails

### Requirement: HRN-099 Sorted render phases

When a sorted render phase is sorted, the Hearth renderer shall order its items by ascending sort key.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/mod.rs:1893`, `crates/bevy_render/src/render_phase/mod.rs:1959`, `crates/bevy_render/src/render_phase/mod.rs:2195`, `crates/bevy_render/src/render_phase/mod.rs:2284`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** three transparent items with sort keys 3, 1 and 2
- **WHEN** the phase sorts
- **THEN** the items are ordered by keys 1, 2, 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-099 fails

### Requirement: HRN-100 Sorted phase retained and transient items

The Hearth renderer shall keep retained sorted phase items across frames until removed and drop transient sorted phase items at the start of each frame.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/mod.rs:1923`, `crates/bevy_render/src/render_phase/mod.rs:1930`, `crates/bevy_render/src/render_phase/mod.rs:1697`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** one retained and one transient item in a sorted phase
- **WHEN** a new frame starts
- **THEN** the retained item remains and the transient item is gone

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-100 fails

### Requirement: HRN-101 Binned render phases

The Hearth renderer shall group binned phase items by batch set key and bin key, render the bins of each batch set in key order and draw each bin with one instanced or multi-draw call.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/mod.rs:109`, `crates/bevy_render/src/render_phase/mod.rs:1063`, `crates/bevy_render/src/render_phase/mod.rs:1169`, `crates/bevy_render/src/render_phase/mod.rs:2147`.

Bridge ops: `gl_draw_elements`, `gl_draw_arrays_instanced`; bridge gaps: `gl_draw_elements_instanced`.

#### Scenario: Acceptance

- **GIVEN** five opaque items of one mesh and material and two of another
- **WHEN** the phase renders
- **THEN** two draw calls are issued with instance counts 5 and 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-101 fails

### Requirement: HRN-102 Unbatchable binned entities

The Hearth renderer shall draw each binned entity marked unbatchable with its own draw call after the batched bins of its key.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/mod.rs:917`, `crates/bevy_render/src/batching/mod.rs:26`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with NoAutomaticBatching and four batchable entities of the same key
- **WHEN** the phase renders
- **THEN** the unbatchable entity draws alone and the four draw as one batch

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-102 fails

### Requirement: HRN-103 Multidrawable batch sets

Where the device supports multi-draw indirect, the Hearth renderer shall render each multidrawable batch set of a binned phase with one multi-draw call whose draw count equals the number of bins in the set.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/mod.rs:184`, `crates/bevy_render/src/render_phase/mod.rs:476`, `crates/bevy_render/src/render_phase/mod.rs:2357`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`.

#### Scenario: Acceptance

- **GIVEN** a batch set of three multidrawable bins
- **WHEN** the phase renders on a multi-draw device
- **THEN** one multi-draw call with draw count 3 is issued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-103 fails

### Requirement: HRN-104 Phase plugins and per-view phases

The Hearth renderer shall keep one binned or sorted phase per retained view entity, create it for each extracted view and remove the phase of a view that is no longer extracted.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/mod.rs:91`, `crates/bevy_render/src/render_phase/mod.rs:1598`, `crates/bevy_render/src/render_phase/mod.rs:1719`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two cameras, one of which is then despawned
- **WHEN** two frames run
- **THEN** one view phase remains

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-104 fails

### Requirement: HRN-105 View range finder

The Hearth renderer shall compute the view distance of a world position as the z coordinate of that position in the view space of the camera.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/rangefinder.rs:4`, `crates/bevy_render/src/render_phase/rangefinder.rs:20`, `crates/bevy_render/src/render_phase/rangefinder.rs:33`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a view whose world transform is a translation to z equal to -1
- **WHEN** the distance of the origin and of the point at z equal to 1 is computed
- **THEN** the distances are 1 and 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-105 fails

### Requirement: HRN-106 CPU batching without GPU preprocessing

Where GPU preprocessing is unavailable, the Hearth renderer shall batch consecutive phase items with equal batch data on the CPU, write their instance data to one instance buffer and draw each batch with one instanced call.

Source: Bevy v0.20.1 `crates/bevy_render/src/batching/no_gpu_preprocessing.rs:29`, `crates/bevy_render/src/batching/no_gpu_preprocessing.rs:77`, `crates/bevy_render/src/batching/no_gpu_preprocessing.rs:108`.

Bridge ops: `gl_buffer_data_arena`, `gl_vertex_attrib_divisor`, `gl_draw_arrays_instanced`.

#### Scenario: Acceptance

- **GIVEN** a WebGL2 device and four sorted items with equal batch data
- **WHEN** batching runs
- **THEN** one batch of 4 instances is drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-106 fails

### Requirement: HRN-107 GPU preprocessing support level

When the renderer initialises, the Hearth renderer shall set the GPU preprocessing support level to None for a device without compute shaders, to PreprocessingOnly for a device without the culling features and to Culling otherwise, and cap each requested mode to that level.

Source: Bevy v0.20.1 `crates/bevy_render/src/batching/gpu_preprocessing.rs:116`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:130`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:1583`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a WebGL2 device
- **WHEN** the support level is computed and Culling is requested
- **THEN** the level is None and the capped mode is None

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-107 fails

### Requirement: HRN-108 GPU preprocessing and indirect parameters

Where GPU preprocessing is available, the Hearth renderer shall write per-instance input uniforms, preprocessing work items and indirect draw parameters for each phase and build the indirect draw arguments on the GPU before the phase draws.

Source: Bevy v0.20.1 `crates/bevy_render/src/batching/gpu_preprocessing.rs:179`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:786`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:977`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:3097`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`, `compute-dispatch`.

#### Scenario: Acceptance

- **GIVEN** a native device with compute and 3 binned meshes
- **WHEN** the prepare stage runs
- **THEN** the indirect parameters buffer holds 3 entries matching the mesh index counts

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-108 fails

### Requirement: HRN-109 Instance input buffer correctness

The Hearth renderer shall keep the instance input uniform buffer free-list consistent so that an added element reuses a removed slot and get returns the value last set for each live index.

Source: Bevy v0.20.1 `crates/bevy_render/src/batching/gpu_preprocessing.rs:315`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:359`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:3187`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an instance input buffer with elements at indices 0, 1 and 2 where 1 is removed
- **WHEN** a new element is added
- **THEN** it takes index 1 and indices 0 and 2 keep their values

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-109 fails

### Requirement: HRN-110 Occlusion culling

Where a view holds the OcclusionCulling component and GPU culling is supported, the Hearth renderer shall cull meshes whose bounds are hidden by the previous frame depth pyramid and draw meshes revealed this frame in a late pass.

Source: Bevy v0.20.1 `crates/bevy_render/src/occlusion_culling/mod.rs:17`, `crates/bevy_render/src/occlusion_culling/mod.rs:73`, `crates/bevy_render/src/occlusion_culling/mod.rs:81`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`, `compute-dispatch`.

#### Scenario: Acceptance

- **GIVEN** a view with occlusion culling and a mesh fully behind a wall
- **WHEN** two frames render
- **THEN** the hidden mesh issues no draw in the second frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-110 fails
