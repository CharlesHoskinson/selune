# Hearth render app, device, schedules and error handling

## ADDED Requirements

### Requirement: HRN-001 Render sub-app and render world

When the render plugin is added to an app, the Hearth renderer shall create a render sub-app with its own render world that runs the extract schedule and then the Render schedule once per main-app update.

Source: Bevy v0.20.1 `crates/bevy_render/src/lib.rs:160`, `crates/bevy_render/src/lib.rs:380`.

Bridge ops: `raf_request`, `raf_cancel`.

#### Scenario: Acceptance

- **GIVEN** an app with the render plugin and one system in the Render schedule
- **WHEN** the main app updates three times
- **THEN** the render system runs three times in the render world and never in the main world

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-001 fails

### Requirement: HRN-002 Render schedule system set order

The Hearth renderer shall order the Render schedule system sets as ExtractCommands, PrepareMeshes, CreateViews, Specialize, PrepareViews, Queue, PhaseSort, Prepare, Render, Cleanup and PostCleanup.

Source: Bevy v0.20.1 `crates/bevy_render/src/lib.rs:186`, `crates/bevy_render/src/lib.rs:327`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** one probe system in each Render system set
- **WHEN** the Render schedule runs once
- **THEN** the probes run in the listed set order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-002 fails

### Requirement: HRN-003 Render schedule order list

When a schedule is inserted before or after a named label in the render schedule order, the Hearth renderer shall run the inserted schedule at that position, starting from the default order First then Render.

Source: Bevy v0.20.1 `crates/bevy_render/src/lib.rs:282`, `crates/bevy_render/src/lib.rs:297`, `crates/bevy_render/src/lib.rs:307`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the default render schedule order and a custom schedule inserted after First
- **WHEN** the render app updates
- **THEN** the custom schedule runs after First and before Render

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-003 fails

### Requirement: HRN-004 Insert at an unknown label is refused

If a schedule is inserted before or after a label that is not in the render schedule order, then the Hearth renderer shall stop with an error that names the missing label.

Source: Bevy v0.20.1 `crates/bevy_render/src/lib.rs:297`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the default render schedule order
- **WHEN** a schedule is inserted after a label that is not in the order
- **THEN** the call stops with an error naming that label and the order is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-004 fails

### Requirement: HRN-005 Render startup and GPU resources

When the renderer has created its device, the Hearth renderer shall run the RenderStartup schedule once and initialise every GPU resource registered through init_gpu_resource in the render world.

Source: Bevy v0.20.1 `crates/bevy_render/src/lib.rs:246`, `crates/bevy_render/src/lib.rs:249`, `crates/bevy_render/src/lib.rs:255`.

Bridge ops: `canvas_get_context_webgl2`, `bridge_handshake_v3`.

#### Scenario: Acceptance

- **GIVEN** a GPU resource registered with init_gpu_resource and a RenderStartup probe
- **WHEN** the renderer finishes device creation and the app updates twice
- **THEN** the probe runs once and the resource exists in the render world

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-005 fails

### Requirement: HRN-006 Storage buffer support detection

The Hearth renderer shall report storage buffers as unsupported for a device whose maximum number of storage buffers per shader stage is 0.

Source: Bevy v0.20.1 `crates/bevy_render/src/lib.rs:625`.

Bridge ops: `gl_has_extension_arena`; bridge gaps: `gl_get_parameter`.

#### Scenario: Acceptance

- **GIVEN** device limits with 0 storage buffers per stage and limits with 8
- **WHEN** storage buffer support is queried for each
- **THEN** the first reports unsupported and the second supported

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-006 fails

### Requirement: HRN-007 Renderer initialisation from settings

When the renderer initialises, the Hearth renderer shall select the backend set from the render settings, choosing the WebGL2 backend on the wasm-gc target and every native backend on the native target, and request a device with the configured features and limits.

Source: Bevy v0.20.1 `crates/bevy_render/src/settings.rs:39`, `crates/bevy_render/src/settings.rs:70`, `crates/bevy_render/src/renderer/mod.rs:199`.

Bridge ops: `canvas_get_context_webgl2`, `gl_has_extension_arena`; bridge gaps: `native-gpu-host`.

#### Scenario: Acceptance

- **GIVEN** default render settings on the wasm-gc target
- **WHEN** the renderer initialises
- **THEN** the device is a WebGL2 context and its reported limits equal the WebGL2 downlevel limits

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-007 fails

### Requirement: HRN-008 Manual render creation

Where the app supplies prebuilt render resources, the Hearth renderer shall use the supplied device, queue, adapter and instance instead of creating new ones.

Source: Bevy v0.20.1 `crates/bevy_render/src/settings.rs:167`, `crates/bevy_render/src/settings.rs:222`, `crates/bevy_render/src/settings.rs:231`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`.

#### Scenario: Acceptance

- **GIVEN** render resources built before the app starts
- **WHEN** the render plugin builds with RenderCreation manual
- **THEN** the render world holds the supplied device and no second device is created

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-008 fails

### Requirement: HRN-009 Render graph schedule and render system

When the Render system set runs, the Hearth renderer shall run the RenderGraph schedule, submit the recorded command buffers to the queue and present every window surface that was drawn this frame.

Source: Bevy v0.20.1 `crates/bevy_render/src/renderer/mod.rs:48`, `crates/bevy_render/src/renderer/mod.rs:82`.

Bridge ops: `gl_draw_arrays`, `gl_draw_elements`, `raf_request`.

#### Scenario: Acceptance

- **GIVEN** one window and a camera that draws to it
- **WHEN** one frame renders
- **THEN** the command buffers are submitted once and the window surface is presented once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-009 fails

### Requirement: HRN-010 Render error policy

When the device reports a render error, the Hearth renderer shall call the render error handler with the error, the main world and the render world and apply the returned policy, where Ignore resumes rendering, StopRendering stops further frames and Recover rebuilds the renderer from the given creation settings.

Source: Bevy v0.20.1 `crates/bevy_render/src/error_handler.rs:20`, `crates/bevy_render/src/error_handler.rs:47`, `crates/bevy_render/src/error_handler.rs:94`.

Bridge ops: `gl_get_error`, `gl_is_context_lost`.

#### Scenario: Acceptance

- **GIVEN** an error handler that returns StopRendering and a device that reports a validation error
- **WHEN** the next three frames run
- **THEN** no frame after the error submits commands and the main app keeps updating

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-010 fails

### Requirement: HRN-011 Pipelined rendering on native

Where the target is native and the pipelined rendering plugin is added, the Hearth renderer shall run the render sub-app of frame N on a separate render thread concurrently with the main-app update of frame N+1, exchanging the sub-app through a bounded channel of capacity 1.

Source: Bevy v0.20.1 `crates/bevy_render/src/pipelined_rendering.rs:140`, `crates/bevy_render/src/pipelined_rendering.rs:26`, `crates/bevy_render/src/lib.rs:68`.

Bridge ops: none (host-free); bridge gaps: `native-thread-spawn`, `native-channel`.

#### Scenario: Acceptance

- **GIVEN** a native app with the pipelined rendering plugin and a render system that records its frame number
- **WHEN** two main-app updates run
- **THEN** the render system for frame 1 overlaps the main update of frame 2 and both frames render in order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-011 fails

### Requirement: HRN-012 Pipelined rendering shutdown

When an app with pipelined rendering is dropped, the Hearth renderer shall pump the main-thread executor until the render thread finishes and report a render-app drop failure, suppressing it only for a drop that happens during another unwinding failure.

Source: Bevy v0.20.1 `crates/bevy_render/src/pipelined_rendering.rs:313`, `crates/bevy_render/src/pipelined_rendering.rs:334`, `crates/bevy_render/src/pipelined_rendering.rs:354`.

Bridge ops: none (host-free); bridge gaps: `native-thread-spawn`.

#### Scenario: Acceptance

- **GIVEN** a pipelined app whose render sub-app drop fails
- **WHEN** the app is dropped with no failure in progress
- **THEN** the drop failure propagates and the main-thread executor has been pumped to completion

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-012 fails

### Requirement: HRN-013 Globals uniform

The Hearth renderer shall write a globals uniform each frame holding the elapsed time in seconds wrapped at 3600, the frame delta in seconds and the frame count wrapping at u32 maximum.

Source: Bevy v0.20.1 `crates/bevy_render/src/globals.rs:45`, `crates/bevy_render/src/globals.rs:14`.

Bridge ops: `gl_buffer_sub_data_arena`; bridge gaps: `gl_bind_buffer_base`.

#### Scenario: Acceptance

- **GIVEN** a time resource with elapsed 3601.5 seconds and frame count 7
- **WHEN** the globals buffer prepares
- **THEN** the uniform holds time 1.5, the frame delta and frame count 7

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-013 fails

### Requirement: HRN-014 Render device resource creation

The Hearth render device shall create shader modules, buffers, textures, samplers, bind groups, bind group layouts, pipeline layouts and render and compute pipelines from their descriptors and report its features and limits.

Source: Bevy v0.20.1 `crates/bevy_render/src/renderer/render_device.rs:20`, `crates/bevy_render/src/renderer/render_device.rs:62`, `crates/bevy_render/src/renderer/render_device.rs:218`.

Bridge ops: `gl_create_buffer`, `gl_buffer_data_arena`, `gl_create_texture`, `gl_tex_image_2d_arena`, `gl_create_shader`, `gl_compile_shader`, `gl_create_program`, `gl_link_program`; bridge gaps: `gl_create_sampler`.

#### Scenario: Acceptance

- **GIVEN** a render device
- **WHEN** a buffer of 64 bytes with initial data and a 4 by 4 texture are created
- **THEN** the buffer size is 64, the texture size is 4 by 4 and the device limits match the adapter

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-014 fails

### Requirement: HRN-015 Copy row alignment

The Hearth render device shall round a copy row byte count up to the next multiple of 256, mapping 0 to 0, 1 to 256, 256 to 256 and 257 to 512.

Source: Bevy v0.20.1 `crates/bevy_render/src/renderer/render_device.rs:287`, `crates/bevy_render/src/renderer/render_device.rs:315`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the copy row alignment helper
- **WHEN** it is called with 0, 1, 256 and 257
- **THEN** it returns 0, 256, 256 and 512

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-015 fails

### Requirement: HRN-016 Read-only binding type fallback

Where the device supports fewer storage buffers per shader stage than requested, the Hearth render device shall choose a uniform binding type for read-only buffers instead of a read-only storage binding.

Source: Bevy v0.20.1 `crates/bevy_render/src/renderer/render_device.rs:298`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a device with 0 storage buffers per stage
- **WHEN** the supported read-only binding type for 1 buffer is requested
- **THEN** the result is a uniform binding

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-016 fails

### Requirement: HRN-017 Render context and command recording

The Hearth render context shall record command encoders and tracked render passes for the current view and append the finished command buffers in recording order to the pending list submitted at flush.

Source: Bevy v0.20.1 `crates/bevy_render/src/renderer/render_context.rs:234`, `crates/bevy_render/src/renderer/render_context.rs:42`, `crates/bevy_render/src/renderer/render_context.rs:296`.

Bridge ops: `gl_bind_framebuffer`, `gl_viewport`, `gl_clear`.

#### Scenario: Acceptance

- **GIVEN** a render context with two encoders recorded in order
- **WHEN** the context flushes
- **THEN** the queue receives two command buffers in recording order and the pending list is empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-017 fails

### Requirement: HRN-018 Raw Vulkan initialisation hooks

Where the native host exposes a Vulkan backend, the Hearth renderer shall call each registered instance-creation and device-creation callback once and record the additional Vulkan features they enable.

Source: Bevy v0.20.1 `crates/bevy_render/src/renderer/raw_vulkan_init.rs:12`, `crates/bevy_render/src/renderer/raw_vulkan_init.rs:138`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`.

#### Scenario: Acceptance

- **GIVEN** a native Vulkan host and one device-creation callback that enables a feature
- **WHEN** the renderer initialises
- **THEN** the callback runs once and the feature set reports the feature

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-018 fails

### Requirement: HRN-019 Android driver workaround detection

Where the target is Android, the Hearth renderer shall parse the Adreno model number, the Mali driver version and the PowerVR D-Series driver version from the adapter name and driver strings and return none for these values on other targets.

Source: Bevy v0.20.1 `crates/bevy_render/src/lib.rs:572`, `crates/bevy_render/src/lib.rs:589`, `crates/bevy_render/src/lib.rs:610`.

Bridge ops: none (host-free); bridge gaps: `gl_get_parameter`.

#### Scenario: Acceptance

- **GIVEN** adapter info named "Adreno (TM) 642L" on Android and the same info on Linux
- **WHEN** the Adreno model is read on each
- **THEN** it is 642 on Android and none on Linux

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-019 fails
