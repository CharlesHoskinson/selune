# Hearth render app, device, schedules and error handling

## ADDED Requirements

### Requirement: HRN-001 Render sub-app and render world

When the render plugin is added to an app whose render settings name at least one backend, the Hearth renderer shall create a render sub-app with its own render world that, on each main-app update, runs the extract step and then runs the render schedule order (First then Render), gated on the renderer state being ready.

Source: Bevy v0.20.1 `crates/bevy_render/src/lib.rs:393`, `crates/bevy_render/src/settings.rs:270`, `crates/bevy_extract/src/extract_plugin.rs:83`, `crates/bevy_render/src/lib.rs:461`, `crates/bevy_render/src/lib.rs:464`, `crates/bevy_render/src/lib.rs:514`.

Bridge ops: `raf_request`, `raf_cancel`.

#### Scenario: Acceptance

- **GIVEN** an app with the render plugin, a created device and one system in the Render schedule
- **WHEN** the main app updates three times
- **THEN** the render system runs three times in the render world and never in the main world

#### Scenario: Edge case

- **GIVEN** automatic render settings whose backends field is none
- **WHEN** the render plugin builds
- **THEN** no render sub-app is created

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-001 fails

### Requirement: HRN-002 Render schedule system set order

The Hearth renderer shall weakly chain the Render schedule system sets ExtractCommands, PrepareMeshes, CreateViews, Specialize, PrepareViews, Queue, PhaseSort, Prepare, Render, Cleanup and PostCleanup, and ExtractCommands, PrepareAssets, PrepareMeshes and Prepare, so that a system in a later set runs after each conflicting system in an earlier set.

Source: Bevy v0.20.1 `crates/bevy_render/src/lib.rs:327`, `crates/bevy_render/src/lib.rs:346`, `crates/bevy_render/src/lib.rs:351`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** one probe system in each listed Render system set, each mutating one shared resource
- **WHEN** the Render schedule runs once
- **THEN** the probes run in the listed set order

#### Scenario: Edge case

- **GIVEN** two probe systems in Queue and Prepare that access no common data
- **WHEN** the Render schedule runs once
- **THEN** the two probes are not required to run in set order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-002 fails

### Requirement: HRN-003 Render schedule order list

When a schedule is inserted before or after a named label in the render schedule order, the Hearth renderer shall run the inserted schedule at that position, starting from the default order First then Render.

Source: Bevy v0.20.1 `crates/bevy_render/src/lib.rs:290`, `crates/bevy_render/src/lib.rs:297`, `crates/bevy_render/src/lib.rs:307`, `crates/bevy_render/src/lib.rs:514`.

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

Source: Bevy v0.20.1 `crates/bevy_render/src/lib.rs:302`, `crates/bevy_render/src/lib.rs:312`.

Known Bevy quirk: inserting at an unknown label panics as the method documentation states (a programmer-error assertion, no data path reaches it); kept as Bevy behaviour pending lead confirmation under council ruling Q5-rule, `crates/bevy_render/src/lib.rs:302`.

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

When the renderer state is initializing after a render device is acquired, the Hearth renderer shall run the RenderStartup schedule once, constructing and inserting every GPU resource registered through init_gpu_resource in the render world, and then set the renderer state to ready.

Source: Bevy v0.20.1 `crates/bevy_render/src/error_handler.rs:198`, `crates/bevy_render/src/lib.rs:249`, `crates/bevy_render/src/lib.rs:269`.

Bridge ops: `canvas_get_context_webgl2`, `bridge_handshake_v3`.

#### Scenario: Acceptance

- **GIVEN** a GPU resource registered with init_gpu_resource and a RenderStartup probe
- **WHEN** the renderer finishes device creation and the app updates twice
- **THEN** the probe runs once and the resource exists in the render world

#### Scenario: Edge case

- **GIVEN** a ready renderer whose error handler returned Recover and whose new render resources are ready
- **WHEN** the next extract step runs and then the one after it
- **THEN** RenderStartup runs again once and the GPU resource is rebuilt for the new device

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

#### Scenario: Edge case

- **GIVEN** the WebGL2 downlevel limits, whose maximum number of storage buffers per shader stage is 0
- **WHEN** storage buffer support is queried
- **THEN** storage buffers are reported unsupported

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-006 fails

### Requirement: HRN-007 Renderer initialisation from settings

When the renderer initialises from automatic render settings, the Hearth renderer shall request a device whose features start as the adapter features, without mappable primary buffers on a discrete GPU, under the Functionality priority and as none under the WebGPU or WebGL2 priority, and whose limits start as the adapter limits under the Functionality priority and as the configured limits otherwise, then remove the disabled features, add the configured features and cap the limits by any constrained limits.

Source: Bevy v0.20.1 `crates/bevy_render/src/renderer/mod.rs:320`, `crates/bevy_render/src/renderer/mod.rs:322`, `crates/bevy_render/src/renderer/mod.rs:329`, `crates/bevy_render/src/renderer/mod.rs:337`, `crates/bevy_render/src/renderer/mod.rs:340`, `crates/bevy_render/src/renderer/mod.rs:349`, `crates/bevy_render/src/renderer/mod.rs:364`.

Bridge ops: `canvas_get_context_webgl2`, `gl_has_extension_arena`; bridge gaps: `native-gpu-host`.

#### Scenario: Acceptance

- **GIVEN** render settings with the Functionality priority, configured features TEXTURE_ADAPTER_SPECIFIC_FORMAT_FEATURES and a discrete adapter that supports MAPPABLE_PRIMARY_BUFFERS
- **WHEN** the renderer initialises
- **THEN** the device limits equal the adapter limits and the device features equal the adapter features without MAPPABLE_PRIMARY_BUFFERS plus TEXTURE_ADAPTER_SPECIFIC_FORMAT_FEATURES

#### Scenario: Edge case

- **GIVEN** render settings with the WebGL2 priority, limits set to the WebGL2 downlevel limits and no disabled features
- **WHEN** the renderer initialises
- **THEN** the device limits equal the WebGL2 downlevel limits and the device features equal the configured features

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-007 fails

### Requirement: HRN-008 Manual render creation

Where the app supplies prebuilt render resources, the Hearth renderer shall use the supplied device, queue, adapter and instance instead of creating new ones.

Source: Bevy v0.20.1 `crates/bevy_render/src/settings.rs:266`, `crates/bevy_render/src/settings.rs:184`, `crates/bevy_render/src/lib.rs:493`.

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

When the Render system set runs, the Hearth renderer shall run the RenderGraph schedule, then submit one command buffer holding the screenshot and GPU readback copy commands, then present each window that a camera view targeting it needs presented or that still needs its initial present.

Source: Bevy v0.20.1 `crates/bevy_render/src/renderer/mod.rs:94`, `crates/bevy_render/src/renderer/mod.rs:106`, `crates/bevy_render/src/renderer/mod.rs:122`.

Bridge ops: `gl_draw_arrays`, `gl_draw_elements`, `raf_request`.

#### Scenario: Acceptance

- **GIVEN** one window and a camera that draws to it
- **WHEN** one frame renders
- **THEN** the RenderGraph schedule runs once and the window surface is presented once

#### Scenario: Edge case

- **GIVEN** one window that no camera targets
- **WHEN** two frames render
- **THEN** the window is presented on the first frame only, for its initial present

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-009 fails

### Requirement: HRN-010 Render error policy

When the device reports a lost device or an uncaptured error, the Hearth renderer shall call the render error handler with the error, the main world and the render world and apply the returned policy, where Ignore resumes rendering, StopRendering skips rendering and calls the handler again next frame, and Recover recreates the render resources from the given creation settings.

Source: Bevy v0.20.1 `crates/bevy_render/src/error_handler.rs:150`, `crates/bevy_render/src/error_handler.rs:189`, `crates/bevy_render/src/error_handler.rs:52`, `crates/bevy_render/src/error_handler.rs:78`.

Bridge ops: `gl_get_error`, `gl_is_context_lost`.

#### Scenario: Acceptance

- **GIVEN** an error handler that returns StopRendering and a device that reports a validation error
- **WHEN** the next three frames run
- **THEN** no frame after the error runs the render schedule, the handler is called on each of those frames and the main app keeps updating

#### Scenario: Edge case

- **GIVEN** the default render error handler and a device that reports a validation error
- **WHEN** the next frame runs
- **THEN** the handler writes an error app exit message and rendering stops

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-010 fails

### Requirement: HRN-011 Pipelined rendering on native

Where the target is native and the pipelined rendering plugin is added after the render plugin, the Hearth renderer shall run the render sub-app of frame N on a separate render thread concurrently with the main-app update of frame N+1, exchanging the sub-app through a bounded channel of capacity 1.

Source: Bevy v0.20.1 `crates/bevy_render/src/lib.rs:68`, `crates/bevy_render/src/pipelined_rendering.rs:143`, `crates/bevy_render/src/pipelined_rendering.rs:156`, `crates/bevy_render/src/pipelined_rendering.rs:162`, `crates/bevy_render/src/pipelined_rendering.rs:181`, `crates/bevy_render/src/pipelined_rendering.rs:219`.

Bridge ops: none (host-free); bridge gaps: `native-thread-spawn`, `native-channel`.

#### Scenario: Acceptance

- **GIVEN** a native app with the pipelined rendering plugin and a render system that records its frame number
- **WHEN** two main-app updates run
- **THEN** the render system for frame 1 overlaps the main update of frame 2 and both frames render in order

#### Scenario: Edge case

- **GIVEN** a native pipelined app whose render thread has panicked
- **WHEN** the main app runs its next extract step
- **THEN** the main app writes an error app exit message

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-011 fails

### Requirement: HRN-012 Pipelined rendering shutdown

When an app drops its pipelined render channels while the render sub-app is on the render thread, the Hearth renderer shall pump the main-thread executor until the render sub-app is received back and dropped on the main thread, and propagate a render-app drop failure, suppressing it only for a drop that happens during another unwinding failure.

Source: Bevy v0.20.1 `crates/bevy_render/src/pipelined_rendering.rs:67`, `crates/bevy_render/src/pipelined_rendering.rs:75`, `crates/bevy_render/src/pipelined_rendering.rs:86`.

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

The Hearth renderer shall write the globals uniform in the PrepareResources set of each Render schedule run with the extracted elapsed time in seconds wrapped at the time wrap period (3600 seconds by default), the frame delta in seconds and the extracted frame count, which wraps at u32 maximum.

Source: Bevy v0.20.1 `crates/bevy_render/src/globals.rs:26`, `crates/bevy_render/src/globals.rs:65`, `crates/bevy_diagnostic/src/frame_count.rs:38`.

Bridge ops: `gl_buffer_sub_data_arena`; bridge gaps: `gl_bind_buffer_base`.

#### Scenario: Acceptance

- **GIVEN** a time resource with the default wrap period, elapsed 3601.5 seconds and frame count 7
- **WHEN** the globals buffer prepares
- **THEN** the uniform holds time 1.5, the frame delta and frame count 7

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-013 fails

### Requirement: HRN-014 Render device resource creation

The Hearth render device shall create shader modules, buffers, textures, samplers, bind groups, bind group layouts, pipeline layouts and render and compute pipelines from their descriptors and report its features and limits.

Source: Bevy v0.20.1 `crates/bevy_render/src/renderer/render_device.rs:41`, `crates/bevy_render/src/renderer/render_device.rs:49`, `crates/bevy_render/src/renderer/render_device.rs:62`, `crates/bevy_render/src/renderer/render_device.rs:218`, `crates/bevy_render/src/renderer/render_device.rs:224`, `crates/bevy_render/src/renderer/render_device.rs:249`, `crates/bevy_render/src/renderer/render_device.rs:257`.

Bridge ops: `gl_create_buffer`, `gl_buffer_data_arena`, `gl_create_texture`, `gl_tex_image_2d_arena`, `gl_create_shader`, `gl_compile_shader`, `gl_create_program`, `gl_link_program`; bridge gaps: `gl_create_sampler`.

#### Scenario: Acceptance

- **GIVEN** a render device
- **WHEN** a buffer of 64 bytes with initial data and a 4 by 4 texture are created
- **THEN** the buffer size is 64, the texture size is 4 by 4 and the device limits equal the limits the device was requested with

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

The Hearth render context shall keep at most one open command encoder per render system, closing it into the system's command list before each added command buffer, append that list to the pending command buffers in recording order at the deferred apply of that system, and on flush submit the finished pending buffers in that order, with no submit for an empty pending list.

Source: Bevy v0.20.1 `crates/bevy_render/src/renderer/render_context.rs:259`, `crates/bevy_render/src/renderer/render_context.rs:283`, `crates/bevy_render/src/renderer/render_context.rs:158`, `crates/bevy_render/src/renderer/render_context.rs:205`, `crates/bevy_render/src/renderer/render_context.rs:74`, `crates/bevy_render/src/renderer/render_context.rs:303`.

Bridge ops: `gl_bind_framebuffer`, `gl_viewport`, `gl_clear`.

#### Scenario: Acceptance

- **GIVEN** a render system that records into its command encoder and then adds one finished command buffer
- **WHEN** the system applies its deferred state and the commands flush
- **THEN** the queue receives the encoder buffer then the added buffer and the pending list is empty

#### Scenario: Edge case

- **GIVEN** an empty pending command buffer list
- **WHEN** the commands flush
- **THEN** no submit reaches the queue

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-017 fails

### Requirement: HRN-018 Raw Vulkan initialisation hooks

Where the raw Vulkan init feature is enabled and the render backend is native Vulkan, the Hearth renderer shall run every registered instance-creation callback during Vulkan instance creation and, for a Vulkan adapter, every registered device-creation callback during device creation, and store the additional Vulkan features they insert in the render world.

Source: Bevy v0.20.1 `crates/bevy_render/Cargo.toml:26`, `crates/bevy_render/src/renderer/mod.rs:234`, `crates/bevy_render/src/renderer/raw_vulkan_init.rs:90`, `crates/bevy_render/src/renderer/raw_vulkan_init.rs:96`, `crates/bevy_render/src/renderer/raw_vulkan_init.rs:109`, `crates/bevy_render/src/renderer/raw_vulkan_init.rs:117`, `crates/bevy_render/src/settings.rs:205`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`.

#### Scenario: Acceptance

- **GIVEN** the raw Vulkan init feature, a Vulkan adapter and one device-creation callback that inserts a feature
- **WHEN** the renderer initialises
- **THEN** the callback runs once and the additional Vulkan features report the feature

#### Scenario: Edge case

- **GIVEN** the raw Vulkan init feature, a host where raw Vulkan instance creation fails so a non-Vulkan adapter is chosen, and one device-creation callback
- **WHEN** the renderer initialises
- **THEN** the instance is created normally, the device is requested normally and the callback does not run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-018 fails

### Requirement: HRN-019 Android driver workaround detection

Where the target is Android, the Hearth renderer shall parse the Adreno model number from the leading digits after the adapter name prefix Adreno (TM), the Mali driver version between v1.r and the next p in the driver string of an adapter whose name contains Mali, and the driver version after the at sign for the PowerVR D-Series DXT-48-1536 MC1 adapter, and return none for all three on other targets.

Source: Bevy v0.20.1 `crates/bevy_render/src/lib.rs:572`, `crates/bevy_render/src/lib.rs:589`, `crates/bevy_render/src/lib.rs:610`.

Bridge ops: none (host-free); bridge gaps: `gl_get_parameter`.

#### Scenario: Acceptance

- **GIVEN** adapter info named "Adreno (TM) 642L" on Android and the same info on Linux
- **WHEN** the Adreno model is read on each
- **THEN** it is 642 on Android and none on Linux

#### Scenario: Edge case

- **GIVEN** a Mali adapter on Android whose driver string contains "v1.r38p1"
- **WHEN** the Mali driver version is read
- **THEN** it is 38

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-019 fails

### Requirement: HRN-248 Render sub-app in frame on wasm-gc

Where the target is wasm-gc, the Hearth renderer shall run the render sub-app extract step and update on the main thread right after the main-app update of the same frame, with no render thread, so that each frame renders the same output as the same frame rendered on native.

Source: Bevy v0.20.1 `crates/bevy_render/src/lib.rs:68`, `crates/bevy_internal/src/default_plugins.rs:56`, `crates/bevy_app/src/sub_app.rs:581`, `crates/bevy_app/src/sub_app.rs:586`, `crates/bevy_app/src/sub_app.rs:587`.

Bridge ops: `raf_request`, `raf_cancel`.

#### Scenario: Acceptance

- **GIVEN** a wasm-gc app with the render plugin, a main system that writes the frame number to a synced component and a render system that records the extracted value
- **WHEN** the app updates three times
- **THEN** the render system records 1, 2 and 3, each in the same update as the matching main-app update and after it

#### Scenario: Edge case

- **GIVEN** a wasm-gc app to which the pipelined rendering plugin cannot be added
- **WHEN** the app updates once
- **THEN** no render thread exists and the render sub-app is updated by the main-app update loop

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-248 fails

### Requirement: HRN-249 Globals uniform padding on WebGL2

Where the render backend is WebGL2, the Hearth renderer shall append a 4-byte padding field after the frame count in the globals uniform so that the uniform is 16 bytes long.

Source: Bevy v0.20.1 `crates/bevy_render/src/globals.rs:54`, `crates/bevy_render/src/globals.rs:55`.

Bridge ops: `gl_buffer_sub_data_arena`; bridge gaps: `gl_bind_buffer_base`.

#### Scenario: Acceptance

- **GIVEN** the WebGL2 render backend
- **WHEN** the globals buffer prepares
- **THEN** the uniform data written is 16 bytes with time, frame delta and frame count in its first 12 bytes

#### Scenario: Edge case

- **GIVEN** a native render backend
- **WHEN** the globals buffer prepares
- **THEN** the uniform holds no padding field after the frame count

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-249 fails

### Requirement: HRN-250 Asynchronous renderer creation on wasm-gc

Where the target is wasm-gc, the Hearth renderer shall create the automatic render resources in a detached local task and report the render plugin not ready until that task has stored them.

Source: Bevy v0.20.1 `crates/bevy_render/src/settings.rs:288`, `crates/bevy_render/src/settings.rs:294`, `crates/bevy_render/src/lib.rs:478`, `crates/bevy_render/src/lib.rs:493`.

Bridge ops: `canvas_get_context_webgl2`, `bridge_handshake_v3`.

#### Scenario: Acceptance

- **GIVEN** a wasm-gc app with automatic render settings whose adapter request has not resolved
- **WHEN** the app checks whether its plugins are ready
- **THEN** the render plugin reports not ready, and after the request resolves it reports ready and its finish step inserts the device

#### Scenario: Edge case

- **GIVEN** manual render settings with prebuilt render resources
- **WHEN** the app checks whether its plugins are ready
- **THEN** the render plugin reports ready at once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-250 fails

### Requirement: HRN-251 Default render settings by backend

Where the render backend is WebGL2, the Hearth renderer shall default the render settings to the GL backend and the WebGL2 downlevel limits, and otherwise to all backends and the default limits, with the Functionality priority, the high-performance power preference and the configured feature TEXTURE_ADAPTER_SPECIFIC_FORMAT_FEATURES.

Source: Bevy v0.20.1 `crates/bevy_render/src/settings.rs:72`, `crates/bevy_render/src/settings.rs:89`, `crates/bevy_render/src/settings.rs:91`, `crates/bevy_render/src/settings.rs:151`.

Bridge ops: `canvas_get_context_webgl2`; bridge gaps: `native-gpu-host`.

#### Scenario: Acceptance

- **GIVEN** a wasm-gc build on the WebGL2 backend and no settings environment overrides
- **WHEN** default render settings are created
- **THEN** the backends are GL, the limits equal the WebGL2 downlevel limits and the priority is Functionality

#### Scenario: Edge case

- **GIVEN** a native build whose only settings environment override sets the priority to WebGL2
- **WHEN** default render settings are created
- **THEN** the backends are all backends and the limits equal the WebGL2 downlevel limits

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-251 fails
