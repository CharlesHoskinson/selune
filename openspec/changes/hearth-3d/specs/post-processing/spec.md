# Hearth 3D: Post-processing

## ADDED Requirements

### Requirement: HTD-132 Post-process plugin group

When the post-process plugin is added, the Hearth post-process module shall register the MSAA writeback, bloom, motion blur, depth of field and effect stack plugins, and leave auto exposure to its own plugin.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/lib.rs:25`, `crates/bevy_post_process/src/lib.rs:31`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an app with the post-process plugin
- **WHEN** plugins are listed
- **THEN** the five plugins are present and the auto exposure plugin is absent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build without motion blur
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-132 fails

### Requirement: HTD-133 Bloom presets

The Hearth post-process module shall provide bloom presets NATURAL with intensity 0.15 and energy-conserving composite, ANAMORPHIC with scale (4, 1) and twice the maximum mip dimension, OLD_SCHOOL with intensity 0.05, threshold 0.6 and additive composite, and SCREEN_BLUR with intensity 1.0, with NATURAL as the default.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/bloom/settings.rs:132`, `crates/bevy_post_process/src/bloom/settings.rs:147`, `crates/bevy_post_process/src/bloom/settings.rs:155`, `crates/bevy_post_process/src/bloom/settings.rs:170`, `crates/bevy_post_process/src/bloom/settings.rs:185`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default bloom component
- **WHEN** its fields are read
- **THEN** intensity is 0.15 and the composite mode is energy conserving

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default of OLD_SCHOOL
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-133 fails

### Requirement: HTD-134 Bloom mip blend factor

When bloom upsamples a mip level, the Hearth post-process module shall blend it with the factor (intensity plus low-frequency boost) times the high-pass factor, where the boost is scaled by one minus intensity in energy-conserving mode.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/bloom/mod.rs:486`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** NATURAL bloom with 8 mips at mip 0
- **WHEN** the blend factor is computed
- **THEN** it equals 0.15 times the high-pass factor of 1 since the boost is 0 at mip 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that omits the energy-conserving scale
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-134 fails

### Requirement: HTD-135 Bloom pass

While a camera holds bloom with HDR on, the Hearth post-process module shall prefilter by threshold, downsample the view into a mip chain capped at the maximum mip dimension, and upsample and composite the chain back onto the view.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/bloom/mod.rs:44`, `crates/bevy_post_process/src/bloom/mod.rs:88`, `crates/bevy_post_process/src/bloom/mod.rs:115`, `crates/bevy_post_process/src/bloom/settings.rs:32`, `crates/bevy_post_process/src/bloom/mod.rs:278`, `crates/bevy_post_process/src/bloom/downsampling_pipeline.rs:56`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an HDR camera with bloom and one bright pixel
- **WHEN** the frame renders
- **THEN** neighbouring pixels gain light

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips upsampling
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-135 fails

### Requirement: HTD-136 Bloom textures on WebGL2

While running on the WebGL2 path, the Hearth post-process module shall store each bloom mip level in its own texture because WebGL2 cannot bind single mip levels for sampling.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/bloom/mod.rs:286`, `crates/bevy_post_process/src/bloom/mod.rs:287`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-05, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an HDR camera with bloom on the WebGL2 path
- **WHEN** bloom textures are prepared
- **THEN** one texture exists per mip level

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that binds mip views of one texture
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-136 fails

### Requirement: HTD-137 Auto exposure defaults

When auto exposure is created with default values, the Hearth post-process module shall use an exposure range of -8 to 8 EV, a histogram filter of 0.10 to 0.90, a brighten speed of 3, a darken speed of 1 and an exponential transition distance of 1.5.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/auto_exposure/settings.rs:31`, `crates/bevy_post_process/src/auto_exposure/settings.rs:94`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default auto exposure component
- **WHEN** its fields are read
- **THEN** the range is -8 to 8 and the brighten speed is 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default darken speed of 3
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-137 fails

### Requirement: HTD-138 Auto exposure adaptation

While a camera holds auto exposure, the Hearth post-process module shall build a 64-bin luminance histogram of the view each frame, average the filtered bins, apply the compensation curve and move the exposure toward the target at the configured speeds.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/auto_exposure/mod.rs:40`, `crates/bevy_post_process/src/auto_exposure/pipeline.rs:43`, `crates/bevy_post_process/src/auto_exposure/pipeline.rs:48`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with auto exposure that cuts from a dark to a bright scene
- **WHEN** frames render
- **THEN** the exposure decreases toward the target over several frames

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that jumps in one frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-138 fails

### Requirement: HTD-139 Compensation curve construction

When an auto exposure compensation curve is built from a cubic curve, the Hearth post-process module shall sample each segment 64 times into a lookup table spanning the curve's log-luminance range and record its minimum and maximum compensation.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/auto_exposure/compensation_curve.rs:23`, `crates/bevy_post_process/src/auto_exposure/compensation_curve.rs:70`, `crates/bevy_post_process/src/auto_exposure/compensation_curve.rs:102`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a linear curve from (-8, -2) to (8, 2)
- **WHEN** the curve is built
- **THEN** min log luminance is -8, max is 8 and compensation spans -2 to 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that samples 16 times
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-139 fails

### Requirement: HTD-140 Compensation curve errors

If a compensation curve cannot be built, has a gap between segments, or decreases along the x axis, then the Hearth post-process module shall reject it with an invalid-curve, discontinuity or not-monotonic error.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/auto_exposure/compensation_curve.rs:45`, `crates/bevy_post_process/src/auto_exposure/compensation_curve.rs:121`, `crates/bevy_post_process/src/auto_exposure/compensation_curve.rs:128`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a curve whose x decreases in one segment
- **WHEN** it is built
- **THEN** it fails with NotMonotonic

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that accepts it
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-140 fails

### Requirement: HTD-141 Depth of field defaults

When depth of field is created with default values, the Hearth post-process module shall use Gaussian mode, a focal distance of 10, the physical camera default aperture and sensor height, a maximum circle of confusion diameter of 64 and an infinite maximum depth.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/dof/mod.rs:122`, `crates/bevy_post_process/src/dof/mod.rs:309`, `crates/bevy_post_process/src/dof/mod.rs:334`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default depth of field component
- **WHEN** its fields are read
- **THEN** the mode is Gaussian and the focal distance is 10

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default mode of Bokeh
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-141 fails

### Requirement: HTD-142 Focal length from sensor and field of view

When the depth of field focal length is computed, the Hearth post-process module shall return half the sensor height divided by the tangent of half the vertical field of view.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/dof/mod.rs:712`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a sensor height of 0.024 and a field of view of 2 atan(0.5)
- **WHEN** the focal length is computed
- **THEN** it equals 0.024

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses the full field of view
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-142 fails

### Requirement: HTD-143 Depth of field pass

While a camera holds depth of field, the Hearth post-process module shall blur each pixel by its circle of confusion computed from depth, using two separable Gaussian passes in Gaussian mode or two bokeh passes with an auxiliary texture in Bokeh mode.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/dof/mod.rs:70`, `crates/bevy_post_process/src/dof/mod.rs:256`, `crates/bevy_post_process/src/dof/mod.rs:470`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-02, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera in Gaussian mode focused at 10 and a cube at 30
- **WHEN** the frame renders
- **THEN** the cube is blurred and an object at 10 is sharp

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that blurs the focal plane
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-143 fails

### Requirement: HTD-144 Motion blur

While a camera holds motion blur, the Hearth post-process module shall blur each pixel along its motion vector scaled by the shutter angle, 0.5 by default, with the configured sample count, 1 by default.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/motion_blur/mod.rs:76`, `crates/bevy_post_process/src/motion_blur/mod.rs:109`, `crates/bevy_post_process/src/motion_blur/mod.rs:184`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-02, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default motion blur component
- **WHEN** its fields are read
- **THEN** the shutter angle is 0.5 and samples is 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default shutter angle of 1.0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-144 fails

### Requirement: HTD-145 MSAA writeback

When a camera with MSAA writeback applies renders after an earlier camera to the same target, the Hearth post-process module shall blit the target into the multisampled texture before the main pass.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/msaa_writeback.rs:22`, `crates/bevy_post_process/src/msaa_writeback.rs:33`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-07, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two cameras with 4x MSAA and one target, ordered 0 and 1
- **WHEN** camera 1 renders
- **THEN** its multisampled texture starts with camera 0 output

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that clears it
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-145 fails

### Requirement: HTD-146 Vignette

While a camera holds a vignette, the Hearth post-process module shall darken the image toward the vignette colour outside the radius around the centre, with defaults intensity 1.0, radius 0.75, smoothness 5.0, roundness 1.0, black colour and centre (0.5, 0.5).

Source: Bevy v0.20.1 `crates/bevy_post_process/src/effect_stack/vignette.rs:31`, `crates/bevy_post_process/src/effect_stack/vignette.rs:77`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default vignette on a white image
- **WHEN** the frame renders
- **THEN** the centre stays white and the corners are darker

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default radius of 0.5
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-146 fails

### Requirement: HTD-147 Chromatic aberration

While a camera holds chromatic aberration, the Hearth post-process module shall offset colour channels radially by the intensity, 0.02 by default, using up to the configured sample count, 8 by default, through the colour lookup texture.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/effect_stack/chromatic_aberration.rs:46`, `crates/bevy_post_process/src/effect_stack/chromatic_aberration.rs:72`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default chromatic aberration component
- **WHEN** its fields are read
- **THEN** intensity is 0.02 and max samples is 8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default of 16 samples
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-147 fails

### Requirement: HTD-148 Lens distortion

While a camera holds lens distortion, the Hearth post-process module shall warp screen coordinates radially around the centre by the intensity, 0.5 by default, with scale 1.0, unit multiplier and edge curvature 0 by default.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/effect_stack/lens_distortion.rs:24`, `crates/bevy_post_process/src/effect_stack/lens_distortion.rs:70`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default lens distortion component
- **WHEN** its fields are read
- **THEN** intensity is 0.5 and scale is 1.0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default intensity of 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-148 fails

### Requirement: HTD-149 Effect stack pass

While a camera holds a vignette, chromatic aberration or lens distortion component, the Hearth post-process module shall apply those effects in one post-processing pass with one uniform buffer per effect.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/effect_stack/mod.rs:74`, `crates/bevy_post_process/src/effect_stack/mod.rs:80`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with vignette and lens distortion
- **WHEN** the frame renders
- **THEN** one effect stack pass is recorded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that records two passes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-149 fails
