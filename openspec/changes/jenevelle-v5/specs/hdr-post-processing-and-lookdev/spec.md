# HDR post processing and look development

## ADDED Requirements

### Requirement: SWB5-061 HDR target capability admission

When a render backend is selected, the Jenevelle post planner shall select a render target profile supported by the observed format capabilities.

#### Scenario: Acceptance

- **GIVEN** WebGPU rgba16float and WebGL2 RGBA16F candidates with color support, and a WebGL2 profile without float color attachment support.
- **WHEN** Run the renderability, blending, sampling and framebuffer checks.
- **THEN** Each selected format is usable for its passes and the disabled profile follows the declared LDR or static path.

#### Scenario: Negative control

- **GIVEN** A reported WebGL2 texture that fails framebuffer completeness.
- **WHEN** Run the selector.
- **THEN** The incomplete profile cannot enter HDR.

### Requirement: SWB5-062 MSAA resolve order

While HDR multisampling is enabled, the Jenevelle post planner shall resolve the multisampled color before post sampling.

#### Scenario: Acceptance

- **GIVEN** A silhouette edge with opaque depth, a transmissive overlap, a blended layer, enabled SSAO and a supported MSAA sample count.
- **WHEN** Capture the opaque snapshot, single-sample SSAO depth and normals, multisampled foreground and final post input on both backends.
- **THEN** Opaque color resolves to a separate snapshot. Transmissive and blended draws keep the original multisampled depth, and post samples the final single-sample color. SSAO reads the separately replayed single-sample depth and normals.

#### Scenario: Negative control

- **GIVEN** A mutant that resolves the final target before foreground drawing or supplies an opaque multisample depth attachment to SSAO.
- **WHEN** Validate the pass plan and compare the pinned silhouette-edge pixels.
- **THEN** The early resolve or invalid SSAO source fails before a parity verdict.

### Requirement: SWB5-063 Post graph resource hazards

If a post graph contains an unresolved edge or a resource feedback hazard, then the Jenevelle post planner shall refuse the graph.

#### Scenario: Acceptance

- **GIVEN** A validated ordered graph with depth, opaque color, resolve, transparent composite, bloom and output resources.
- **WHEN** Submit cyclic and read-while-write variants.
- **THEN** Each invalid variant returns a typed graph refusal and leaves the valid graph active.

#### Scenario: Negative control

- **GIVEN** A pass declares a sampled resource as its write attachment.
- **WHEN** Exercise the same graph compiler on both ABI targets.
- **THEN** The graph validator refuses the graph on both ABI targets and the accepting mutant fails the control.

### Requirement: SWB5-064 Linear HDR bloom

While bloom is enabled, the Jenevelle bloom pass shall filter profiled highlights in scene-linear HDR.

#### Scenario: Acceptance

- **GIVEN** Two swatches on opposite sides of the pinned threshold and an isolated highlight.
- **WHEN** Compare the downsample and upsample chain and the no-bloom reference.
- **THEN** Only the profiled bright contribution blooms and its falloff matches the positive reference.

#### Scenario: Negative control

- **GIVEN** Threshold evaluated after tone mapping or a swapped separable pass.
- **WHEN** Check the recorded intermediate pyramid and output.
- **THEN** The threshold or symmetry control fails.

### Requirement: SWB5-065 Tone mapping profiles

When a tone mapping operator is selected, the Jenevelle output pass shall apply the pinned transfer for that operator.

#### Scenario: Acceptance

- **GIVEN** A scene-linear ramp, saturated highlight set and exposure sweep for AgX, ACESFilmic, Neutral and Reinhard.
- **WHEN** Render and compare each profile with the pinned Three.js and CPU vectors.
- **THEN** Each operator obeys its measured vector envelope and exposure is applied once.

#### Scenario: Negative control

- **GIVEN** An AgX profile replaced with ACESFilmic or double exposure.
- **WHEN** Compare the highlight vectors.
- **THEN** The wrong-operator or exposure control fails.

### Requirement: SWB5-066 Output color encoding

When the final linear frame reaches the output pass, the Jenevelle output pass shall encode sRGB exactly once.

#### Scenario: Acceptance

- **GIVEN** Linear neutral and saturated patches with recorded presentation format.
- **WHEN** Read pre-encoding and presented pixels on both backends.
- **THEN** The transfer curve and quantization match the declared format and canvas encoding.

#### Scenario: Negative control

- **GIVEN** The output shader encodes sRGB on an already encoding target.
- **WHEN** Capture the neutral midtone.
- **THEN** The double-conversion mutant fails.

### Requirement: SWB5-067 Optional post effect degradation

Where SSAO or post anti-aliasing is configured, the Jenevelle post planner shall give each optional pass an explicit availability decision.

#### Scenario: Acceptance

- **GIVEN** A depth-enabled profile, a profile without depth sampling and a reduced-feature profile.
- **WHEN** Request SSAO and FXAA on compatible and incompatible profiles.
- **THEN** The allowed pass appears in the graph and each unavailable pass is explicitly omitted with a reason.

#### Scenario: Negative control

- **GIVEN** A missing depth texture sampled by SSAO or disabled AA presented as enabled.
- **WHEN** Validate the graph and evidence row.
- **THEN** The missing dependency or false verdict is detected.

### Requirement: SWB5-068 Shaded capture pairing

If two shaded captures differ in the declared capture identity, then the Jenevelle lookdev comparator shall refuse the pair.

#### Scenario: Acceptance

- **GIVEN** Matching Blender and browser capture records for one rig plus variants of scene digest, sample, environment and color profile.
- **WHEN** Compare the complete pair and each one-field mutation.
- **THEN** Only the fully matched tuple reaches metric computation.

#### Scenario: Negative control

- **GIVEN** A matching filename with a different tone map or rational sample.
- **WHEN** Compare the records.
- **THEN** The identity refusal occurs before pixel analysis.

### Requirement: SWB5-069 Radiometric and perceptual comparison

When a shaded capture pair is admitted, the Jenevelle lookdev comparator shall report the profiled radiometric and perceptual metrics.

#### Scenario: Acceptance

- **GIVEN** The pinned Macbeth, grayball, chrome sphere and material ball masks and the frozen Cycles or EEVEE envelope from SWB5-070.
- **WHEN** Compare the candidate against the corresponding Blender B0 and apply the frozen scores to the pinned ROIs.
- **THEN** The receipt identifies the compared reference, color and radiometric domains, scores and exact thresholds.

#### Scenario: Negative control

- **GIVEN** The calibrated exposure, double sRGB, missing sheen and two-shadow-texel controls derived independently from pinned Three.js T0.
- **WHEN** Run each fault against the reference pair named in the profile.
- **THEN** The targeted score crosses its frozen threshold.

### Requirement: SWB5-070 Lookdev envelope freeze

When a lookdev acceptance profile is generated, the Jenevelle lookdev calibrator shall pin the reference-derived tolerance envelope before candidate comparison.

#### Scenario: Acceptance

- **GIVEN** Two pinned Three.js captures T0/T1 and two Blender captures B0/B1 for each engine profile and sample. Pin the baseline and fault magnitude for each required ROI.
- **WHEN** Compute P from T0:T1, B0:B1 and all four T:B pairs. Compute N from each declared fault of T0 against B0 and B1 in its mapped ROI.
- **THEN** The sealed profile sets the threshold to the midpoint when finite P is less than N and identifies B0 as the candidate comparison image for that engine.

#### Scenario: Negative control

- **GIVEN** A profile with omitted cross-renderer pairs, missing fault magnitudes or a nonseparating ROI.
- **WHEN** Attempt to seal the profile before the candidate run.
- **THEN** An incomplete profile is refused and a nonseparating score remains unknown.

### Requirement: SWB5-071 Runtime round trip preservation

When the pinned v4 rig is rendered through the v5 lookdev path, the Jenevelle verifier shall preserve the v4 round trip acceptance results.

#### Scenario: Acceptance

- **GIVEN** The accepted asymmetric rig and its four pinned rational capture times.
- **WHEN** Run the carried SWB4-244 fixture against the v5 integration tree.
- **THEN** Pose and silhouette meet their unchanged RC4 fixture bounds.

#### Scenario: Negative control

- **GIVEN** A wrong clip, revision or modified joint sample.
- **WHEN** Compare against the carried receipt policy.
- **THEN** Every identity or metric mutant fails.

### Requirement: SWB5-072 Post frame target lifecycle

When the post graph changes size or device generation, the Jenevelle target pool shall publish a complete generation-compatible target set.

#### Scenario: Acceptance

- **GIVEN** A multistage graph, a resize and a subsequent device recovery.
- **WHEN** Deliver an old-generation allocation after the newest plan is active.
- **THEN** The active targets come from one compatible generation and old handles retire at the fence.

#### Scenario: Negative control

- **GIVEN** An old size or generation reused under an unchanged effect name.
- **WHEN** Inspect completed pass resources.
- **THEN** The old target is rejected before submission.
