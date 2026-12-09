# Hearth views, view targets, render-side cameras, windows and screenshots

## ADDED Requirements

### Requirement: HRN-111 Camera extraction

When an active camera has a physical viewport and a non-zero physical target size, the Hearth renderer shall insert on its render entity an extracted camera with target, viewport, order, output mode, clear colour, exposure and HDR flag and an extracted view with projection, transform, viewport rectangle, target format and colour grading, removing both for inactive or zero-size cameras.

Source: Bevy v0.20.1 `crates/bevy_render/src/camera.rs:546`, `crates/bevy_render/src/camera.rs:568`, `crates/bevy_render/src/camera.rs:630`, `crates/bevy_render/src/camera.rs:648`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an active camera with order 2 targeting the primary window
- **WHEN** extraction runs
- **THEN** the render entity holds an extracted camera with order 2 and the primary window target

#### Scenario: Edge case

- **GIVEN** an extracted camera whose Camera is_active is set to false
- **WHEN** extraction runs
- **THEN** its render entity no longer holds an extracted camera or extracted view

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-111 fails

### Requirement: HRN-112 Camera sort order and target index

When cameras are sorted, the Hearth renderer shall order them by order then render target and number the cameras that share a target 0, 1, 2 from bottom to top.

Source: Bevy v0.20.1 `crates/bevy_render/src/camera.rs:730`, `crates/bevy_render/src/camera.rs:746`, `crates/bevy_render/src/camera.rs:770`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** three cameras with orders 1, 0 and 2 on one window, mixed HDR
- **WHEN** sorting runs
- **THEN** the sorted order is 0, 1, 2 and their target indices are 0, 1, 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-112 fails

### Requirement: HRN-113 Camera order ambiguity warning

If two extracted cameras share both order and render target, then the Hearth renderer shall log a camera order ambiguity warning listing the ambiguous order and target pairs, at most once per run.

Source: Bevy v0.20.1 `crates/bevy_render/src/camera.rs:755`, `crates/bevy_render/src/camera.rs:777`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** two active cameras with order 0 on the primary window
- **WHEN** sorting runs twice
- **THEN** one ambiguity warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-113 fails

### Requirement: HRN-114 Temporal jitter and mip bias

Where a view holds TemporalJitter, the Hearth renderer shall add the offset times (2, -2) over the main pass viewport size, scaled by half the x and y projection scales for orthographic projections, to the third column x and y of its clip-from-view matrix, and write the view MipBias, or 0 without one, into its view uniform.

Source: Bevy v0.20.1 `crates/bevy_render/src/camera.rs:801`, `crates/bevy_render/src/camera.rs:808`, `crates/bevy_render/src/view/mod.rs:1222`, `crates/bevy_render/src/view/mod.rs:1298`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a perspective view with a 100 by 100 pixel main pass viewport and jitter offset 0.5, 0
- **WHEN** view uniforms prepare
- **THEN** the third-column x of the uniform clip-from-view grows by 0.01 and its third-column y is unchanged

#### Scenario: Edge case

- **GIVEN** a view without a MipBias component
- **WHEN** view uniforms prepare
- **THEN** the uniform mip bias is 0, while MipBias::default holds -1.0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-114 fails

### Requirement: HRN-115 Specialization dirty tracking

The Hearth renderer shall clear its dirty-specialization sets of changed renderables, removed renderables and views during extraction before change checks, drop views that no longer exist from its dirty view set, and keep per-view pending queues that retry not-yet-specializable entities next frame and are dropped for views that no longer exist.

Source: Bevy v0.20.1 `crates/bevy_render/src/camera.rs:97`, `crates/bevy_render/src/camera.rs:1043`, `crates/bevy_render/src/camera.rs:1061`, `crates/bevy_render/src/camera.rs:1151`, `crates/bevy_render/src/camera.rs:1169`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** dirty specializations holding a changed mesh and views A and B, where only view A still exists
- **WHEN** the expire system and then the clear system run
- **THEN** view B is removed by expiry and all three sets are empty after clearing

#### Scenario: Edge case

- **GIVEN** a view pending queue whose current frame holds entity E
- **WHEN** the queue is prepared for a new frame
- **THEN** the previous frame set holds E and the current frame set is empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-115 fails

### Requirement: HRN-116 MSAA setting

The Hearth renderer shall give every camera an Msaa component defaulting to Sample4, map Off, Sample2, Sample4 and Sample8 to 1, 2, 4 and 8 samples, and reject converting any other sample count to Msaa with an unsupported MSAA sample count error.

Source: Bevy v0.20.1 `crates/bevy_render/src/camera.rs:66`, `crates/bevy_render/src/view/mod.rs:251`, `crates/bevy_render/src/view/mod.rs:258`, `crates/bevy_render/src/view/mod.rs:262`.

Deviation from Bevy v0.20.1: Msaa::from_samples panics on any other sample count and terminates the process; Hearth returns an unsupported MSAA sample count error instead, `crates/bevy_render/src/view/mod.rs:268`.

Bridge ops: `gl_blit_framebuffer`; bridge gaps: `gl_renderbuffer_storage_multisample`.

#### Scenario: Acceptance

- **GIVEN** a camera without an Msaa component
- **WHEN** its sample count is read
- **THEN** it is 4

#### Scenario: Edge case

- **GIVEN** a sample count of 3
- **WHEN** it is converted with from_samples
- **THEN** the conversion returns an unsupported MSAA sample count error and the process keeps running

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-116 fails

### Requirement: HRN-117 Tonemapping and deband dither settings

The Hearth renderer shall default the Tonemapping component to TonyMcMapface and DebandDither to Disabled and treat every tonemapping method other than None as enabled.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/mod.rs:283`, `crates/bevy_render/src/view/mod.rs:324`, `crates/bevy_render/src/view/mod.rs:339`, `crates/bevy_render/src/view/mod.rs:351`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a camera with default components
- **WHEN** tonemapping is queried
- **THEN** the method is TonyMcMapface, is_enabled is true and dithering is disabled

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-117 fails

### Requirement: HRN-118 Colour grading

The Hearth renderer shall convert a view ColorGrading into the colour grading part of its view uniform as a white-balance matrix derived from temperature and tint plus per-section vectors ordered shadows, midtones, highlights, so a grading built with identical sections yields equal components in each vector.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/mod.rs:666`, `crates/bevy_render/src/view/mod.rs:809`, `crates/bevy_render/src/view/mod.rs:1297`.

Bridge ops: none (host-free); bridge gaps: `gl_bind_buffer_base`.

#### Scenario: Acceptance

- **GIVEN** a colour grading built with identical sections of saturation 1.2
- **WHEN** the uniform is built
- **THEN** the shadow, midtone and highlight saturation all equal 1.2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-118 fails

### Requirement: HRN-119 Extracted views and view uniforms

The Hearth renderer shall write for each extracted view a view uniform holding its clip-from-world, world-from-view and clip-from-view matrices, viewport, exposure and frustum, and attach its dynamic offset to the view entity.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/mod.rs:1175`, `crates/bevy_render/src/view/mod.rs:1281`, `crates/bevy_render/src/view/mod.rs:1303`.

Bridge ops: `gl_uniform_mat4_arena`; bridge gaps: `gl_bind_buffer_range`.

#### Scenario: Acceptance

- **GIVEN** an extracted view with an identity transform
- **WHEN** view uniforms prepare
- **THEN** the uniform world-from-view is identity and the view holds a view uniform offset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-119 fails

### Requirement: HRN-120 Texture format codes

The Hearth renderer shall encode each supported colour target texture format as a fixed numeric code in the colour target format mask bits and decode every code back to the same format.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/mod.rs:101`, `crates/bevy_render/src/view/mod.rs:108`, `crates/bevy_render/src/view/mod.rs:141`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** each supported colour target format
- **WHEN** it is encoded and decoded
- **THEN** the decoded format equals the original

#### Scenario: Edge case

- **GIVEN** a format outside the 23 listed formats, such as Depth32Float, and the code 23
- **WHEN** they are encoded and decoded
- **THEN** both conversions return no value

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-120 fails

### Requirement: HRN-121 View targets with double-buffered main textures

The Hearth renderer shall give each camera view that has a physical target size and either an output attachment or a None clear colour a view target with two main textures shared by views with the same main texture key, and for each post-process write return the current main texture as source and the other as destination and then swap them.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/mod.rs:1394`, `crates/bevy_render/src/view/mod.rs:1451`, `crates/bevy_render/src/view/mod.rs:1034`.

Bridge ops: `gl_create_framebuffer`, `gl_framebuffer_texture_2d`, `gl_bind_framebuffer`.

#### Scenario: Acceptance

- **GIVEN** a view target whose current main texture is A
- **WHEN** post_process_write runs twice
- **THEN** the first write reads A and writes B and the second reads B and writes A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-121 fails

### Requirement: HRN-122 Post-process bind group cache

The Hearth renderer shall cache one post-process bind group per main texture, flag the cache stale for any main texture view id that differs from its cached id, and return the cached bind group whose view id matches the given source view, else the other one.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/mod.rs:1098`, `crates/bevy_render/src/view/mod.rs:1112`, `crates/bevy_render/src/view/mod.rs:1140`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a post-process bind group cache built for a view target
- **WHEN** the same view target is checked on the next frame and the source of a post-process write is looked up
- **THEN** no update is needed, exactly two bind groups were created, and the bind group of the source view is returned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-122 fails

### Requirement: HRN-123 Compositing space resolution

The Hearth renderer shall group camera views by main texture key, treat as a stack any group of two or more whose members above the bottom one clear nothing and have no viewport, resolve each stack to the single non-linear space requested within it, or to linear with none requested, and resolve each non-stack view from its own request.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/composition.rs:52`, `crates/bevy_render/src/view/composition.rs:188`, `crates/bevy_render/src/view/composition.rs:204`, `crates/bevy_render/src/view/composition.rs:256`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a stack of two 2D cameras on one target where one requests Oklab and one requests nothing, on a float texture
- **WHEN** resolution runs
- **THEN** both views resolve to Oklab

#### Scenario: Edge case

- **GIVEN** a solo 2D camera requesting Srgb
- **WHEN** resolution runs
- **THEN** the view resolves to Srgb with no warning

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-123 fails

### Requirement: HRN-124 Compositing space conflict warnings

If a stack requests both Srgb and Oklab, or a stack or solo view containing a non-2D camera has any non-linear request, then the Hearth renderer shall resolve those views to linear and log a warning once per run per diagnostic kind, with non-stack views on a shared texture that differ in request keeping their requests and getting only a warning.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/composition.rs:222`, `crates/bevy_render/src/view/composition.rs:274`, `crates/bevy_render/src/view/composition.rs:285`, `crates/bevy_render/src/view/composition.rs:121`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a stack whose members request Srgb and Oklab
- **WHEN** resolution runs
- **THEN** every member resolves to linear and one conflict warning is logged

#### Scenario: Edge case

- **GIVEN** two non-stack 2D views on one texture requesting Srgb and Oklab with viewports
- **WHEN** resolution runs
- **THEN** each view keeps its own request and one mixed-request warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-124 fails

### Requirement: HRN-125 Oklab degradation on unsigned storage

If an Oklab compositing space is resolved for a view whose main texture format cannot store signed values, then the Hearth renderer shall degrade that view to linear and log a storage warning, treating only Rgba16Float, Rgba32Float, Rgba8Snorm and Rgba16Snorm as signed.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/composition.rs:58`, `crates/bevy_render/src/view/composition.rs:107`, `crates/bevy_render/src/view/composition.rs:299`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a solo 2D camera requesting Oklab on an Rgba8UnormSrgb texture
- **WHEN** resolution runs
- **THEN** the view resolves to linear

#### Scenario: Edge case

- **GIVEN** a solo 3D camera requesting Oklab on an Rgba8UnormSrgb texture
- **WHEN** resolution runs
- **THEN** the view resolves to linear with the non-2D warning and no storage warning

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-125 fails

### Requirement: HRN-126 Render-side visible entities

The Hearth renderer shall extract the visible entities of each camera view per visibility class, sort each class list by main entity, and report as visible an entity pair found by binary search on main entity in that list or mapped by the GPU-culled table from its main entity to its render entity.

Source: Bevy v0.20.1 `crates/bevy_render/src/camera.rs:583`, `crates/bevy_render/src/view/visibility/mod.rs:419`, `crates/bevy_render/src/view/visibility/mod.rs:263`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a view with visible main entities 5, 2 and 9
- **WHEN** the render visible entities are collected and queried for main entity 2 with its render entity
- **THEN** the list is ordered 2, 5, 9 and the pair is visible

#### Scenario: Edge case

- **GIVEN** a visible main entity 2 queried with a different render entity
- **WHEN** visibility is queried
- **THEN** the pair is not visible

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-126 fails

### Requirement: HRN-127 Render-side visibility ranges

When any VisibilityRange changes or is removed, the Hearth renderer shall rebuild a table mapping each entity to a deduplicated, never-reused buffer index of its range margins and report crossfading for entities with non-abrupt ranges.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/visibility/range.rs:118`, `crates/bevy_render/src/view/visibility/range.rs:157`, `crates/bevy_render/src/view/visibility/range.rs:188`, `crates/bevy_render/src/view/visibility/range.rs:203`.

Bridge ops: none (host-free); bridge gaps: `gl_bind_buffer_base`.

#### Scenario: Acceptance

- **GIVEN** two entities with the same visibility range, start margin 0 to 1 and end margin 9 to 10
- **WHEN** ranges are extracted
- **THEN** both entities report the same level-of-detail index and both report cross-fading

#### Scenario: Edge case

- **GIVEN** an entity whose start and end margins each have zero width
- **WHEN** ranges are extracted
- **THEN** the entity has a level-of-detail index and does not report cross-fading

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-127 fails

### Requirement: HRN-128 Window surfaces

The Hearth renderer shall create and configure one surface per extracted window, reconfigure it after a change of physical size, clamped to at least 1, or of present mode, and acquire a swap-chain texture only for windows that a writing camera targets or that need their initial present, reusing an unpresented, unchanged texture.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/window/mod.rs:134`, `crates/bevy_render/src/view/window/mod.rs:167`, `crates/bevy_render/src/view/window/mod.rs:270`, `crates/bevy_render/src/view/window/mod.rs:285`, `crates/bevy_render/src/view/window/mod.rs:368`, `crates/bevy_render/src/view/window/mod.rs:453`.

Bridge ops: `canvas_get_context_webgl2`, `canvas_set_size`, `gl_viewport`.

#### Scenario: Acceptance

- **GIVEN** a window resized from 800 by 600 to 1024 by 768
- **WHEN** the next frame prepares windows
- **THEN** the surface is reconfigured to 1024 by 768

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-128 fails

### Requirement: HRN-129 Screenshots

When a Screenshot entity targets a window, image or texture view, the Hearth renderer shall copy that target after it renders, trigger ScreenshotCaptured with the image and mark the entity Captured in Update, despawn it in the next First, and skip with a warning and despawn a second Screenshot of the same target in one frame.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/window/screenshot.rs:270`, `crates/bevy_render/src/view/window/screenshot.rs:663`, `crates/bevy_render/src/view/window/screenshot.rs:259`, `crates/bevy_render/src/view/window/screenshot.rs:255`.

Bridge ops: none (host-free); bridge gaps: `gl_read_pixels_arena`, `gl_fence_sync`.

#### Scenario: Acceptance

- **GIVEN** a Screenshot entity for the primary window
- **WHEN** one frame renders and the copy completes
- **THEN** ScreenshotCaptured fires once with an image of the window size

#### Scenario: Edge case

- **GIVEN** two Screenshot entities for the primary window spawned in the same frame
- **WHEN** one frame renders and the copy completes
- **THEN** ScreenshotCaptured fires once and the second entity is despawned with a duplicate-target warning

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-129 fails

### Requirement: HRN-130 Screenshot save to disk

When the save-to-disk observer receives a captured screenshot, the Hearth renderer shall pick the format from the path extension, drop alpha for 8-bit images, keep float values only for exr or clamped hdr and convert other float images to 8-bit sRGB with a warning, write the file to the path on native targets or, on the wasm-gc target, encode the image with the MoonBit PNG encoder and start a browser download through download-blob, and log an error for an unrecognised format or a failed write.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/window/screenshot.rs:145`, `crates/bevy_render/src/view/window/screenshot.rs:152`, `crates/bevy_render/src/view/window/screenshot.rs:202`, `crates/bevy_render/src/view/window/screenshot.rs:208`, `crates/bevy_render/src/view/window/screenshot.rs:248`.

Bridge ops: none (host-free); bridge gaps: `download-blob`.

#### Scenario: Acceptance

- **GIVEN** an observer from save_to_disk with path shot.png
- **WHEN** a screenshot is captured
- **THEN** a PNG file of the window size exists at shot.png on native

#### Scenario: Edge case

- **GIVEN** an observer from save_to_disk with path shot.unknownext
- **WHEN** a screenshot is captured
- **THEN** no file is written and a format-not-recognized error is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-130 fails

### Requirement: HRN-260 Per-view GPU preprocessing mode

When an active camera is extracted, the Hearth renderer shall mark its view NoIndirectDrawing for a camera holding NoIndirectDrawing or a GPU preprocessing support level below Culling, and prepare its 3D binned phases with the support level capped to PreprocessingOnly for a camera holding NoIndirectDrawing and to Culling otherwise.

Source: Bevy v0.20.1 `crates/bevy_render/src/camera.rs:691`, `crates/bevy_core_pipeline/src/core_3d/mod.rs:518`, `crates/bevy_render/src/batching/gpu_preprocessing.rs:130`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a native device whose support level is Culling and an active Camera3d without NoIndirectDrawing
- **WHEN** extraction runs
- **THEN** the view has no NoIndirectDrawing and its Opaque3d phase mode is Culling

#### Scenario: Edge case

- **GIVEN** a WebGL2 device, whose support level is None, and an active Camera3d without NoIndirectDrawing
- **WHEN** extraction runs
- **THEN** the view is marked NoIndirectDrawing and its Opaque3d phase mode is None

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-260 fails

### Requirement: HRN-261 Uniform-bound visibility range buffer

Where the device supports fewer than 4 storage buffers per shader stage, the Hearth renderer shall pad or truncate the visibility range buffer to exactly 64 entries before writing it to the GPU after a visibility range change.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/visibility/range.rs:34`, `crates/bevy_render/src/view/visibility/range.rs:39`, `crates/bevy_render/src/view/visibility/range.rs:221`, `crates/bevy_render/src/renderer/render_device.rs:298`.

Bridge ops: none (host-free); bridge gaps: `gl_bind_buffer_base`.

#### Scenario: Acceptance

- **GIVEN** a WebGL2 device with zero storage buffers per shader stage and three distinct visibility ranges
- **WHEN** visibility ranges are written
- **THEN** the buffer holds 64 entries, the last 61 of them zero

#### Scenario: Edge case

- **GIVEN** a native device with at least 4 storage buffers per shader stage and three distinct visibility ranges
- **WHEN** visibility ranges are written
- **THEN** the buffer holds 3 entries

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-261 fails
