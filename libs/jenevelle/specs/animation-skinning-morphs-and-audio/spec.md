# Animation GPU skinning morph targets and spatial audio

## ADDED Requirements

### Requirement: SWB6-064 Rational tick glTF clip TRS sampling

When queried at a rational frame tick, the Jenevelle animation sampler shall publish node translation, rotation and scale poses matching the glTF STEP, LINEAR and CUBICSPLINE reference outputs.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A glTF asset supplies translation, rotation and scale channels using STEP, LINEAR and CUBICSPLINE interpolation across unequal keyframe intervals.
- **WHEN** Query the animation sampler at rational frame ticks and compare emitted node transforms with the v4_scene CPU reference oracle.
- **THEN** Sampled translation, shortest-arc quaternion rotation and scale values match the reference outputs within tolerance.

#### Scenario: Negative control

- **GIVEN** Controls supply an unnamed clip, unequal keyframe intervals with a quaternion antipodal sign flip, an off-by-one keyframe mutant and a linear-for-cubic interpolation mutant.
- **WHEN** Evaluate all four controls against the sampler and reference comparator.
- **THEN** The unnamed clip and antipodal sign flip evaluate without long-arc spin, while the off-by-one and linear-for-cubic mutants exceed the pose tolerance and fail verification.

### Requirement: SWB6-065 Animation mixer loop seek and crossfade blending

When the animation mixer schedules loop, pause, seek and weighted crossfade transitions, the Jenevelle animation mixer shall normalize active blend weights to unity and produce identical pose bytes across JavaScript and WebAssembly targets.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** An animation mixer runs a declared transition graph exercising loop, pause, seek and weighted crossfade actions on identical rational clock sequences in JavaScript and WebAssembly.
- **WHEN** Inspect active blend weight sums and serialized canonical pose bytes at every sampled tick.
- **THEN** Active blend weights sum to unity on every crossfade tick and both targets emit byte-identical pose outputs.

#### Scenario: Negative control

- **GIVEN** One control seeks backward mid-crossfade and resumes at the same rational tick, and a second control submits a transition outside the declared state graph.
- **WHEN** Execute both controls through the mixer and transition validator.
- **THEN** Backward seek and resume reproduces the exact prior tick pose bytes without drift, and the undeclared state transition is refused.

### Requirement: SWB6-066 Full capacity GPU joint palette skinning

Where an admitted skinned mesh binds up to the V4 core joint capacity limit, the Jenevelle skinning shader shall apply four-influence joint blending through the final joint index and refuse rigs exceeding the declared joint limit.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** An admitted skinned mesh binds V4_CORE_MAX_JOINTS (256) joints with four-influence vertex weights referencing joints through index 255.
- **WHEN** Render the animated mesh with the GPU skinning shader and compare deformed vertices and silhouettes against the CPU skinning oracle.
- **THEN** Every influence through joint index 255 deforms within tolerance and rigs exceeding 256 joints are refused before GPU upload.

#### Scenario: Negative control

- **GIVEN** Controls animate only joint index 255 on a 256-joint rig, test the legacy 64-joint shader variant on a 65-joint rig and submit an out-of-range joint index.
- **WHEN** Evaluate all three controls through the rig validator and GPU skinning pipeline.
- **THEN** Joint index 255 visibly deforms the mesh on the full-capacity shader, the legacy 64-joint variant fails the 65-joint fixture and the out-of-range joint index is refused at admission.

### Requirement: SWB6-067 Inverse transpose normal skinning under nonuniform scale

When a skinned skeleton applies nonuniform bone scaling, the Jenevelle skinning shader shall transform vertex normals and tangents with the inverse-transpose upper matrix matching the CPU shading oracle.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A lit skinned mesh undergoes anisotropic nonuniform bone scaling along a single axis under directional illumination.
- **WHEN** Render the lit surface with the GPU skinning shader and compare transformed normals and shaded region colors against the CPU shading oracle.
- **THEN** Normals remain orthogonal to the scaled surface and lit region outputs match the CPU shading oracle within tolerance.

#### Scenario: Negative control

- **GIVEN** A mutant skinning shader multiplies vertex normals directly by the raw blended skin matrix under the same anisotropic bone scale.
- **WHEN** Compare the mutant lit render against the CPU shading oracle.
- **THEN** Normal skew shifts diffuse and specular shading beyond the tolerance threshold and fails verification.

### Requirement: SWB6-068 Pre skinning GPU morph target deformation

Where an admitted mesh carries weighted morph targets up to the declared active target limit, the Jenevelle vertex pipeline shall accumulate position, normal and tangent morph deltas prior to skeletal skinning.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** An admitted glTF mesh carries weighted morph targets up to the 32-target limit with position, normal and tangent deltas alongside skeletal skinning.
- **WHEN** Animate morph weights and bone transforms and compare rendered geometry and shading with the CPU deformation oracle.
- **THEN** Active morph deltas accumulate prior to skeletal skinning and match the reference deformed silhouette and lit normals within tolerance.

#### Scenario: Negative control

- **GIVEN** Controls activate only the highest admitted target slot (31), test a normal-only morph target without position deltas and run a mutant pipeline that ignores morph weights.
- **WHEN** Inspect rendered geometry and shading across all three controls.
- **THEN** Slot 31 and the normal-only target produce expected deformation or normal shifts, while the weight-ignoring mutant equals the base mesh and fails verification.

### Requirement: SWB6-069 Cross pass posed bounds and deformation coherence

When a skinned or morphed mesh commits a frame pose revision, the Jenevelle runtime shall apply that pose revision and its conservative deformed bounds across the color pass, the shadow pass, the depth prepass, the planar reflection pass, the velocity pass and ray picking.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A skinned and morphed character animates a limb outside its bind-pose bounding box on a committed frame pose revision.
- **WHEN** Render the frame and inspect color, shadow, depth prepass, planar reflection, velocity and ray-pick outputs on the extended limb.
- **THEN** Every consuming pass and ray pick evaluates the committed pose revision with conservative deformed bounds and matches the CPU projection without clipping.

#### Scenario: Negative control

- **GIVEN** Controls animate the limb outside its bind-pose bounding box while leaving the shadow pass or planar reflection pass in bind pose or keeping static bind-pose shadow bounds.
- **WHEN** Compare shadow, reflection and caster frustum coverage against the posed CPU reference.
- **THEN** Displaced bind-pose silhouettes and clipped caster bounds exceed the pixel tolerance and fail verification.

### Requirement: SWB6-070 User activation audio lifecycle and voice headroom

When a browser user-activation gesture admits audio playback, the Jenevelle audio mixer shall start queued eligible voices within the configured voice count and headroom limits without duplicating voices on repeated gestures.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** Eligible sound triggers queue while the browser AudioContext awaits user activation under configured voice pool and master headroom limits.
- **WHEN** Dispatch a browser user-activation gesture and inspect context phase, active voice handles and master bus headroom telemetry.
- **THEN** The mixer starts queued eligible voices within the configured voice count cap and preserves master headroom without clipping.

#### Scenario: Negative control

- **GIVEN** A control replays the user-activation gesture repeatedly and queues concurrent sounds exceeding the voice pool limit.
- **WHEN** Inspect active voice handles and headroom telemetry after repeated gestures.
- **THEN** Repeated gestures create zero duplicate voice handles, excess voices respect admission caps and a mutant that duplicates voices or overflows headroom fails verification.

### Requirement: SWB6-071 Scene bound HRTF spatial audio emitter tracking

While a spatial audio emitter tracks a committed scene node, the Jenevelle audio adapter shall apply committed listener and emitter world transforms, head-related transfer panning, directional cone attenuation and distance rolloff.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A spatial emitter attaches to a moving scene node with HRTF panning, directional cone angles and distance rolloff while the camera moves.
- **WHEN** Commit scene transforms across ticks and inspect panner coordinates, orientation, panning model and gain attenuation.
- **THEN** Listener and emitter transforms update from the committed scene with HRTF panning, cone attenuation and distance rolloff matching the reference spatial model.

#### Scenario: Negative control

- **GIVEN** Controls rotate the listener across the directional cone boundary and rebase the floating world origin to coordinates offset by 2e9 meters.
- **WHEN** Inspect cone attenuation and relative emitter coordinates across both transitions.
- **THEN** Crossing the cone boundary applies the configured outer-cone attenuation, origin rebasing preserves jitter-free relative audio coordinates and a fixed-spawn or equalpower-only mutant fails verification.

### Requirement: SWB6-072 Calibration audio FFT and time domain inspection

When a calibration tone plays through the admitted audio graph, the Jenevelle audio analyser shall report the expected frequency-domain peak bin and time-domain amplitude within the fixture tolerance.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A fixed-frequency calibration sine tone plays at a known gain through the admitted audio graph into an attached analyser node.
- **WHEN** Read the analyser frequency-domain FFT bins and time-domain sample buffer after stabilization.
- **THEN** The dominant FFT peak matches the expected frequency bin and the measured time-domain amplitude stays within the calibration fixture tolerance.

#### Scenario: Negative control

- **GIVEN** A control mutes the calibration source node while continuing to sample the analyser node.
- **WHEN** Inspect both frequency-domain and time-domain buffers after the settling window.
- **THEN** Both buffers settle to the configured silence floor, and a stale-buffer mutant that retains the prior peak fails verification.
