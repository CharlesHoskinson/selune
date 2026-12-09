# Hearth 3D: Anti-aliasing

## ADDED Requirements

### Requirement: HTD-123 Anti-alias plugin group

When the anti-alias plugin is added, the Hearth anti-aliasing module shall register the FXAA, SMAA, TAA and contrast adaptive sharpening plugins, and the DLSS plugin where the dlss feature is on and force_disable_dlss is off.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/lib.rs:23`, `crates/bevy_anti_alias/src/lib.rs:27`, `crates/bevy_anti_alias/src/lib.rs:32`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the anti-alias plugin
- **WHEN** plugins are listed
- **THEN** the FXAA, SMAA, TAA and CAS plugins are present

#### Scenario: DLSS gate

- **GIVEN** an app built with the dlss and force_disable_dlss features both on
- **WHEN** plugins are listed
- **THEN** the DLSS plugin is absent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build without SMAA
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-123 fails

### Requirement: HTD-124 FXAA defaults and sensitivity

When FXAA is created with default values, the Hearth anti-aliasing module shall enable it with edge threshold High and minimum edge threshold High, and specialise the FXAA shader with EDGE_THRESH_ and EDGE_THRESH_MIN_ followed by LOW, MEDIUM, HIGH, ULTRA or EXTREME, which select maximum thresholds 0.250, 0.166, 0.125, 0.063 and 0.031 and minimum thresholds 0.0833, 0.0625, 0.0312, 0.0156 and 0.0078.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/fxaa/mod.rs:39`, `crates/bevy_anti_alias/src/fxaa/mod.rs:74`, `crates/bevy_anti_alias/src/fxaa/mod.rs:176`, `crates/bevy_anti_alias/src/fxaa/fxaa.wesl:21`, `crates/bevy_anti_alias/src/fxaa/fxaa.wesl:37`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default FXAA component
- **WHEN** its pipeline is specialised
- **THEN** the shader definitions are EDGE_THRESH_HIGH and EDGE_THRESH_MIN_HIGH

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that defaults to MEDIUM
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-124 fails

### Requirement: HTD-125 FXAA pass

While a 2D or 3D camera holds an FXAA component with enabled set, the Hearth anti-aliasing module shall run one full-screen FXAA pass from the post-process source to the post-process destination in the post-process set after tonemapping.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/fxaa/mod.rs:105`, `crates/bevy_anti_alias/src/fxaa/mod.rs:109`, `crates/bevy_anti_alias/src/fxaa/mod.rs:200`, `crates/bevy_anti_alias/src/fxaa/node.rs:13`, `crates/bevy_anti_alias/src/fxaa/node.rs:22`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with FXAA and a hard black-white edge
- **WHEN** the frame renders
- **THEN** edge pixels hold intermediate values

#### Scenario: Disabled

- **GIVEN** a camera with an FXAA component whose enabled is false
- **WHEN** the frame renders
- **THEN** no FXAA pass runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that runs FXAA before tonemapping
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-125 fails

### Requirement: HTD-126 SMAA

While a 2D or 3D camera holds an SMAA component, the Hearth anti-aliasing module shall run edge detection, blending weight calculation and neighbourhood blending after tonemapping at the preset quality, High by default, with diagonal and corner detection off for Low and Medium, using the area and search lookup textures where the smaa_luts feature is on and a 1x1 placeholder texture otherwise.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/smaa/mod.rs:107`, `crates/bevy_anti_alias/src/smaa/mod.rs:294`, `crates/bevy_anti_alias/src/smaa/mod.rs:322`, `crates/bevy_anti_alias/src/smaa/mod.rs:379`, `crates/bevy_anti_alias/src/smaa/mod.rs:825`, `crates/bevy_anti_alias/src/smaa/mod.rs:843`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-06, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with a default SMAA component and the smaa_luts feature on
- **WHEN** the frame renders
- **THEN** three SMAA passes run with the SMAA_PRESET_HIGH definition

#### Scenario: Low preset

- **GIVEN** an SMAA component with preset Low
- **WHEN** its pipelines are specialised
- **THEN** the definitions include SMAA_PRESET_LOW, SMAA_DISABLE_DIAG_DETECTION and SMAA_DISABLE_CORNER_DETECTION

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips blending weights
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-126 fails

### Requirement: HTD-127 Temporal anti-aliasing

Where the render backend is not WebGL2, while an active 3D camera holds TAA, the Hearth anti-aliasing module shall jitter the projection by the 8-entry Halton (2, 3) sequence by frame count and, with MSAA off, in early post-processing blend the frame into the motion-vector reprojected history clipped by 3x3 YCoCg variance, weighting it by 1 over history confidence clamped to 0.015 to 0.1, or 1 for off-screen history and on reset frames (reset defaults true and clears after extraction).

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/taa/mod.rs:72`, `crates/bevy_anti_alias/src/taa/mod.rs:115`, `crates/bevy_anti_alias/src/taa/mod.rs:126`, `crates/bevy_anti_alias/src/taa/mod.rs:136`, `crates/bevy_anti_alias/src/taa/mod.rs:330`, `crates/bevy_anti_alias/src/taa/mod.rs:353`, `crates/bevy_anti_alias/src/taa/taa.wesl:142`, `crates/bevy_anti_alias/src/taa/taa.wesl:177`, `crates/bevy_anti_alias/src/taa/taa.wesl:180`, `crates/bevy_anti_alias/src/taa/taa.wesl:191`.

Known Bevy quirk: bevy_anti_alias has no webgl cfg gate for TAA; Bevy marks TAA as not supported by WebGL and its examples add the TAA component only on WebGPU or native builds, while the prepass depth copy TAA reads fails on WebGL2 (issue 9710), `Cargo.toml:1295`, `examples/3d/skybox.rs:76`, `crates/bevy_core_pipeline/src/prepass/node.rs:248`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-02, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with a default TAA component, MSAA off and a static scene
- **WHEN** 8 frames render
- **THEN** the first frame uses the RESET pipeline, later frames read the history texture and the edges converge

#### Scenario: Requested reset

- **GIVEN** a camera whose TAA component has reset set to true on frame 5
- **WHEN** frame 5 renders
- **THEN** that frame ignores the history and reset is false again on frame 6

#### Scenario: WebGL2

- **GIVEN** a 3D camera holding temporal anti-aliasing with MSAA off on the WebGL2 path
- **WHEN** the frame renders
- **THEN** no TAA pass runs and the projection is not jittered

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that never reads history
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-127 fails

### Requirement: HTD-128 TAA with MSAA

If a camera with temporal anti-aliasing has MSAA on and the render backend is not WebGL2, then the Hearth anti-aliasing module shall log the warning that temporal anti-aliasing requires MSAA to be disabled on each frame and skip the TAA pass but keep jittering the projection.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/taa/mod.rs:136`, `crates/bevy_anti_alias/src/taa/mod.rs:152`, `crates/bevy_anti_alias/src/taa/mod.rs:353`, `crates/bevy_render/src/view/mod.rs:1222`.

Known Bevy quirk: the jitter system filters only on the TAA component, camera and prepass markers, not on MSAA, and the view uniform applies any temporal jitter without an MSAA check, so an MSAA camera with TAA is jittered with no TAA pass to resolve it, `crates/bevy_anti_alias/src/taa/mod.rs:355`, `crates/bevy_render/src/view/mod.rs:1221`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-07, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with TAA and 4x MSAA
- **WHEN** 3 frames render
- **THEN** a warning is logged on each frame, no TAA pass runs and the projection jitter offset follows the Halton sequence

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that runs TAA
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-128 fails

### Requirement: HTD-129 Contrast adaptive sharpening

While a 2D or 3D camera holds contrast adaptive sharpening with enabled set and a non-zero strength, the Hearth anti-aliasing module shall sharpen the view target after FXAA and SMAA in the post-process set with the strength clamped to 0 to 1, 0.6 by default, and add the RCAS denoise step for components with denoise on, which is off by default.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/contrast_adaptive_sharpening/mod.rs:56`, `crates/bevy_anti_alias/src/contrast_adaptive_sharpening/mod.rs:87`, `crates/bevy_anti_alias/src/contrast_adaptive_sharpening/mod.rs:122`, `crates/bevy_anti_alias/src/contrast_adaptive_sharpening/mod.rs:207`, `crates/bevy_anti_alias/src/contrast_adaptive_sharpening/node.rs:16`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with default CAS
- **WHEN** its uniform is built
- **THEN** the strength is 0.6 and denoise is off

#### Scenario: Clamp and zero

- **GIVEN** CAS components with strength 2.0 and with strength 0
- **WHEN** they are extracted
- **THEN** the first gives a uniform strength of 1.0 and the second is not extracted, so no CAS pass runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default strength of 1.0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-129 fails

### Requirement: HTD-130 DLSS super resolution and ray reconstruction

Where the native-only dlss feature is on (default off, with a user-supplied, unbundled NVIDIA NGX SDK) and DLSS super resolution is supported, while an active HDR perspective camera holds a DLSS component, the Hearth anti-aliasing module shall render the main pass at the resolution DLSS picks for the performance mode, Auto by default, and in early post-processing upscale it by DLSS super resolution, or ray reconstruction where supported, to the camera viewport size, using the DLSS project id.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/dlss/mod.rs:140`, `crates/bevy_anti_alias/src/dlss/mod.rs:204`, `crates/bevy_anti_alias/src/dlss/extract.rs:21`, `crates/bevy_anti_alias/src/dlss/mod.rs:388`, `crates/bevy_anti_alias/src/dlss/prepare.rs:70`, `crates/bevy_anti_alias/src/dlss/prepare.rs:100`, `crates/bevy_anti_alias/src/dlss/node.rs:21`, `crates/bevy_anti_alias/Cargo.toml:16`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: on wasm-gc this behaviour is parity exception EXC-HTD-002, accepted by council ruling Q1/EXC-HTD-002: no DLSS pass runs there and the other anti-aliasing components stay in effect (HTD-131), with TAA off on the WebGL2 path (HTD-127); the requirement holds on native builds with the dlss feature (ruling Q6b).

#### Scenario: Acceptance

- **GIVEN** a native build with the dlss feature and a user-supplied NGX SDK, and a camera with DLSS super resolution on a supported device
- **WHEN** the frame renders
- **THEN** the main pass renders below the viewport size and the output matches the camera viewport size

#### Scenario: Orthographic camera

- **GIVEN** an HDR camera with an orthographic projection and a DLSS component
- **WHEN** the frame is extracted
- **THEN** the DLSS component is not extracted and no DLSS pass runs

#### Scenario: Default build

- **GIVEN** a Hearth build with default features
- **WHEN** the anti-alias plugins are listed
- **THEN** the DLSS plugin is absent and no NGX library is loaded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that renders at the low resolution
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-130 fails

### Requirement: HTD-131 DLSS support detection

If a DLSS kind is unavailable to a camera because the device lacks it, the DLSS SDK cannot be created, the camera's DLSS context cannot be created or its DLSS render fails, then the Hearth anti-aliasing module shall run no DLSS pass of that kind for that camera, without a panic, logging one error naming the camera per render failure, leaving its other anti-aliasing in effect, with each DLSS supported resource present only for a kind the device supports with super resolution and a created SDK.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/dlss/mod.rs:140`, `crates/bevy_anti_alias/src/dlss/mod.rs:151`, `crates/bevy_anti_alias/src/dlss/mod.rs:163`, `crates/bevy_anti_alias/src/dlss/mod.rs:169`, `crates/bevy_anti_alias/src/dlss/mod.rs:393`, `crates/bevy_anti_alias/src/dlss/mod.rs:398`.

Deviation from Bevy v0.20.1: Bevy registers the ray reconstruction extract and prepare systems whenever super resolution is supported, so a ray reconstruction camera on a device without ray reconstruction panics with "Failed to create DlssRenderContext"; Hearth gates them on ray reconstruction support (council Q6d/D01), citing `crates/bevy_anti_alias/src/dlss/mod.rs:179`, `crates/bevy_anti_alias/src/dlss/mod.rs:186` and `crates/bevy_anti_alias/src/dlss/prepare.rs:98`.

Deviation from Bevy v0.20.1: Bevy terminates the process when a supported device fails to create a camera's DLSS context; Hearth skips DLSS for that camera that frame, so it renders at full resolution with no DLSS pass (Q5-rule, terminates the process), citing `crates/bevy_anti_alias/src/dlss/prepare.rs:98`.

Deviation from Bevy v0.20.1: Bevy terminates the process when a DLSS super resolution or ray reconstruction render fails; Hearth logs one error naming the camera and skips the DLSS pass for that camera that frame, and the app keeps running (Q5-rule, lead ruling), citing `crates/bevy_anti_alias/src/dlss/node.rs:65` and `crates/bevy_anti_alias/src/dlss/node.rs:135`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-15, BG-16 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a device without DLSS support
- **WHEN** the app starts
- **THEN** the supported resources are absent and no DLSS pass runs

#### Scenario: Ray reconstruction unsupported

- **GIVEN** a device that supports DLSS super resolution but not ray reconstruction
- **WHEN** the app starts
- **THEN** DlssSuperResolutionSupported is present and DlssRayReconstructionSupported is absent

#### Scenario: Ray reconstruction camera without support

- **GIVEN** a device that supports DLSS super resolution but not ray reconstruction, one camera holding a ray reconstruction DLSS component and one holding a super resolution DLSS component
- **WHEN** the frame renders
- **THEN** the ray reconstruction camera gets no ray reconstruction pass and no panic, and the super resolution camera is still upscaled

#### Scenario: No-DLSS fallback

- **GIVEN** a wasm-gc build on the WebGL2 path and a camera holding a DLSS component and contrast adaptive sharpening
- **WHEN** the frame renders
- **THEN** no DLSS pass runs and the contrast adaptive sharpening pass runs

#### Scenario: Context creation failure

- **GIVEN** a supported device and a camera with a super resolution DLSS component whose DLSS context creation fails
- **WHEN** the frame renders
- **THEN** the camera renders at full resolution with no DLSS pass and the app keeps running

#### Scenario: Render failure

- **GIVEN** a supported device and a camera with a DLSS component whose DLSS render fails on frame 3
- **WHEN** frame 3 renders
- **THEN** one error naming the camera is logged, no DLSS pass runs for that camera on that frame and the app keeps running

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that panics
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-131 fails
