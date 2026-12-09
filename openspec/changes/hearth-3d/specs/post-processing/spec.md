# Hearth 3D: Post-processing

## ADDED Requirements

### Requirement: HTD-132 Post-process plugin group

When the post-process plugin is added, the Hearth post-process module shall register the MSAA writeback, bloom, motion blur, depth of field and effect stack plugins, and leave auto exposure to its own plugin.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/lib.rs:27`, `crates/bevy_post_process/src/lib.rs:31`, `crates/bevy_internal/src/default_plugins.rs:61`.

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

The Hearth post-process module shall provide bloom presets NATURAL with intensity 0.15, low-frequency boost 0.7, boost curvature 0.95, high-pass frequency 1.0, threshold 0, energy-conserving composite, maximum mip dimension 512 and scale (1, 1), ANAMORPHIC as NATURAL with maximum mip dimension 1024 and scale (4, 1), OLD_SCHOOL with intensity 0.05, threshold 0.6, threshold softness 0.2 and additive composite, and SCREEN_BLUR with intensity 1.0, low-frequency boost 0, boost curvature 0 and high-pass frequency 1/3, with NATURAL as the default.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/bloom/settings.rs:127`, `crates/bevy_post_process/src/bloom/settings.rs:132`, `crates/bevy_post_process/src/bloom/settings.rs:147`, `crates/bevy_post_process/src/bloom/settings.rs:155`, `crates/bevy_post_process/src/bloom/settings.rs:170`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default bloom component
- **WHEN** its fields are read
- **THEN** intensity is 0.15, the composite mode is energy conserving and the maximum mip dimension is 512

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default of OLD_SCHOOL
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-133 fails

#### Scenario: Presets

- **GIVEN** the ANAMORPHIC and SCREEN_BLUR presets
- **WHEN** their fields are read
- **THEN** ANAMORPHIC has maximum mip dimension 1024 and scale (4, 1), and SCREEN_BLUR has high-pass frequency 1/3 and low-frequency boost 0

### Requirement: HTD-134 Bloom mip blend factor

When bloom upsamples mip level m of a chain whose last level is M, the Hearth post-process module shall set the blend constant to (intensity plus boost) times the high-pass factor, where the boost is the low-frequency boost times one minus (1 minus m/M) to the power 1/(1 minus curvature), scaled by one minus intensity in energy-conserving mode, and the high-pass factor is 1 minus ((m/M minus high-pass frequency) / high-pass frequency) clamped to 0 to 1, blending with source factor constant and destination factor one minus constant in energy-conserving mode or one in additive mode.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/bloom/mod.rs:486`, `crates/bevy_post_process/src/bloom/mod.rs:233`, `crates/bevy_post_process/src/bloom/mod.rs:268`, `crates/bevy_post_process/src/bloom/upsampling_pipeline.rs:74`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** NATURAL bloom with 8 mips at mip 7
- **WHEN** the blend factor is computed
- **THEN** it equals 0.15 plus 0.7 times 0.85, which is 0.745, with a high-pass factor of 1

#### Scenario: Highest frequency mip

- **GIVEN** NATURAL bloom with 8 mips at mip 0
- **WHEN** the blend factor is computed
- **THEN** it equals 0.15 since the boost is 0 at mip 0, and the upsample blends with constant source and one minus constant destination

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that omits the energy-conserving scale
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-134 fails

#### Scenario: Additive mode

- **GIVEN** OLD_SCHOOL bloom with 8 mips at mip 7
- **WHEN** the blend factor is computed
- **THEN** the boost is the full low-frequency boost 0.7 without the one minus intensity scale, and the upsample blends with constant source and one destination

### Requirement: HTD-135 Bloom pass

While an active camera with HDR on and a nonzero viewport holds bloom with nonzero intensity, the Hearth post-process module shall downsample the view into a mip chain of max(floor of log2 of the maximum mip dimension, 2) minus 1 levels whose first level is the view size scaled to a height equal to the maximum mip dimension, rounded and at least 1, apply the soft threshold prefilter in the first downsample for a threshold above 0 only, and upsample and blend the chain back onto the view before tonemapping.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/bloom/settings.rs:227`, `crates/bevy_post_process/src/bloom/mod.rs:115`, `crates/bevy_post_process/src/bloom/mod.rs:326`, `crates/bevy_post_process/src/bloom/downsampling_pipeline.rs:156`, `crates/bevy_post_process/src/bloom/mod.rs:79`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-05, BG-08, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an HDR camera with bloom and one bright pixel
- **WHEN** the frame renders
- **THEN** neighbouring pixels gain light

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that skips upsampling
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-135 fails

#### Scenario: Zero intensity

- **GIVEN** an HDR camera with bloom intensity 0
- **WHEN** the frame renders
- **THEN** no bloom pass runs and the view is unchanged

#### Scenario: Mip count

- **GIVEN** bloom with the default maximum mip dimension of 512 on a 1920 by 1080 view
- **WHEN** bloom textures are prepared
- **THEN** the chain has 8 mips and the first level is 910 by 512

### Requirement: HTD-136 Bloom textures on WebGL2

Where the render backend is WebGL2 (a wasm32 build with the webgl feature and without the webgpu feature), the Hearth post-process module shall store each bloom mip level in its own single-level texture whose size is the first level size shifted right by the mip index with a minimum of 1, because WebGL2 cannot bind single mip levels for sampling.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/bloom/mod.rs:287`, `crates/bevy_post_process/src/bloom/mod.rs:305`, `crates/bevy_post_process/src/bloom/mod.rs:354`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE, OP-CAPS; bridge gaps: BG-05, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an HDR camera with bloom on the WebGL2 path
- **WHEN** bloom textures are prepared
- **THEN** one texture exists per mip level, each with one mip level

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that binds mip views of one texture
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-136 fails

### Requirement: HTD-137 Auto exposure defaults

When auto exposure is created with default values, the Hearth post-process module shall use an exposure range of -8 to 8 EV, a histogram filter of 0.10 to 0.90, a brighten speed of 3, a darken speed of 1, an exponential transition distance of 1.5, the default metering mask handle and the default compensation curve handle, which the auto exposure plugin binds to a flat curve at 0.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/auto_exposure/settings.rs:31`, `crates/bevy_post_process/src/auto_exposure/settings.rs:94`, `crates/bevy_post_process/src/auto_exposure/mod.rs:56`, `crates/bevy_post_process/src/auto_exposure/compensation_curve.rs:57`.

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

Where the render backend is not WebGL2, while a 3D camera holds auto exposure and the auto exposure plugin is added, the Hearth post-process module shall each frame build a 64-bin log-luminance histogram of the view weighted by the metering mask, average the bins inside the filter range, take the target exposure as the compensation curve value minus that average, and move the exposure toward the target by at most the brighten or darken speed times the frame time, slowing exponentially within the transition distance.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/auto_exposure/mod.rs:80`, `crates/bevy_post_process/src/auto_exposure/pipeline.rs:48`, `crates/bevy_post_process/src/auto_exposure/auto_exposure.wesl:65`, `crates/bevy_post_process/src/auto_exposure/auto_exposure.wesl:143`, `crates/bevy_post_process/src/auto_exposure/auto_exposure.wesl:180`, `crates/bevy_post_process/src/auto_exposure/settings.rs:26`.

Known Bevy quirk: Bevy has no webgl cfg gate for auto exposure; it documents that auto exposure needs compute shaders and is not compatible with WebGL2, and the pass returns early while its compute pipelines are not ready, `crates/bevy_post_process/src/auto_exposure/settings.rs:26`, `crates/bevy_post_process/src/auto_exposure/mod.rs:148`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-12, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with auto exposure that cuts from a dark to a bright scene
- **WHEN** frames render
- **THEN** the exposure decreases toward the target over several frames, by at most 3 stops per second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that jumps in one frame
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-138 fails

#### Scenario: Empty filter window

- **GIVEN** a view whose pixels all fall below the exposure range
- **WHEN** the average pass runs
- **THEN** the average equals the minimum log luminance of the range

#### Scenario: WebGL2

- **GIVEN** a camera with auto exposure on the WebGL2 path
- **WHEN** frames render
- **THEN** no auto exposure pass runs and the exposure is not adjusted

### Requirement: HTD-139 Compensation curve construction

When an auto exposure compensation curve is built from a cubic curve generator, the Hearth post-process module shall take the log-luminance range from the x of the curve start and end, sample each segment at 64 evenly spaced parameters, linearly fill a 256-entry lookup table across that range, record the minimum and maximum compensation in the table, and store the table as 8-bit values normalised to that compensation range, with every entry 0 for a zero compensation range.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/auto_exposure/compensation_curve.rs:16`, `crates/bevy_post_process/src/auto_exposure/compensation_curve.rs:70`, `crates/bevy_post_process/src/auto_exposure/compensation_curve.rs:110`, `crates/bevy_post_process/src/auto_exposure/compensation_curve.rs:125`, `crates/bevy_post_process/src/auto_exposure/compensation_curve.rs:162`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a linear curve from (-8, -2) to (8, 2)
- **WHEN** the curve is built
- **THEN** min log luminance is -8, max is 8 and compensation spans -2 to 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that samples 16 times
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-139 fails

#### Scenario: Flat curve

- **GIVEN** a linear curve from (-8, 1) to (8, 1)
- **WHEN** the curve is built
- **THEN** minimum and maximum compensation are both 1 and every table entry is 0

### Requirement: HTD-140 Compensation curve errors

If a compensation curve generator fails to produce a curve, a segment start differs from the previous segment end, or a sampled x is less than the previous sampled x, then the Hearth post-process module shall reject the build with InvalidCurve, DiscontinuityFound or NotMonotonic respectively.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/auto_exposure/compensation_curve.rs:45`, `crates/bevy_post_process/src/auto_exposure/compensation_curve.rs:106`, `crates/bevy_post_process/src/auto_exposure/compensation_curve.rs:121`, `crates/bevy_post_process/src/auto_exposure/compensation_curve.rs:128`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a curve whose x decreases in one segment
- **WHEN** it is built
- **THEN** it fails with NotMonotonic

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that accepts it
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-140 fails

#### Scenario: Invalid generator

- **GIVEN** a cubic generator that cannot produce a curve
- **WHEN** it is built
- **THEN** it fails with InvalidCurve

### Requirement: HTD-141 Depth of field defaults

When depth of field is created with default values, the Hearth post-process module shall use Gaussian mode, a focal distance of 10, the physical camera default aperture of 1.0 f-stops and sensor height of 0.01866, a maximum circle of confusion diameter of 64 and an infinite maximum depth.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/dof/mod.rs:137`, `crates/bevy_post_process/src/dof/mod.rs:309`, `crates/bevy_camera/src/camera.rs:317`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default depth of field component
- **WHEN** its fields are read
- **THEN** the mode is Gaussian, the focal distance is 10, the aperture is 1.0 and the sensor height is 0.01866

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default mode of Bokeh
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-141 fails

### Requirement: HTD-142 Focal length from sensor and field of view

When the depth of field focal length is computed, the Hearth post-process module shall return half the sensor height divided by the tangent of half the vertical field of view.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/dof/mod.rs:712`, `crates/bevy_post_process/src/dof/mod.rs:688`.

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

Where the render backend is not WebGL2, while a 3D camera with a perspective projection holds depth of field, the Hearth post-process module shall blur each pixel by its circle of confusion diameter, the focal length squared over sensor height times aperture, times the absolute difference of depth and focal distance over depth times the focal distance minus focal length floored at machine epsilon, times the framebuffer height, clamped to 0 and the maximum diameter with depth capped at the maximum depth, using a horizontal then a vertical Gaussian pass in Gaussian mode or two bokeh passes with an auxiliary texture in Bokeh mode.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/dof/mod.rs:665`, `crates/bevy_post_process/src/dof/mod.rs:697`, `crates/bevy_post_process/src/dof/dof.wesl:115`, `crates/bevy_post_process/src/dof/mod.rs:470`, `crates/bevy_post_process/src/dof/mod.rs:764`, `crates/bevy_post_process/src/dof/mod.rs:669`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-02, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a perspective camera in Gaussian mode focused at 10 and a cube at 30
- **WHEN** the frame renders
- **THEN** the cube is blurred and an object at 10 is sharp

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that blurs the focal plane
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-143 fails

#### Scenario: Orthographic camera

- **GIVEN** an orthographic camera holding depth of field
- **WHEN** the frame renders
- **THEN** no depth of field pass runs

#### Scenario: WebGL2

- **GIVEN** a perspective camera holding depth of field on the WebGL2 path
- **WHEN** the frame renders
- **THEN** no depth of field pass runs

### Requirement: HTD-144 Motion blur

While a 3D camera holds motion blur with samples above 0 and a shutter angle above 0, the Hearth post-process module shall replace each pixel that moved at least one pixel with the weighted average of 2 times samples jittered taps spread along its motion vector scaled by the shutter angle, skipping off-screen taps and taps whose motion cannot reach the pixel, with defaults shutter angle 0.5 and samples 1.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/motion_blur/mod.rs:75`, `crates/bevy_post_process/src/motion_blur/mod.rs:109`, `crates/bevy_post_process/src/motion_blur/mod.rs:204`, `crates/bevy_post_process/src/motion_blur/motion_blur.wesl:68`, `crates/bevy_post_process/src/motion_blur/motion_blur.wesl:137`.

Known Bevy quirk: the samples field documents 2 times samples plus 1 taps, but the shader loop runs i from minus samples to samples minus 1, taking 2 times samples taps at offsets 0.5 times the exposure vector times (i plus noise) over samples, `crates/bevy_post_process/src/motion_blur/mod.rs:102`, `crates/bevy_post_process/src/motion_blur/motion_blur.wesl:68`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-02, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default motion blur component
- **WHEN** its fields are read
- **THEN** the shutter angle is 0.5 and samples is 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default shutter angle of 1.0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-144 fails

#### Scenario: Disabled

- **GIVEN** a camera with motion blur samples 0
- **WHEN** the frame renders
- **THEN** no motion blur pass runs

#### Scenario: Sub-pixel motion

- **GIVEN** a pixel whose motion vector is under one pixel
- **WHEN** the motion blur pass runs
- **THEN** the pixel keeps its base colour

#### Scenario: Tap count

- **GIVEN** motion blur with samples 3 on a pixel that moved 10 pixels
- **WHEN** the motion blur pass runs
- **THEN** it takes 6 taps for i from -3 through 2, and no tap for i equal to 3

### Requirement: HTD-145 MSAA writeback

When a camera with more than 1 MSAA sample renders with MSAA writeback Always, or with MSAA writeback Auto and either clear colour None or no viewport and a lower-ordered camera writing the same main texture, the Hearth post-process module shall blit the main texture into the multisampled texture before the main pass.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/msaa_writeback.rs:33`, `crates/bevy_post_process/src/msaa_writeback.rs:38`, `crates/bevy_post_process/src/msaa_writeback.rs:111`, `crates/bevy_post_process/src/msaa_writeback.rs:121`, `crates/bevy_post_process/src/msaa_writeback.rs:138`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-07, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** two cameras with 4x MSAA and one target, ordered 0 and 1, no viewports and the default Auto writeback
- **WHEN** camera 1 renders
- **THEN** its multisampled texture starts with camera 0 output

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that clears it
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-145 fails

#### Scenario: Viewport camera

- **GIVEN** camera 1 with a viewport, the default clear colour and Auto writeback
- **WHEN** camera 1 renders
- **THEN** no writeback runs

#### Scenario: MSAA off

- **GIVEN** two cameras on one target with MSAA off and Always writeback
- **WHEN** camera 1 renders
- **THEN** no writeback runs

### Requirement: HTD-146 Vignette

While a camera holds a vignette with intensity above 0.0001, the Hearth post-process module shall mix each pixel toward the vignette colour by the intensity, capped at 1, times one minus the factor (1 minus the squared distance from the centre, corrected for aspect, roundness and edge compensation, over the radius floored at 0.000001, clamped to 0 to 1, raised to the smoothness floored at 0), with defaults intensity 1.0, radius 0.75, smoothness 5.0, roundness 1.0, edge compensation 1.0, black colour and centre (0.5, 0.5).

Source: Bevy v0.20.1 `crates/bevy_post_process/src/effect_stack/vignette.rs:77`, `crates/bevy_post_process/src/effect_stack/vignette.rs:100`, `crates/bevy_post_process/src/effect_stack/mod.rs:429`, `crates/bevy_post_process/src/effect_stack/vignette.wesl:69`, `crates/bevy_post_process/src/effect_stack/vignette.wesl:75`, `crates/bevy_post_process/src/effect_stack/vignette.wesl:52`.

Known Bevy quirk: the vignette colour is uploaded sRGB-encoded and mixed with the linear scene colour, and roundness is clamped to 0.000001 to 2 minus 0.000001, `crates/bevy_post_process/src/effect_stack/mod.rs:440`, `crates/bevy_post_process/src/effect_stack/mod.rs:436`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default vignette on a white image
- **WHEN** the frame renders
- **THEN** the centre stays white and the corners are darker

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default radius of 0.5
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-146 fails

#### Scenario: Negligible intensity

- **GIVEN** a vignette with intensity 0.00005
- **WHEN** the frame renders
- **THEN** the vignette is not extracted and the image is unchanged

### Requirement: HTD-147 Chromatic aberration

While a camera holds chromatic aberration with intensity above 0.0001, the Hearth post-process module shall replace each pixel with the lookup-weighted average of up to max samples taps, one per texel, along the line from the pixel toward the screen centre over the intensity fraction, using a default 3 by 1 red, green, blue lookup texture and passing the pixel through unchanged for a tap count of 1 or less, with defaults intensity 0.02 and max samples 8.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/effect_stack/chromatic_aberration.rs:72`, `crates/bevy_post_process/src/effect_stack/chromatic_aberration.rs:91`, `crates/bevy_post_process/src/effect_stack/chromatic_aberration.wesl:27`, `crates/bevy_post_process/src/effect_stack/chromatic_aberration.wesl:34`, `crates/bevy_post_process/src/effect_stack/mod.rs:135`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default chromatic aberration component
- **WHEN** its fields are read
- **THEN** intensity is 0.02 and max samples is 8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default of 16 samples
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-147 fails

#### Scenario: Screen centre

- **GIVEN** a pixel at the screen centre with default chromatic aberration
- **WHEN** the frame renders
- **THEN** the pixel is unchanged since its tap line has zero length

### Requirement: HTD-148 Lens distortion

While a camera holds lens distortion with absolute intensity above 0.0001, the Hearth post-process module shall sample each pixel from the coordinate moved radially from the centre to r times (1 plus (k1 plus k2 r squared) r squared), with k1 the intensity times the multiplier-weighted direction and k2 equal to k1 times intensity times edge curvature, divided by the scale floored at 0.000001 and clamped to the screen, with defaults intensity 0.5, scale 1.0, multiplier (1, 1), centre (0.5, 0.5) and edge curvature 0.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/effect_stack/lens_distortion.rs:70`, `crates/bevy_post_process/src/effect_stack/lens_distortion.rs:91`, `crates/bevy_post_process/src/effect_stack/lens_distortion.wesl:37`, `crates/bevy_post_process/src/effect_stack/lens_distortion.wesl:46`, `crates/bevy_post_process/src/effect_stack/mod.rs:449`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a default lens distortion component
- **WHEN** its fields are read
- **THEN** intensity is 0.5, scale is 1.0 and the centre is (0.5, 0.5)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a default intensity of 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-148 fails

#### Scenario: Centre pixel

- **GIVEN** default lens distortion
- **WHEN** the pixel at the centre is sampled
- **THEN** it samples its own coordinate

### Requirement: HTD-149 Effect stack pass

While a camera holds an extracted vignette, chromatic aberration or lens distortion component, the Hearth post-process module shall apply lens distortion, then chromatic aberration at the distorted coordinate, then vignette at the undistorted coordinate in one fullscreen pass after depth of field in 3D or bloom in 2D and before tonemapping, binding one dynamic uniform buffer per effect with all-zero uniforms, which pass the pixel through, for absent effects and writing alpha 1.

Source: Bevy v0.20.1 `crates/bevy_post_process/src/effect_stack/mod.rs:168`, `crates/bevy_post_process/src/effect_stack/mod.rs:243`, `crates/bevy_post_process/src/effect_stack/mod.rs:405`, `crates/bevy_post_process/src/effect_stack/post_process.wesl:9`.

Bridge ops: OP-FRAME, OP-PROGRAM, OP-GEOM, OP-TEX, OP-FBO, OP-STATE; bridge gaps: BG-01, BG-15 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a camera with vignette and lens distortion
- **WHEN** the frame renders
- **THEN** one effect stack pass is recorded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that records two passes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-149 fails

#### Scenario: Single effect

- **GIVEN** a camera with only a vignette
- **WHEN** the frame renders
- **THEN** one pass runs with zero-intensity chromatic aberration and lens distortion uniforms that leave the image undistorted, not the component defaults of intensity 0.02 and 0.5

### Requirement: HTD-178 Depth of field disabled on WebGL2

Where the render backend is WebGL2 (a wasm32 build without the webgpu feature), the Hearth post-process module shall extract no depth of field settings, log once at info level that depth of field is disabled because depth textures are not supported, and run no depth of field pass.

Source: Bevy v0.20.1 `crates/bevy_core_pipeline/src/core_3d/mod.rs:17`, `crates/bevy_post_process/src/dof/mod.rs:669`.

Bridge ops: OP-CAPS; bridge gaps: BG-02 (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** a perspective camera holding depth of field on the WebGL2 path
- **WHEN** two frames render
- **THEN** no depth of field pass runs and one info message reports depth of field disabled

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that runs depth of field on WebGL2
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HTD-178 fails

#### Scenario: WebGPU backend

- **GIVEN** a perspective camera holding depth of field in a wasm32 build with the webgpu feature
- **WHEN** the frame renders
- **THEN** the depth of field pass runs
