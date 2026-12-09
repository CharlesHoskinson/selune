# Hearth views, view targets, render-side cameras, windows and screenshots

## ADDED Requirements

### Requirement: HRN-111 Camera extraction

When an active camera with a computed render target is extracted, the Hearth renderer shall create an extracted camera and an extracted view holding the target, viewport, order, clear colour, projection, transform, HDR flag and MSAA sample count.

Source: Bevy v0.20.1 `crates/bevy_render/src/camera.rs:458`, `crates/bevy_render/src/camera.rs:473`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** an active camera with order 2 targeting the primary window
- **WHEN** extraction runs
- **THEN** the render entity holds an extracted camera with order 2 and the primary window target

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-111 fails

### Requirement: HRN-112 Camera sort order and target index

When cameras are sorted, the Hearth renderer shall order them by order then render target and number the cameras that share a target 0, 1, 2 from bottom to top.

Source: Bevy v0.20.1 `crates/bevy_render/src/camera.rs:721`, `crates/bevy_render/src/camera.rs:730`, `crates/bevy_render/src/camera.rs:1202`.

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

If two active cameras share both order and render target, then the Hearth renderer shall log one warning that names the ambiguous order and target.

Source: Bevy v0.20.1 `crates/bevy_render/src/camera.rs:760`.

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

Where a camera holds TemporalJitter, the Hearth renderer shall offset its clip-from-view projection by the jitter offset in the range -0.5 to 0.5 pixels scaled to the view size, and apply the MipBias value to its texture sampling.

Source: Bevy v0.20.1 `crates/bevy_render/src/camera.rs:793`, `crates/bevy_render/src/camera.rs:799`, `crates/bevy_render/src/camera.rs:818`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a perspective camera of 100 by 100 pixels with jitter offset 0.5, 0
- **WHEN** the projection is jittered
- **THEN** the clip-space x translation changes by 0.01

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-114 fails

### Requirement: HRN-115 Specialization dirty tracking

The Hearth renderer shall track per view which entities need re-specialization or re-queueing after a change, expire the specializations of views that no longer exist and clear the dirty sets at the start of each frame.

Source: Bevy v0.20.1 `crates/bevy_render/src/camera.rs:838`, `crates/bevy_render/src/camera.rs:1061`, `crates/bevy_render/src/camera.rs:1151`, `crates/bevy_render/src/camera.rs:1169`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a mesh whose material changed and two views
- **WHEN** specialization runs
- **THEN** the mesh is respecialized for both views and the dirty set is empty in the next frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-115 fails

### Requirement: HRN-116 MSAA setting

The Hearth renderer shall use 4 samples per pixel by default for the Msaa component and map Off, Sample2, Sample4 and Sample8 to 1, 2, 4 and 8 samples.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/mod.rs:248`, `crates/bevy_render/src/view/mod.rs:251`, `crates/bevy_render/src/view/mod.rs:258`.

Bridge ops: `gl_blit_framebuffer`; bridge gaps: `gl_renderbuffer_storage_multisample`.

#### Scenario: Acceptance

- **GIVEN** a camera without an Msaa component
- **WHEN** its sample count is read
- **THEN** it is 4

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

The Hearth renderer shall pass global, shadow, midtone and highlight colour grading values of a view to its shaders as one colour grading uniform, with all sections equal for a grading built from identical sections.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/mod.rs:490`, `crates/bevy_render/src/view/mod.rs:519`, `crates/bevy_render/src/view/mod.rs:568`, `crates/bevy_render/src/view/mod.rs:666`.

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

Source: Bevy v0.20.1 `crates/bevy_render/src/view/mod.rs:416`, `crates/bevy_render/src/view/mod.rs:700`, `crates/bevy_render/src/view/mod.rs:780`, `crates/bevy_render/src/view/mod.rs:1175`.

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

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-120 fails

### Requirement: HRN-121 View targets with double-buffered main textures

The Hearth renderer shall give each camera view a view target with two main textures and, for each post-process write, return the current main texture as source and the other as destination and then swap them.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/mod.rs:785`, `crates/bevy_render/src/view/mod.rs:802`, `crates/bevy_render/src/view/mod.rs:1034`.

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

The Hearth renderer shall rebuild a post-process bind group only for a changed source texture view and otherwise return the cached bind group of the current main texture.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/mod.rs:1065`, `crates/bevy_render/src/view/mod.rs:1091`, `crates/bevy_render/src/view/mod.rs:1112`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a post-process pass run on two frames with the same view target
- **WHEN** the bind group is requested each frame
- **THEN** one bind group is created

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-122 fails

### Requirement: HRN-123 Compositing space resolution

The Hearth renderer shall resolve the compositing space of each 2D camera view to the single non-linear space requested within its fullscreen compositing stack and to linear for a stack with conflicting requests, a non-2D member or a single camera.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/composition.rs:35`, `crates/bevy_render/src/view/composition.rs:52`, `crates/bevy_render/src/view/composition.rs:70`, `crates/bevy_render/src/view/composition.rs:419`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a stack of two 2D cameras on one target where one requests Oklab and one requests nothing, on a float texture
- **WHEN** resolution runs
- **THEN** both views resolve to Oklab

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-123 fails

### Requirement: HRN-124 Compositing space conflict warnings

If cameras in one compositing stack request different spaces or a non-2D camera requests a non-linear space, then the Hearth renderer shall resolve the affected views to linear and log one warning per conflict kind.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/composition.rs:432`, `crates/bevy_render/src/view/composition.rs:454`, `crates/bevy_render/src/view/composition.rs:582`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a stack whose members request Srgb and Oklab
- **WHEN** resolution runs
- **THEN** every member resolves to linear and one conflict warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-124 fails

### Requirement: HRN-125 Oklab degradation on unsigned storage

If an Oklab compositing space is resolved for a view whose main texture format cannot store signed values, then the Hearth renderer shall degrade that view to linear and log a storage warning, treating only Rgba16Float, Rgba32Float, Rgba8Snorm and Rgba16Snorm as signed.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/composition.rs:62`, `crates/bevy_render/src/view/composition.rs:559`, `crates/bevy_render/src/view/composition.rs:539`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a solo 2D camera requesting Oklab on an Rgba8UnormSrgb texture
- **WHEN** resolution runs
- **THEN** the view resolves to linear

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-125 fails

### Requirement: HRN-126 Render-side visible entities

The Hearth renderer shall extract the visible entities of each view per visibility class, sorted by main entity, and answer whether a given entity pair is visible from that sorted list.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/visibility/mod.rs:46`, `crates/bevy_render/src/view/visibility/mod.rs:263`, `crates/bevy_render/src/view/visibility/mod.rs:430`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a view with visible entities 5, 2 and 9
- **WHEN** the render visible entities are extracted and queried for entity 2
- **THEN** the list is ordered 2, 5, 9 and entity 2 is visible

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-126 fails

### Requirement: HRN-127 Render-side visibility ranges

The Hearth renderer shall upload the visibility ranges of extracted entities to a buffer indexed by entity and report the level-of-detail index and cross-fading state of each entity from it.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/visibility/range.rs:43`, `crates/bevy_render/src/view/visibility/range.rs:63`, `crates/bevy_render/src/view/visibility/range.rs:181`.

Bridge ops: none (host-free); bridge gaps: `gl_bind_buffer_base`.

#### Scenario: Acceptance

- **GIVEN** an entity with a visibility range of 0 to 10 with a 1-unit fade
- **WHEN** ranges are extracted
- **THEN** the entity has a level-of-detail index and reports cross-fading

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-127 fails

### Requirement: HRN-128 Window surfaces

The Hearth renderer shall create one presentable surface per extracted window, reconfigure it after a change of size, present mode or alpha mode, and acquire its swap-chain texture once per frame.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/window/mod.rs:26`, `crates/bevy_render/src/view/window/mod.rs:67`, `crates/bevy_render/src/view/window/mod.rs:258`, `crates/bevy_render/src/view/window/mod.rs:352`, `crates/bevy_render/src/view/window/mod.rs:368`.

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

When a Screenshot entity targets a window, image or texture view, the Hearth renderer shall copy that target after the next frame renders and trigger ScreenshotCaptured on the entity with the image.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/window/screenshot.rs:53`, `crates/bevy_render/src/view/window/screenshot.rs:84`, `crates/bevy_render/src/view/window/screenshot.rs:259`.

Bridge ops: none (host-free); bridge gaps: `gl_read_pixels_arena`, `gl_fence_sync`.

#### Scenario: Acceptance

- **GIVEN** a Screenshot entity for the primary window
- **WHEN** one frame renders and the copy completes
- **THEN** ScreenshotCaptured fires once with an image of the window size

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-129 fails

### Requirement: HRN-130 Screenshot save to disk

When the save-to-disk observer receives a captured screenshot, the Hearth renderer shall encode the image in the format named by the path extension and write it to the given path on the native target and offer it as a browser download on the wasm-gc target.

Source: Bevy v0.20.1 `crates/bevy_render/src/view/window/screenshot.rs:145`.

Bridge ops: none (host-free); bridge gaps: `canvas2d-to-blob`, `download-blob`.

#### Scenario: Acceptance

- **GIVEN** an observer from save_to_disk with path shot.png
- **WHEN** a screenshot is captured
- **THEN** a PNG file of the window size exists at shot.png on native

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-130 fails
