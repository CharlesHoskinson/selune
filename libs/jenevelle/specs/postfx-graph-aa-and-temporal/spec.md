# Post processing graph anti aliasing and temporal

## ADDED Requirements

### Requirement: SWB6-055 Composable post graph dependency admission

If a registered post-processing pass graph contains a cycle, a read-before-write hazard or a same-pass attachment alias, then the Jenevelle post-graph validator shall refuse the graph before GPU target allocation.

Priority MUST.

Evidence ceiling L3m.

#### Scenario: Acceptance

- **GIVEN** A registered post-processing graph combines built-in passes and a custom user pass with acyclic dependencies, declared attachment lifetimes and distinct read and write targets.
- **WHEN** Submit the graph to the post-graph validator and run the compiled schedule.
- **THEN** The validator admits the graph, allocates fenced pooled targets and executes every pass in dependency-valid order.

#### Scenario: Negative control

- **GIVEN** Three invalid pass graphs introduce a custom pass reading its own write target, a cyclic pass dependency and a read-before-write edge.
- **WHEN** Submit each invalid graph to the post-graph validator prior to GPU setup.
- **THEN** The validator refuses all three graphs with hazard diagnostics and performs zero GPU target allocations.

### Requirement: SWB6-056 Selective HDR bloom and LDR fallback refusal

Where the negotiated render target supports floating-point HDR storage, the Jenevelle bloom pass shall restrict halo emission to masked emitters and disable bloom execution on eight-bit LDR fallbacks.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A floating-point HDR render target holds a masked emissive object beside a non-emissive surface under the negotiated bloom profile.
- **WHEN** Execute the linear HDR bloom pass and inspect the bloom mip buffer and GPU draw log.
- **THEN** Only the masked emitter contributes bloom halo energy above the background floor prior to tone mapping.

#### Scenario: Negative control

- **GIVEN** One control places a brighter unmasked specular highlight beside the masked emitter on an HDR target, and a second control forces an eight-bit RGBA8 LDR fallback target.
- **WHEN** Execute the bloom pipeline under both controls and inspect the halo mask and draw log.
- **THEN** The unmasked highlight produces zero halo on HDR, a whole-scene threshold mutant fails the mask check and the RGBA8 fallback executes zero bloom draws.

### Requirement: SWB6-057 Three pass SMAA edge blend execution

Where subpixel morphological anti-aliasing is enabled, the Jenevelle post-processing pipeline shall execute edge detection, area-texture weight lookup and neighborhood blending matching the reference edge fixture.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A high-contrast diagonal and thin-wire edge fixture renders with SMAA active and hardware MSAA disabled.
- **WHEN** Execute the edge-detection, area-and-search weight lookup and neighborhood-blending passes and compare against the reference fixture.
- **THEN** All three SMAA passes run in sequence and the resolved frame matches the reference edge fixture within the fixture error tolerance.

#### Scenario: Negative control

- **GIVEN** A control replaces the area-texture weight lookup pass with a uniform four-neighbor box average.
- **WHEN** Run the modified pipeline on the same diagonal and thin-wire edge fixture.
- **THEN** The blended edge profile diverges from the reference edge fixture beyond the allowed tolerance and fails verification.

### Requirement: SWB6-058 Temporal velocity reprojection and disocclusion rejection

Where temporal anti-aliasing is enabled, the Jenevelle temporal pass shall reproject valid history using previous and current pose velocity vectors and clamp or reject invalid disoccluded history.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A temporal fixture renders a static scene across jittered frames and a translated object with a known per-frame pixel displacement.
- **WHEN** Inspect the velocity buffer and resolved temporal color output across consecutive frames.
- **THEN** Static regions report zero velocity and converge below the temporal variance bound, while translated geometry matches the expected pixel velocity and reprojects valid history cleanly.

#### Scenario: Negative control

- **GIVEN** Controls trigger a camera cut, a viewport resize, a stale previous-frame matrix and a moving skinned edge disocclusion with history clamping removed.
- **WHEN** Run the temporal pass across all four controls and measure velocity error and ghosting metrics.
- **THEN** Camera cuts and viewport resizes discard stale history without ghosting, while the stale-matrix and unclamped-history mutants exceed the error and ghosting bounds and fail verification.

### Requirement: SWB6-059 Screen space reflections with planar fallback

Where screen-space reflections are enabled on a glossy surface, the Jenevelle reflection pass shall resolve valid on-screen depth intersections and blend across the configured falloff band to the environment or planar reflection fallback on ray misses.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A glossy curved surface faces an on-screen colored object with screen-space reflections and environment or planar fallback enabled.
- **WHEN** Execute the reflection pass and sample both interior hit pixels and screen-edge miss pixels on the glossy surface.
- **THEN** On-screen ray intersections reproduce the reflected object at valid depths, and ray misses transition across the configured falloff band to the environment or planar fallback.

#### Scenario: Negative control

- **GIVEN** A control moves the reflected geometry off-screen behind the camera edge without moving the glossy reflector.
- **WHEN** Execute the reflection pass and inspect the glossy surface output.
- **THEN** Screen-space rays register misses without wrapped or stale border artifacts and resolve to the configured environment or planar reflection fallback.

### Requirement: SWB6-060 Depth of field circle of confusion profile

Where depth of field is enabled, the Jenevelle bokeh pass shall keep the configured focal plane sharp and match the reference foreground and background circle-of-confusion blur profile.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A three-plane depth fixture places calibrated patterns in the foreground, at the configured focus distance and in the background.
- **WHEN** Execute the depth-of-field bokeh pass and measure sharpness and blur radius on each plane.
- **THEN** The focal plane stays sharp within tolerance and both foreground and background planes match the reference circle-of-confusion blur profile.

#### Scenario: Negative control

- **GIVEN** A control inverts the depth linearization convention on the same three-plane depth fixture.
- **WHEN** Execute the bokeh pass and compare all three plane blur profiles with the reference.
- **THEN** The focal plane blurs out of tolerance and foreground-background blur ordering inverts, failing the profile verification.

### Requirement: SWB6-061 Stable ID silhouette outline pass

Where silhouette outlining targets selected stable object identifiers, the Jenevelle outline pass shall draw the requested border width exclusively around the selected silhouette.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A scene assigns distinct stable identifiers to selected and unselected objects with a configured pixel border width.
- **WHEN** Execute the silhouette outline pass and inspect border pixels across every object in the frame.
- **THEN** Outline pixels appear exclusively along the selected object silhouette at the configured border width.

#### Scenario: Negative control

- **GIVEN** A control places an unselected identical instance overlapping and partially in front of the selected instance.
- **WHEN** Execute the outline pass and inspect both instances and the occlusion boundary.
- **THEN** The unselected foreground instance receives zero outline pixels, and an identifier-blind edge mutant that outlines the unselected instance fails verification.

### Requirement: SWB6-062 Three dimensional color grading LUT pass

Where an admitted three-dimensional color lookup table is bound, the Jenevelle grading pass shall map samples inside the declared color domain to the pinned reference outputs.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** An admitted three-dimensional color lookup table with a declared color domain is bound over a nonlinear calibration ramp.
- **WHEN** Execute the color grading pass and compare sampled pixels with the pinned reference values.
- **THEN** Every sample inside the declared color domain matches the pinned reference output within tolerance.

#### Scenario: Negative control

- **GIVEN** Controls apply an identity LUT and a channel-permutation LUT to the same nonlinear ramp input.
- **WHEN** Execute the grading pass for both LUTs and measure per-channel deltas against expected outputs.
- **THEN** The identity LUT produces zero perceptual delta, the channel-permutation LUT swaps channels accurately and a bypassed or wrong-domain LUT mutant fails verification.

### Requirement: SWB6-063 Post pass HDR ordering and jitter coherence

The Jenevelle post-processing scheduler shall execute temporal accumulation and bloom in linear HDR before tone mapping, propagate the active subpixel jitter to opaque, transmission and reflection passes, and perform final display encoding once.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A linear HDR pipeline executes temporal accumulation, bloom, opaque rendering, transmission copy, reflection, tone mapping and sRGB display encoding.
- **WHEN** Inspect the compiled pass order, projection jitter uniforms per pass and display encoding count.
- **THEN** Temporal accumulation and bloom run in linear HDR before tone mapping, opaque, transmission and reflection passes share the active frame subpixel jitter and sRGB encoding executes once.

#### Scenario: Negative control

- **GIVEN** Controls move bloom after tone mapping, omit the active subpixel jitter from the transmission copy pass and insert a second sRGB encode pass.
- **WHEN** Validate the mutated schedules and compare rendered transmission edges and tone response with the baseline.
- **THEN** The validator refuses the post-tonemap bloom and double-sRGB hazards, and the unjittered transmission mutant produces measurable edge offset that fails verification.
