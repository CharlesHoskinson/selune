# Hearth render phases, draw functions and batching

## ADDED Requirements

### Requirement: HRN-091 Phase items and draw functions

The Hearth renderer shall draw each phase item by looking up its draw function id in the DrawFunctions registry of its phase item type and running that draw function with the tracked render pass, the view and the item.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/mod.rs:2003`, `crates/bevy_render/src/render_phase/mod.rs:1225`, `crates/bevy_render/src/render_phase/draw.rs:322`.

Bridge ops: `gl_draw_arrays`, `gl_draw_elements`.

#### Scenario: Acceptance

- **GIVEN** a draw function registered for a phase item type and one item that names it
- **WHEN** the phase renders
- **THEN** the draw function runs once with that item

#### Scenario: Edge case

- **GIVEN** a sorted phase item whose batch range is empty
- **WHEN** the phase renders
- **THEN** no draw function runs for that item

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-091 fails

### Requirement: HRN-092 Render command composition

The Hearth renderer shall run the render commands of a composed draw function in tuple order and stop the draw at the first command that returns Skip or Failure.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/draw.rs:252`, `crates/bevy_render/src/render_phase/draw.rs:342`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a draw function of three commands where the second returns Skip
- **WHEN** an item draws
- **THEN** the first two commands run and the third does not

#### Scenario: Edge case

- **GIVEN** a draw function of two commands where the first returns Failure with a reason
- **WHEN** an item draws
- **THEN** the second command does not run and the draw returns a render command failure error carrying that reason

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-092 fails

### Requirement: HRN-093 Missing draw function

If a binned or sorted phase item names a draw function id that is not registered for its phase item type, then the Hearth renderer shall skip that item and the items its batch range covers without a draw call or error and continue with the next item.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/mod.rs:1225`, `crates/bevy_render/src/render_phase/mod.rs:1365`, `crates/bevy_render/src/render_phase/mod.rs:1400`, `crates/bevy_render/src/render_phase/mod.rs:2003`.

Deviation from Bevy v0.20.1: a sorted phase item with a non-empty batch range and an unregistered draw function id panics on unwrap and terminates the process, while binned items are skipped; Hearth skips the sorted item the same way and continues after its batch range, `crates/bevy_render/src/render_phase/mod.rs:2003`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a binned phase with two items where the first names an unregistered draw function id
- **WHEN** the phase renders
- **THEN** no draw call is issued for the first item, no error is returned and the second item draws

#### Scenario: Edge case

- **GIVEN** a sorted phase whose first item has a batch range of 2 and names an unregistered draw function id, followed by a third item with a registered draw function
- **WHEN** the phase renders
- **THEN** no draw call is issued for the first two items, no error is returned and the third item draws

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-093 fails

### Requirement: HRN-094 Tracked render pass state

The Hearth tracked render pass shall skip a set-pipeline, set-bind-group, set-vertex-buffer or set-index-buffer call whose arguments equal the currently bound state and forward every other call to the GPU pass.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/draw_state.rs:168`, `crates/bevy_render/src/render_phase/draw_state.rs:188`, `crates/bevy_render/src/render_phase/draw_state.rs:226`, `crates/bevy_render/src/render_phase/draw_state.rs:256`.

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

The Hearth tracked render pass shall issue direct and indexed draw calls with the given vertex, index, base vertex and instance ranges against the bound state.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/draw_state.rs:275`, `crates/bevy_render/src/render_phase/draw_state.rs:398`.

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

Where GPU preprocessing is available, the Hearth tracked render pass shall forward indirect, indexed indirect, multi-draw indirect and multi-draw indexed indirect calls to the GPU pass unchanged with their indirect buffer, offset and count.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/draw_state.rs:426`, `crates/bevy_render/src/render_phase/draw_state.rs:451`, `crates/bevy_render/src/render_phase/draw_state.rs:479`, `crates/bevy_render/src/render_phase/draw_state.rs:563`, `crates/bevy_pbr/src/render/mesh.rs:4793`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:1583`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`.

#### Scenario: Acceptance

- **GIVEN** a native device with GPU preprocessing, an indirect buffer and a multi_draw_indirect call at offset 0 with count 3
- **WHEN** the call runs
- **THEN** the GPU pass receives one multi-draw indirect call with that buffer, offset 0 and count 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-096 fails

### Requirement: HRN-097 Mesh shader draws

Where the device reports mesh shader support, the Hearth tracked render pass shall issue direct, indirect and multi-draw indirect mesh-task draws with the given group counts, indirect buffer, offset and count.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/draw_state.rs:288`, `crates/bevy_render/src/render_phase/draw_state.rs:314`, `crates/bevy_render/src/render_phase/draw_state.rs:337`, `examples/shader_advanced/mesh_shader_intro.rs:67`.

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

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/draw_state.rs:633`, `crates/bevy_render/src/render_phase/draw_state.rs:642`, `crates/bevy_render/src/render_phase/draw_state.rs:651`, `crates/bevy_render/src/render_phase/draw_state.rs:660`, `crates/bevy_render/src/render_phase/draw_state.rs:686`, `crates/bevy_render/src/render_phase/draw_state.rs:700`, `crates/bevy_render/src/render_phase/draw_state.rs:753`.

Bridge ops: `gl_viewport`; bridge gaps: `gl_scissor`, `gl_stencil_func`, `gl_blend_color`.

#### Scenario: Acceptance

- **GIVEN** a camera with a viewport at physical position 10, 20, physical size 100 by 50 and the default depth range 0 to 1
- **WHEN** set_camera_viewport runs
- **THEN** the GPU viewport is x 10, y 20, width 100, height 50, min depth 0 and max depth 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-098 fails

### Requirement: HRN-099 Sorted render phases

When the sort phase system runs, the Hearth renderer shall recalculate the sort keys of the sorted phase of each extracted view and order its items with the sort of the phase item type, which by default is an unstable sort by ascending sort key.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/mod.rs:2284`, `crates/bevy_render/src/render_phase/mod.rs:1959`, `crates/bevy_render/src/render_phase/mod.rs:2217`.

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

The Hearth renderer shall group binned phase items by batch set key and bin key, sort the bins by key each frame and draw the batchable entities of each bin as one instanced batch, splitting a bin only where its dynamic uniform offset changes.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/mod.rs:1063`, `crates/bevy_render/src/batching/mod.rs:199`, `crates/bevy_render/src/render_phase/mod.rs:1191`, `crates/bevy_render/src/batching/no_gpu_preprocessing.rs:137`.

Bridge ops: `gl_draw_elements`, `gl_draw_arrays_instanced`; bridge gaps: `gl_draw_elements_instanced`.

#### Scenario: Acceptance

- **GIVEN** a device without GPU culling, five opaque items of one mesh and material and two of another, all within one dynamic uniform binding
- **WHEN** the phase renders
- **THEN** two draw calls are issued with instance counts 5 and 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-101 fails

### Requirement: HRN-102 Unbatchable binned entities

The Hearth renderer shall draw each unbatchable binned mesh entity with its own single-instance draw after all batchable meshes of the phase and before its non-mesh items.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/mod.rs:1183`, `crates/bevy_render/src/render_phase/mod.rs:1313`, `crates/bevy_render/src/render_phase/mod.rs:2307`, `crates/bevy_render/src/batching/mod.rs:26`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an entity with NoAutomaticBatching and four batchable entities of the same key
- **WHEN** the phase renders
- **THEN** the four draw as one batch and the unbatchable entity then draws alone with one instance

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-102 fails

### Requirement: HRN-103 Multidrawable batch sets

While the GPU preprocessing mode is Culling and the view does not force PreprocessingOnly, the Hearth renderer shall bin batchable meshes as multidrawable and render each multidrawable batch set with one multi-draw indirect call whose maximum draw count is the number of bins in the set.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/mod.rs:2305`, `crates/bevy_render/src/render_phase/mod.rs:1073`, `crates/bevy_render/src/render_phase/mod.rs:1259`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:2572`, `crates/bevy_pbr/src/render/mesh.rs:4780`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`.

#### Scenario: Acceptance

- **GIVEN** a device in Culling mode without MULTI_DRAW_INDIRECT_COUNT and a batch set of three multidrawable bins
- **WHEN** the phase renders
- **THEN** one multi-draw indexed indirect call with count 3 is issued

#### Scenario: Edge case

- **GIVEN** a non-DX12 device with MULTI_DRAW_INDIRECT_COUNT and a batch set of three multidrawable bins
- **WHEN** the phase renders
- **THEN** one multi-draw indexed indirect count call with maximum count 3 is issued that reads its draw count from the batch sets buffer

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-103 fails

### Requirement: HRN-104 Phase plugins and per-view phases

The Hearth renderer shall keep, for each phase item type, one phase per retained view entity of each active camera extracted this frame, inserting a new phase for a newly seen view and removing the phases of views not extracted this frame.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/mod.rs:1027`, `crates/bevy_render/src/render_phase/mod.rs:1697`, `crates/bevy_core_pipeline/src/core_2d/mod.rs:392`, `crates/bevy_core_pipeline/src/core_2d/mod.rs:417`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two active Camera2d cameras, one of which is then despawned
- **WHEN** two frames run
- **THEN** the Transparent2d, Opaque2d and AlphaMask2d phase maps each hold one entry, for the remaining camera

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-104 fails

### Requirement: HRN-105 View range finder

The Hearth renderer shall compute the view distance of a world position as the z coordinate of that position in the view space of the camera.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/rangefinder.rs:10`, `crates/bevy_render/src/render_phase/rangefinder.rs:20`, `crates/bevy_render/src/render_phase/rangefinder.rs:33`.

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

Where GPU preprocessing is unavailable, the Hearth renderer shall write each phase item's instance data to one CPU-built instance buffer and merge into one instanced batch consecutive sorted items with equal pipeline, draw function, dynamic offset and batch compare data, and consecutive entities of a bin with equal dynamic offset.

Source: Bevy v0.20.1 `crates/bevy_render/src/batching/no_gpu_preprocessing.rs:77`, `crates/bevy_render/src/batching/mod.rs:226`, `crates/bevy_render/src/batching/no_gpu_preprocessing.rs:108`, `crates/bevy_render/src/batching/no_gpu_preprocessing.rs:192`, `crates/bevy_pbr/src/render/mesh.rs:250`.

Bridge ops: `gl_buffer_data_arena`, `gl_vertex_attrib_divisor`, `gl_draw_arrays_instanced`.

#### Scenario: Acceptance

- **GIVEN** a WebGL2 device and four sorted items with equal batch data
- **WHEN** batching runs
- **THEN** one batch of 4 instances is drawn

#### Scenario: Edge case

- **GIVEN** a sorted phase item type with automatic batching disabled and four items with equal batch data
- **WHEN** batching runs
- **THEN** four batches of one instance each are drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-106 fails

### Requirement: HRN-107 GPU preprocessing support level

When the renderer initialises, the Hearth renderer shall set the GPU preprocessing support level to None for a device with zero compute workgroup size, an OpenGL backend or a blocked Android driver, to PreprocessingOnly when culling features, storage limits or compute downlevel support are missing or the driver is a Pixel 10 driver, and to Culling otherwise, and cap each requested mode to that level.

Source: Bevy v0.20.1 `crates/bevy_render/src/batching/gpu_preprocessing.rs:1555`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:1563`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:1583`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:130`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a WebGL2 device
- **WHEN** the support level is computed and Culling is requested
- **THEN** the level is None and the capped mode is None

#### Scenario: Edge case

- **GIVEN** a compute-capable device without INDIRECT_FIRST_INSTANCE or IMMEDIATES
- **WHEN** the support level is computed and Culling is requested
- **THEN** the level is PreprocessingOnly and the capped mode is PreprocessingOnly

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-107 fails

### Requirement: HRN-108 GPU preprocessing and indirect parameters

Where GPU preprocessing is available, the Hearth renderer shall write per-instance input uniforms, preprocessing work items and indirect parameter slots for each phase on the CPU and build the indirect draw arguments on the GPU before the phase draws.

Source: Bevy v0.20.1 `crates/bevy_render/src/batching/gpu_preprocessing.rs:2079`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:2840`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:3097`, `crates/bevy_pbr/src/render/gpu_preprocess.rs:790`, `crates/bevy_pbr/src/render/build_indirect_params.wesl:137`, `crates/bevy_pbr/src/render/mesh.rs:250`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`, `compute-dispatch`.

#### Scenario: Acceptance

- **GIVEN** a native device with compute and 3 binned entities of 3 distinct indexed meshes
- **WHEN** the prepare stage and the GPU preprocessing and indirect parameter building passes run
- **THEN** the indexed indirect parameters buffer holds 3 entries whose index counts match the meshes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-108 fails

### Requirement: HRN-109 Instance input buffer correctness

The Hearth renderer shall keep the instance input uniform buffer free-list consistent so that an added element reuses a removed slot and get returns the value last set for each live index.

Source: Bevy v0.20.1 `crates/bevy_render/src/batching/gpu_preprocessing.rs:359`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:372`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:379`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:3187`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an instance input buffer with elements at indices 0, 1 and 2 where 1 is removed
- **WHEN** a new element is added
- **THEN** it takes index 1 and indices 0 and 2 keep their values

#### Scenario: Edge case

- **GIVEN** an element added and then removed
- **WHEN** get is called with its index
- **THEN** get returns no value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-109 fails

### Requirement: HRN-110 Occlusion culling

Where the GPU preprocessing support level is Culling and a view holds the OcclusionCulling component and a depth prepass and lacks NoIndirectDrawing, the Hearth renderer shall draw the meshes visible last frame in an early depth prepass, skip meshes whose bounds are proven hidden by the depth pyramid built from it, and draw the other potentially visible meshes in a late prepass.

Source: Bevy v0.20.1 `crates/bevy_render/src/occlusion_culling/mod.rs:73`, `crates/bevy_core_pipeline/src/prepass/node.rs:107`, `crates/bevy_core_pipeline/src/mip_generation/experimental/depth.rs:703`, `crates/bevy_pbr/src/render/gpu_preprocess.rs:1006`, `crates/bevy_core_pipeline/src/mip_generation/experimental/depth.rs:331`, `crates/bevy_render/src/camera.rs:691`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`, `compute-dispatch`.

#### Scenario: Acceptance

- **GIVEN** a device whose support level is Culling, a view with occlusion culling and a depth prepass, and a mesh fully behind a wall
- **WHEN** two frames render
- **THEN** the hidden mesh issues no draw in the second frame

#### Scenario: Edge case

- **GIVEN** a WebGL2 device, whose support level is None, and a view with OcclusionCulling and a depth prepass
- **WHEN** a frame renders
- **THEN** the view is marked NoIndirectDrawing, no late prepass runs and no depth pyramid is built

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-110 fails

### Requirement: HRN-259 Multi-draw indirect count calls

Where the device reports the multi-draw indirect count feature and the render backend is not DirectX 12, the Hearth tracked render pass shall forward multi-draw indirect count, multi-draw indexed indirect count and multi-draw mesh-task indirect count calls to the GPU pass unchanged with their indirect buffer, indirect offset, count buffer, count offset and maximum count.

Source: Bevy v0.20.1 `crates/bevy_render/src/render_phase/draw_state.rs:518`, `crates/bevy_render/src/render_phase/draw_state.rs:604`, `crates/bevy_render/src/render_phase/draw_state.rs:368`, `crates/bevy_render/src/render_phase/mod.rs:1202`, `crates/bevy_render/src/render_phase/mod.rs:1272`, `crates/bevy_pbr/src/render/mesh.rs:4784`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`.

#### Scenario: Acceptance

- **GIVEN** a Vulkan device in Culling mode that reports MULTI_DRAW_INDIRECT_COUNT and a batch set of three multidrawable indexed bins
- **WHEN** the phase renders
- **THEN** one multi-draw indexed indirect count call with maximum count 3 is issued whose count buffer is the batch sets buffer at the offset of that batch set

#### Scenario: Edge case

- **GIVEN** a device in Culling mode without MULTI_DRAW_INDIRECT_COUNT and a batch set of three multidrawable indexed bins
- **WHEN** the phase renders
- **THEN** no count call is issued and one multi-draw indexed indirect call with count 3 is issued

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-259 fails
