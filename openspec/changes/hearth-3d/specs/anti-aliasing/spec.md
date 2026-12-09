# Hearth 3D: Anti-aliasing

## ADDED Requirements

### Requirement: HTD-123 Anti-alias plugin group

When the anti-alias plugin is added, the Hearth anti-aliasing module shall register the FXAA, SMAA, TAA and contrast adaptive sharpening plugins, and the DLSS plugin where the dlss feature is on and force_disable_dlss is off.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/lib.rs:22`, `crates/bevy_anti_alias/src/lib.rs:26`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the anti-alias plugin
- **WHEN** plugins are listed
- **THEN** the FXAA, SMAA, TAA and CAS plugins are present

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build without SMAA
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-123 fails

### Requirement: HTD-124 FXAA defaults and sensitivity

When FXAA is created with default values, the Hearth anti-aliasing module shall enable it with edge threshold High and minimum edge threshold High, and map the sensitivities Low, Medium, High, Ultra and Extreme to the shader definitions LOW, MEDIUM, HIGH, ULTRA and EXTREME.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/fxaa/mod.rs:30`, `crates/bevy_anti_alias/src/fxaa/mod.rs:39`, `crates/bevy_anti_alias/src/fxaa/mod.rs:73`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default FXAA component
- **WHEN** its pipeline key is built
- **THEN** both thresholds are HIGH

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that defaults to MEDIUM
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-124 fails

### Requirement: HTD-125 FXAA pass

While a camera holds an enabled FXAA component, the Hearth anti-aliasing module shall run one full-screen FXAA pass on the view target after tonemapping.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/fxaa/mod.rs:86`, `crates/bevy_anti_alias/src/fxaa/node.rs:13`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with FXAA and a hard black-white edge
- **WHEN** the frame renders
- **THEN** edge pixels hold intermediate values

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that runs FXAA before tonemapping
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-125 fails

### Requirement: HTD-126 SMAA

While a camera holds an SMAA component, the Hearth anti-aliasing module shall run edge detection, blending weight calculation with the area and search lookup textures, and neighbourhood blending at the preset quality, High by default.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/smaa/mod.rs:78`, `crates/bevy_anti_alias/src/smaa/mod.rs:93`, `crates/bevy_anti_alias/src/smaa/mod.rs:107`, `crates/bevy_anti_alias/src/smaa/mod.rs:843`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-06, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with a default SMAA component
- **WHEN** the frame renders
- **THEN** three SMAA passes run with the High preset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips blending weights
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-126 fails

### Requirement: HTD-127 Temporal anti-aliasing

While a camera holds temporal anti-aliasing with MSAA off, the Hearth anti-aliasing module shall jitter the projection, blend the current frame with the reprojected history by motion vectors, and discard the history on the first frame and on frames with reset set.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/taa/mod.rs:47`, `crates/bevy_anti_alias/src/taa/mod.rs:113`, `crates/bevy_anti_alias/src/taa/mod.rs:126`, `crates/bevy_anti_alias/src/taa/mod.rs:136`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-02, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with TAA, MSAA off and a static scene
- **WHEN** 8 frames render
- **THEN** the edges converge and the history texture is used from frame 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that never reads history
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-127 fails

### Requirement: HTD-128 TAA with MSAA

If a camera with temporal anti-aliasing has MSAA on, then the Hearth anti-aliasing module shall log a warning that TAA requires MSAA off and skip the TAA pass.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/taa/mod.rs:152`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-07, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with TAA and 4x MSAA
- **WHEN** the frame renders
- **THEN** one warning is logged and no TAA pass runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that runs TAA
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-128 fails

### Requirement: HTD-129 Contrast adaptive sharpening

While a camera holds enabled contrast adaptive sharpening, the Hearth anti-aliasing module shall sharpen the view target with the configured strength, 0.6 by default, with a denoise step for components that have denoise on.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/contrast_adaptive_sharpening/mod.rs:39`, `crates/bevy_anti_alias/src/contrast_adaptive_sharpening/mod.rs:56`, `crates/bevy_anti_alias/src/contrast_adaptive_sharpening/node.rs:16`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with default CAS
- **WHEN** its uniform is built
- **THEN** the strength is 0.6 and denoise is off

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default strength of 1.0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-129 fails

### Requirement: HTD-130 DLSS super resolution and ray reconstruction

Where the dlss feature is on and the device supports DLSS, while a camera holds a DLSS component, the Hearth anti-aliasing module shall upscale the frame with DLSS super resolution or ray reconstruction at the selected performance mode using the project id.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/dlss/mod.rs:5`, `crates/bevy_anti_alias/src/dlss/mod.rs:132`, `crates/bevy_anti_alias/src/dlss/mod.rs:205`, `crates/bevy_anti_alias/src/dlss/node.rs:21`, `crates/bevy_anti_alias/src/dlss/node.rs:71`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15, BG-16 (groups and gaps are defined in design.md).

Target note: on wasm-gc this behaviour is listed as parity exception EXC-HTD-002 (awaiting owner sign-off); the requirement holds on native.

#### Scenario: Acceptance

- **GIVEN** a camera with DLSS super resolution on a supported native device
- **WHEN** the frame renders
- **THEN** the output is upscaled to the window size

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that renders at the low resolution
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-130 fails

### Requirement: HTD-131 DLSS support detection

If the device does not support DLSS, then the Hearth anti-aliasing module shall leave the DLSS supported resources absent and run no DLSS pass for cameras that hold a DLSS component.

Source: Bevy v0.20.1 `crates/bevy_anti_alias/src/dlss/mod.rs:60`, `crates/bevy_anti_alias/src/dlss/mod.rs:393`, `crates/bevy_anti_alias/src/dlss/mod.rs:398`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-15, BG-16 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a device without DLSS support
- **WHEN** the app starts
- **THEN** the supported resources are absent and no DLSS pass runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that panics
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-131 fails
