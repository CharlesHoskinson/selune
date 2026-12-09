# Hearth core 2D and 3D pipelines and post passes

## ADDED Requirements

### Requirement: HRN-185 Camera driver

When the root render graph runs, the Hearth core pipeline shall run the render schedule of every auxiliary view and then of every camera in sorted camera order, skipping a camera whose target window is missing or has zero size, then submit the pending command buffers and clear with the global clear colour every window that no camera rendered to this frame.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/schedule.rs:136`, `crates/bevy_core_pipeline/src/schedule.rs:270`, `crates/bevy_core_pipeline/src/schedule.rs:286`, `crates/bevy_core_pipeline/src/lib.rs:67`.

Bridge ops: `gl_clear`, `gl_clear_color`.

#### Scenario: Acceptance

- **GIVEN** two cameras with orders 1 and 0 and a second window with no camera
- **WHEN** one frame renders
- **THEN** the order-0 camera schedule runs first and the uncovered window is cleared to the ClearColor resource

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-185 fails

### Requirement: HRN-186 Core 2D schedule and phases

The Hearth core pipeline shall render each Camera2d view through the Core2d schedule with an opaque phase, an alpha-mask phase and a sorted transparent phase in that order, using a Depth32Float depth texture.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/core_2d/mod.rs:84`, `crates/bevy_core_pipeline/src/core_2d/main_opaque_pass_2d_node.rs:62`, `crates/bevy_core_pipeline/src/core_2d/mod.rs:423`, `crates/bevy_core_pipeline/src/core_2d/mod.rs:453`.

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

The Hearth core pipeline shall render each Camera3d view through the Core3d schedule with its prepass and deferred prepass, then a main pass drawing the opaque and then alpha-mask phases, then a transparent phase sorted ascending by view-space z of the mesh centre plus depth bias so farther items draw first, giving always-on-top items a sort distance of negative infinity.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/core_3d/mod.rs:149`, `crates/bevy_core_pipeline/src/core_3d/main_opaque_pass_3d_node.rs:83`, `crates/bevy_core_pipeline/src/core_3d/mod.rs:431`, `crates/bevy_core_pipeline/src/core_3d/mod.rs:490`.

Bridge ops: `gl_enable`, `gl_depth_func`, `gl_blend_func`, `gl_draw_elements`.

#### Scenario: Acceptance

- **GIVEN** a Camera3d with transparent meshes at distances 2 and 5
- **WHEN** one frame renders
- **THEN** the mesh at distance 5 draws before the mesh at distance 2

#### Scenario: Edge case

- **GIVEN** a Camera3d with an always-on-top transparent item and a sorted transparent item at distance 5
- **WHEN** the transparent phase sorts
- **THEN** the always-on-top item, with sort distance negative infinity, is first in the phase order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-187 fails

### Requirement: HRN-188 Depth prepass texture support

Where the target is WebGL2 (wasm32 without the webgpu feature), the Hearth core pipeline shall report depth prepass textures as unsupported and therefore skip extracting depth of field and screen-space reflections settings, logging a one-time info message for each.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/core_3d/mod.rs:18`, `crates/bevy_core_pipeline/src/core_3d/mod.rs:31`, `crates/bevy_post_process/src/dof/mod.rs:669`, `crates/bevy_pbr/src/ssr/mod.rs:461`.

Bridge ops: none (host-free); bridge gaps: `gl_tex_image_2d_depth`.

#### Scenario: Acceptance

- **GIVEN** a WebGL2 build and a Camera3d with DepthOfField
- **WHEN** extraction runs
- **THEN** no depth of field settings reach the render world and one info message says depth of field is disabled

#### Scenario: Edge case

- **GIVEN** a native build and a Camera3d with DepthOfField
- **WHEN** extraction runs
- **THEN** DEPTH_PREPASS_TEXTURE_SUPPORTED is true and the depth of field settings are extracted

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

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/core_3d/mod.rs:768`, `crates/bevy_core_pipeline/src/prepass/mod.rs:59`, `crates/bevy_core_pipeline/src/prepass/node.rs:137`, `crates/bevy_core_pipeline/src/prepass/node.rs:249`.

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

Where a camera holds DepthPrepassDoubleBuffer with DepthPrepass or DeferredPrepassDoubleBuffer with DeferredPrepass, the Hearth core pipeline shall allocate a second depth or deferred texture and swap the two by frame-count parity so the previous frame texture is available as the previous view.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/core_3d/mod.rs:1041`, `crates/bevy_core_pipeline/src/core_3d/mod.rs:1013`, `crates/bevy_core_pipeline/src/prepass/mod.rs:153`, `crates/bevy_core_pipeline/src/prepass/mod.rs:175`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a camera with DepthPrepassDoubleBuffer
- **WHEN** two frames render
- **THEN** the second frame reads the first frame depth through previous_depth_only_view

#### Scenario: Edge case

- **GIVEN** a camera with DepthPrepassDoubleBuffer but no DepthPrepass
- **WHEN** one frame renders
- **THEN** the view prepass textures hold no depth texture and previous_depth_only_view returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-191 fails

### Requirement: HRN-192 Background motion vectors

Where the GPU supports independent blend and a camera holds MotionVectorPrepass and not NoBackgroundMotionVectors, the Hearth core pipeline shall draw a fullscreen triangle in the prepass that writes motion vectors only where depth still equals the cleared reversed-Z value 0, computed from the current and previous unjittered clip-from-world matrices.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/prepass/background_motion_vectors.rs:107`, `crates/bevy_core_pipeline/src/prepass/background_motion_vectors.rs:177`, `crates/bevy_core_pipeline/src/prepass/background_motion_vectors.rs:237`, `crates/bevy_core_pipeline/src/prepass/node.rs:239`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a rotating camera with MotionVectorPrepass and an empty scene
- **WHEN** one frame renders after a rotation
- **THEN** background motion vectors are non-zero

#### Scenario: Edge case

- **GIVEN** a GPU without the INDEPENDENT_BLEND downlevel flag
- **WHEN** the background motion vectors plugin finishes
- **THEN** it logs a warning that it was not loaded and no background motion vectors are drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-192 fails

### Requirement: HRN-193 Deferred prepass and lighting id

Where a camera holds DeferredPrepass, the Hearth core pipeline shall render opaque and alpha-mask deferred phases into the Rgba32Uint deferred texture and copy the R8Uint lighting pass id into a Depth16Unorm texture.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/deferred/node.rs:109`, `crates/bevy_core_pipeline/src/deferred/copy_lighting_id.rs:40`, `crates/bevy_core_pipeline/src/deferred/copy_lighting_id.rs:146`, `crates/bevy_core_pipeline/src/deferred/mod.rs:17`.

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

When a view has HDR enabled and a tonemapping method other than None, the Hearth core pipeline shall run a fullscreen tonemapping pass that applies the method, the view deband dithering setting and the view colour grading, binding the TonyMcMapface or BlenderFilmic lookup table for those methods and the AgX lookup table for every other method.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/tonemapping/node.rs:26`, `crates/bevy_core_pipeline/src/tonemapping/mod.rs:312`, `crates/bevy_core_pipeline/src/tonemapping/mod.rs:183`, `crates/bevy_core_pipeline/src/tonemapping/mod.rs:359`.

Bridge ops: `gl_draw_arrays`; bridge gaps: `gl_tex_image_3d`.

#### Scenario: Acceptance

- **GIVEN** an HDR camera with TonyMcMapface
- **WHEN** one frame renders
- **THEN** the tonemapping pass runs once with the TonyMcMapface lookup table bound

#### Scenario: Edge case

- **GIVEN** a non-HDR camera with TonyMcMapface
- **WHEN** one frame renders
- **THEN** the tonemapping pass does not run for that view

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-194 fails

### Requirement: HRN-195 Tonemapping None warning

If a camera whose Tonemapping, DebandDither or ColorGrading changed has Tonemapping None, then the Hearth core pipeline shall log a separate warning naming the camera for enabled deband dithering and for a non-default colour grading.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/tonemapping/mod.rs:111`, `crates/bevy_core_pipeline/src/tonemapping/mod.rs:93`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a camera with Tonemapping None and DebandDither Enabled
- **WHEN** the check runs
- **THEN** one warning names the camera

#### Scenario: Edge case

- **GIVEN** a camera with Tonemapping None and DebandDither Enabled that already warned
- **WHEN** the check runs again with no component changed
- **THEN** no new warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-195 fails

### Requirement: HRN-196 Upscaling to the output target

The Hearth core pipeline shall write each camera main texture to its output target in a fullscreen upscaling pass, skipping cameras whose output mode is Skip and using the explicit camera blend state or by default replacing the target for the bottom camera on that target and alpha-blending each camera above it.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/upscaling/mod.rs:50`, `crates/bevy_core_pipeline/src/upscaling/node.rs:17`, `crates/bevy_render/src/camera.rs:730`.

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

The Hearth core pipeline shall provide a blit pipeline that draws a source texture through a non-filtering sampler to a target, specialized per target format, optional blend state, sample count and source compositing space, converting sRGB or Oklab sources to linear.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/blit/mod.rs:43`, `crates/bevy_core_pipeline/src/blit/mod.rs:86`, `crates/bevy_core_pipeline/src/blit/mod.rs:98`.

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

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/fullscreen_vertex_shader/mod.rs:37`, `crates/bevy_core_pipeline/src/fullscreen_vertex_shader.wesl:26`.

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

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/fullscreen_material.rs:74`, `crates/bevy_core_pipeline/src/fullscreen_material.rs:96`, `crates/bevy_core_pipeline/src/fullscreen_material.rs:293`.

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

Where a Camera3d holds a Skybox whose image is a cubemap, the Hearth core pipeline shall draw the skybox as a fullscreen triangle at the end of the main opaque pass with a GreaterEqual depth test and no depth write, scaling its brightness by the view exposure and rotating it by the inverse of the skybox rotation.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/skybox/mod.rs:68`, `crates/bevy_core_pipeline/src/skybox/mod.rs:149`, `crates/bevy_core_pipeline/src/skybox/mod.rs:261`, `crates/bevy_core_pipeline/src/core_3d/main_opaque_pass_3d_node.rs:99`.

Bridge ops: none (host-free); bridge gaps: `gl_tex_image_cube`.

#### Scenario: Acceptance

- **GIVEN** a Camera3d with a skybox of brightness 1000, the default Exposure and an empty scene
- **WHEN** one frame renders
- **THEN** every pixel shows the cubemap sample scaled by 1000 times the default exposure

#### Scenario: Edge case

- **GIVEN** a Camera3d whose Skybox image is a 2D texture, not a cubemap
- **WHEN** one frame renders
- **THEN** no skybox is drawn and one warning names the skybox image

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

Where order-independent transparency is supported and a camera holds its settings, the Hearth core pipeline shall store transparent fragments in per-pixel linked lists sized for fragments_per_pixel_average (default 4.0) fragments per pixel and, in a resolve pass after the main transparent pass, depth-sort up to sorted_fragment_max_count (default 8) fragments per pixel, merging the rest approximately, and blend them.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/oit/mod.rs:58`, `crates/bevy_core_pipeline/src/oit/mod.rs:225`, `crates/bevy_core_pipeline/src/oit/resolve/node.rs:15`, `crates/bevy_core_pipeline/src/oit/resolve/oit_resolve.wesl:55`.

Bridge ops: none (host-free); bridge gaps: `native-gpu-host`, `storage-buffers`.

#### Scenario: Acceptance

- **GIVEN** a native device and three overlapping transparent quads
- **WHEN** one frame renders with OIT
- **THEN** the resolved colour equals the depth-sorted blend of the three quads

#### Scenario: Edge case

- **GIVEN** a camera with OIT settings and Msaa Sample4
- **WHEN** the OIT MSAA check runs
- **THEN** it panics because MSAA is not supported with order-independent transparency

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-202 fails

### Requirement: HRN-203 Mip generation

When a mip generation phase runs, the Hearth core pipeline shall generate the mip chain of each image queued for that phase whose format has a downsample shader, using two compute downsampling passes that average each 2 by 2 texel block.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/mip_generation/mod.rs:414`, `crates/bevy_core_pipeline/src/mip_generation/mod.rs:494`, `crates/bevy_core_pipeline/src/mip_generation/mod.rs:192`, `crates/bevy_core_pipeline/src/mip_generation/downsample.wesl:688`.

Bridge ops: none (host-free); bridge gaps: `gl_generate_mipmap`, `compute-dispatch`.

#### Scenario: Acceptance

- **GIVEN** an 8 by 8 Rgba8Unorm texture with 4 mip levels queued for a phase
- **WHEN** the phase generates mips
- **THEN** the 4, 2 and 1 texel levels each hold the 2 by 2 average of the level above

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-203 fails

### Requirement: HRN-247 Mip generation unsupported format

If an image queued for mip generation has a texture format with no downsample shader, then the Hearth core pipeline shall log an error naming the image and format and skip mip generation for that image.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/mip_generation/mod.rs:534`, `crates/bevy_core_pipeline/src/mip_generation/mod.rs:192`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a Depth32Float texture queued for mip generation
- **WHEN** the mip generation pipelines are prepared
- **THEN** one error names the texture and format and no mips are generated for it

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-247 fails

### Requirement: HRN-204 Depth pyramid

Where a view holds OcclusionCulling without NoIndirectDrawing and the platform supports GPU culling, the Hearth core pipeline shall build an R32Float depth pyramid sized to the previous power of two of the viewport with at most 12 mips, in an early pass after the early deferred prepass and a late pass in post-processing, keeping the minimum, farthest in reversed-Z, of each 2 by 2 block.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/mip_generation/experimental/depth.rs:64`, `crates/bevy_core_pipeline/src/mip_generation/experimental/depth.rs:703`, `crates/bevy_core_pipeline/src/mip_generation/experimental/depth.rs:557`, `crates/bevy_core_pipeline/src/mip_generation/mod.rs:346`, `crates/bevy_core_pipeline/src/mip_generation/experimental/downsample_depth.wesl:382`.

Bridge ops: none (host-free); bridge gaps: `compute-dispatch`, `native-gpu-host`.

#### Scenario: Acceptance

- **GIVEN** a view with OcclusionCulling and a built depth pyramid
- **WHEN** the pyramid builds
- **THEN** each texel of pyramid mip 2 holds the minimum of the 2 by 2 texels of mip 1 it covers

#### Scenario: Edge case

- **GIVEN** a view with OcclusionCulling and a 1000 by 600 viewport
- **WHEN** depth pyramids are prepared
- **THEN** the pyramid is a 512 by 512 R32Float texture with 10 mips

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-204 fails
