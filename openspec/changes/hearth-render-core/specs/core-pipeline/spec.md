# Hearth core 2D and 3D pipelines and post passes

## ADDED Requirements

### Requirement: HRN-185 Camera driver

When the root render graph runs, the Hearth core pipeline shall run the render schedule of every auxiliary view and then of every sorted camera in camera order, submit the pending command buffers and clear every window that no camera drew this frame.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/schedule.rs:136`, `crates/bevy_core_pipeline/src/schedule.rs:126`.

Bridge ops: `gl_clear`, `gl_clear_color`.

#### Scenario: Acceptance

- **GIVEN** two cameras with orders 1 and 0 and a second window with no camera
- **WHEN** one frame renders
- **THEN** the order-0 camera schedule runs first and the uncovered window is cleared

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-185 fails

### Requirement: HRN-186 Core 2D schedule and phases

The Hearth core pipeline shall render each Camera2d view through the Core2d schedule with an opaque phase, an alpha-mask phase and a sorted transparent phase in that order, using a Depth32Float depth texture.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/schedule.rs:77`, `crates/bevy_core_pipeline/src/core_2d/mod.rs:46`, `crates/bevy_core_pipeline/src/core_2d/mod.rs:95`, `crates/bevy_core_pipeline/src/core_2d/mod.rs:310`.

Bridge ops: `gl_enable`, `gl_depth_func`, `gl_depth_mask`, `gl_blend_func`; bridge gaps: `gl_clear_depth`.

#### Scenario: Acceptance

- **GIVEN** a Camera2d with one opaque, one masked and one transparent sprite mesh
- **WHEN** one frame renders
- **THEN** the three phases draw in order opaque, alpha mask, transparent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-186 fails

### Requirement: HRN-187 Core 3D schedule and phases

The Hearth core pipeline shall render each Camera3d view through the Core3d schedule with prepass, opaque, alpha-mask and transparent phases in that order, sorting transparent items back to front by view distance plus depth bias and drawing always-on-top items last.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/schedule.rs:38`, `crates/bevy_core_pipeline/src/core_3d/mod.rs:173`, `crates/bevy_core_pipeline/src/core_3d/mod.rs:382`, `crates/bevy_core_pipeline/src/core_3d/mod.rs:490`.

Bridge ops: `gl_enable`, `gl_depth_func`, `gl_blend_func`, `gl_draw_elements`.

#### Scenario: Acceptance

- **GIVEN** a Camera3d with transparent meshes at distances 2 and 5
- **WHEN** one frame renders
- **THEN** the mesh at distance 5 draws before the mesh at distance 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-187 fails

### Requirement: HRN-188 Depth prepass texture support

Where the target is wasm-gc on WebGL2, the Hearth core pipeline shall report depth prepass textures as unsupported and render the depth prepass without exposing its texture to shaders.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/core_3d/mod.rs:18`, `crates/bevy_core_pipeline/src/core_3d/mod.rs:31`.

Bridge ops: none (host-free); bridge gaps: `gl_tex_image_2d_depth`.

#### Scenario: Acceptance

- **GIVEN** a WebGL2 device and a Camera3d with DepthPrepass
- **WHEN** one frame renders
- **THEN** the depth prepass runs and the prepass depth texture binding uses the fallback texture

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-188 fails

### Requirement: HRN-189 MSAA disabled for deferred views

If a camera holds both DeferredPrepass and an MSAA setting other than Off, then the Hearth core pipeline shall set its MSAA to Off and log a warning.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/core_3d/mod.rs:755`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a camera with DeferredPrepass and Msaa Sample4
- **WHEN** check_msaa runs
- **THEN** its Msaa is Off and one warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-189 fails

### Requirement: HRN-190 Prepass textures

Where a camera holds DepthPrepass, NormalPrepass, MotionVectorPrepass or DeferredPrepass, the Hearth core pipeline shall render the matching prepass and provide the depth, Rgb10a2Unorm normal, Rg16Float motion vector and Rgba32Uint deferred textures to later passes.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/prepass/mod.rs:59`, `crates/bevy_core_pipeline/src/prepass/mod.rs:65`, `crates/bevy_core_pipeline/src/prepass/mod.rs:126`, `crates/bevy_core_pipeline/src/prepass/node.rs:44`.

Bridge ops: `gl_create_framebuffer`, `gl_framebuffer_texture_2d`; bridge gaps: `gl_draw_buffers`.

#### Scenario: Acceptance

- **GIVEN** a Camera3d with NormalPrepass
- **WHEN** one frame renders
- **THEN** the view prepass textures hold a normal texture of format Rgb10a2Unorm

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-190 fails

### Requirement: HRN-191 Double-buffered prepass history

Where a camera holds DepthPrepassDoubleBuffer or DeferredPrepassDoubleBuffer, the Hearth core pipeline shall keep the previous frame depth or deferred texture available as the previous view alongside the current one.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/prepass/mod.rs:91`, `crates/bevy_core_pipeline/src/prepass/mod.rs:97`, `crates/bevy_core_pipeline/src/prepass/mod.rs:153`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a camera with DepthPrepassDoubleBuffer
- **WHEN** two frames render
- **THEN** the second frame reads the first frame depth through previous_depth_only_view

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-191 fails

### Requirement: HRN-192 Background motion vectors

Where a camera holds MotionVectorPrepass and not NoBackgroundMotionVectors, the Hearth core pipeline shall write motion vectors for background pixels from the current and previous view matrices.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/prepass/background_motion_vectors.rs:57`, `crates/bevy_core_pipeline/src/prepass/background_motion_vectors.rs:86`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a rotating camera with MotionVectorPrepass and an empty scene
- **WHEN** one frame renders after a rotation
- **THEN** background motion vectors are non-zero

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-192 fails

### Requirement: HRN-193 Deferred prepass and lighting id

Where a camera holds DeferredPrepass, the Hearth core pipeline shall render opaque and alpha-mask deferred phases into the Rgba32Uint deferred texture and copy the R8Uint lighting pass id into a Depth16Unorm texture.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/deferred/mod.rs:17`, `crates/bevy_core_pipeline/src/deferred/mod.rs:27`, `crates/bevy_core_pipeline/src/deferred/copy_lighting_id.rs:23`.

Bridge ops: none (host-free); bridge gaps: `gl_draw_buffers`, `integer-render-targets`.

#### Scenario: Acceptance

- **GIVEN** a Camera3d with DeferredPrepass
- **WHEN** one frame renders
- **THEN** the deferred texture is Rgba32Uint and the lighting id depth texture is Depth16Unorm

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-193 fails

### Requirement: HRN-194 Tonemapping pass

The Hearth core pipeline shall apply the view tonemapping method, deband dithering and colour grading in a tonemapping pass for each view whose tonemapping is enabled, binding the lookup table of each method that needs one.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/tonemapping/mod.rs:44`, `crates/bevy_core_pipeline/src/tonemapping/mod.rs:173`, `crates/bevy_core_pipeline/src/tonemapping/node.rs:26`, `crates/bevy_core_pipeline/src/tonemapping/mod.rs:359`.

Bridge ops: `gl_draw_arrays`; bridge gaps: `gl_tex_image_3d`.

#### Scenario: Acceptance

- **GIVEN** an HDR camera with TonyMcMapface
- **WHEN** one frame renders
- **THEN** the tonemapping pass runs once with the TonyMcMapface lookup table bound

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-194 fails

### Requirement: HRN-195 Tonemapping None warning

If a camera has Tonemapping None together with enabled deband dithering or a non-default colour grading, then the Hearth core pipeline shall log a warning naming the camera.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/tonemapping/mod.rs:111`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a camera with Tonemapping None and DebandDither Enabled
- **WHEN** the check runs
- **THEN** one warning names the camera

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-195 fails

### Requirement: HRN-196 Upscaling to the output target

The Hearth core pipeline shall write each camera main texture to its output target in an upscaling pass, replacing the target for the bottom camera of a stack and alpha-blending each camera above it.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/upscaling/mod.rs:16`, `crates/bevy_core_pipeline/src/upscaling/node.rs:17`, `crates/bevy_render/src/camera.rs:730`.

Bridge ops: `gl_blend_func`, `gl_draw_arrays`, `gl_blit_framebuffer`.

#### Scenario: Acceptance

- **GIVEN** two stacked cameras on one window
- **WHEN** one frame renders
- **THEN** the bottom camera replaces the window contents and the top camera blends over it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-196 fails

### Requirement: HRN-197 Blit pipeline

The Hearth core pipeline shall provide a blit pipeline that copies a source texture view to a target of a given format with an optional blend state, specialized per format, blend state and sample count.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/blit/mod.rs:18`, `crates/bevy_core_pipeline/src/blit/mod.rs:36`, `crates/bevy_core_pipeline/src/blit/mod.rs:86`.

Bridge ops: `gl_draw_arrays`, `gl_blit_framebuffer`.

#### Scenario: Acceptance

- **GIVEN** a blit key with format Rgba8UnormSrgb and no blend
- **WHEN** the pipeline is specialized twice for that key
- **THEN** one pipeline id is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-197 fails

### Requirement: HRN-198 Fullscreen vertex shader

The Hearth core pipeline shall provide a fullscreen vertex shader that covers the target with one triangle of 3 vertices and no vertex buffer.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/fullscreen_vertex_shader/mod.rs:8`, `crates/bevy_core_pipeline/src/fullscreen_vertex_shader/mod.rs:37`.

Bridge ops: `gl_draw_arrays`.

#### Scenario: Acceptance

- **GIVEN** a pipeline using the fullscreen vertex state
- **WHEN** it draws
- **THEN** one draw of 3 vertices covers every pixel

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-198 fails

### Requirement: HRN-199 Fullscreen materials

Where a camera holds a component that implements FullscreenMaterial, the Hearth core pipeline shall run that material fragment shader as a post-process pass over the view main texture at the schedule position the material names.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/fullscreen_material.rs:49`, `crates/bevy_core_pipeline/src/fullscreen_material.rs:80`, `crates/bevy_core_pipeline/src/fullscreen_material.rs:293`.

Bridge ops: `gl_draw_arrays`, `gl_uniform_f32v_arena`.

#### Scenario: Acceptance

- **GIVEN** a camera with a fullscreen material that inverts colours
- **WHEN** one frame renders
- **THEN** the output is the inverted scene

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-199 fails

### Requirement: HRN-200 Skybox

Where a Camera3d holds a Skybox, the Hearth core pipeline shall draw the skybox cubemap behind all opaque geometry, scaling its brightness by the view exposure and applying the inverse of its rotation.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/skybox/mod.rs:34`, `crates/bevy_core_pipeline/src/skybox/mod.rs:68`, `crates/bevy_core_pipeline/src/skybox/mod.rs:96`.

Bridge ops: none (host-free); bridge gaps: `gl_tex_image_cube`.

#### Scenario: Acceptance

- **GIVEN** a Camera3d with a skybox of brightness 1000 and an empty scene
- **WHEN** one frame renders
- **THEN** every pixel shows the cubemap sample scaled by the brightness

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-200 fails

### Requirement: HRN-201 Order-independent transparency support

When the order-independent transparency plugin builds, the Hearth core pipeline shall load it only for a device with fragment-writable storage and at least 3 storage buffers per shader stage and otherwise log that it was not loaded.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/oit/resolve/mod.rs:35`, `crates/bevy_core_pipeline/src/oit/resolve/mod.rs:69`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a WebGL2 device
- **WHEN** the plugin builds
- **THEN** it reports unsupported and logs one warning

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-201 fails

### Requirement: HRN-202 Order-independent transparency

Where order-independent transparency is supported and a camera holds its settings, the Hearth core pipeline shall store up to sorted_fragment_max_count fragments per pixel (default 8, average 4) and resolve them in depth order in a resolve pass.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/oit/mod.rs:44`, `crates/bevy_core_pipeline/src/oit/mod.rs:58`, `crates/bevy_core_pipeline/src/oit/resolve/mod.rs:38`, `crates/bevy_core_pipeline/src/oit/resolve/node.rs:15`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`, `storage-buffers`.

#### Scenario: Acceptance

- **GIVEN** a native device and three overlapping transparent quads
- **WHEN** one frame renders with OIT
- **THEN** the resolved colour equals the depth-sorted blend of the three quads

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-202 fails

### Requirement: HRN-203 Mip generation

The Hearth core pipeline shall generate the mip chain of each queued texture by downsampling each level from the level above it, for texture formats that the downsample pipeline supports.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/mip_generation/mod.rs:90`, `crates/bevy_core_pipeline/src/mip_generation/mod.rs:234`, `crates/bevy_core_pipeline/src/mip_generation/mod.rs:414`, `crates/bevy_core_pipeline/src/mip_generation/mod.rs:843`.

Bridge ops: none (host-free); bridge gaps: `gl_generate_mipmap`, `compute-dispatch`.

#### Scenario: Acceptance

- **GIVEN** an 8 by 8 texture queued for mip generation
- **WHEN** the generation runs
- **THEN** levels of 4, 2 and 1 texels exist and each is the box filter of the level above

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-203 fails

### Requirement: HRN-204 Depth pyramid

Where occlusion culling is enabled for a view, the Hearth core pipeline shall build a depth pyramid of up to 12 mips with early and late downsample passes, keeping for each texel the farthest depth of its 2 by 2 source texels.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/mip_generation/experimental/depth.rs:50`, `crates/bevy_core_pipeline/src/mip_generation/experimental/depth.rs:64`, `crates/bevy_core_pipeline/src/mip_generation/experimental/depth.rs:543`.

Bridge ops: none (host-free); bridge gaps: `compute-dispatch`, `native-gpu-host`.

#### Scenario: Acceptance

- **GIVEN** a 4 by 4 depth texture
- **WHEN** the pyramid builds
- **THEN** mip 1 holds the farthest of each 2 by 2 block

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-204 fails
