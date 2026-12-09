# Shaders typed node IR and compute

## ADDED Requirements

### Requirement: SWB6-037 Emitted shader digest identity and stub rejection

The Jenevelle runtime shader loader shall compile every 3D shader program from source text matching the SHA-256 digest published by the Jenevelle shader generator and reproducing the reference specular and crevice occlusion responses.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A 3D PBR and post-processing scene whose compiled shader programs are emitted by the MoonBit shader and post-FX generators with published SHA-256 source digests.
- **WHEN** Load and compile all 3D programs in the runtime shader loader, record each compiled source SHA-256 digest, and render the reference specular highlight and crevice occlusion fixtures.
- **THEN** Every compiled 3D program source matches its published generator SHA-256 digest, specular highlight regions reproduce the reference GGX response within tolerance, and crevice regions measure lower occlusion than open planes by at least the required contrast ratio.

#### Scenario: Negative control

- **GIVEN** Three fault controls: one character edited in runtime-held shader source text, the single-light diffuse emitter scaffold substituted for production PBR, and the constant-one occlusion stub substituted for GTAO.
- **WHEN** Run the shader loader digest check and the specular highlight and crevice occlusion verification fixtures against each control.
- **THEN** The loader refuses the modified shader source on digest mismatch, the single-light diffuse scaffold fails the specular highlight region check, and the constant-one occlusion stub fails the crevice contrast ratio check.

### Requirement: SWB6-038 Typed shader node graph validation

If a shader node graph contains a cycle, an incompatible value type or an illegal stage dependency, then the Jenevelle shader compiler shall reject the graph with a node-local diagnostic.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A corpus of acyclic, well-typed shader node graphs with valid vertex, fragment and compute stage dependencies alongside malformed graphs containing cyclic edges, mismatched value types or illegal cross-stage links.
- **WHEN** Submit each graph to the Jenevelle shader node graph validator before backend lowering.
- **THEN** Every well-typed acyclic graph passes validation, and every malformed graph is rejected with a diagnostic identifying the offending node and violation class.

#### Scenario: Negative control

- **GIVEN** A shader node graph that connects a fragment screen-space derivative expression directly to a vertex stage output.
- **WHEN** Validate the graph in the Jenevelle shader compiler.
- **THEN** The validator rejects the graph with a node-local illegal stage dependency diagnostic before any WGSL or GLSL emission occurs.

### Requirement: SWB6-039 Dual WGSL and GLSL portable lowering

The Jenevelle shader compiler shall lower every admitted portable shader graph into WGSL and GLSL ES 300 source producing sampled readback values within the declared precision tolerance on both backends.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The portable shader node graph corpus covering coordinate conventions, matrix transforms, texture sampling and PBR math targeting WebGPU and WebGL2.
- **WHEN** Lower each admitted graph into WGSL and GLSL ES 300, execute both compiled shaders on identical inputs, and read back sampled pixel and buffer outputs.
- **THEN** Both backends compile cleanly and produce sampled readback values within the declared precision tolerance of each other and the CPU reference oracle.

#### Scenario: Negative control

- **GIVEN** A lowering fault control that transposes an asymmetric transformation matrix in only one backend emitter.
- **WHEN** Execute the lowered pair on an asymmetric transform fixture and compare sampled readback values across WebGPU and WebGL2.
- **THEN** The cross-backend parity check detects readback divergence exceeding the declared precision tolerance.

### Requirement: SWB6-040 Typed material and post slot hooks

Where a caller attaches typed position, base color, roughness, normal or pass-output slot hooks, the Jenevelle shader compiler shall splice each validated hook into the declared stage and enforce texture-unit and linear-color conventions.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Valid typed node hooks attached to the position, base color, roughness, normal and pass-output slots within the 16-unit fragment texture budget and linear working color space.
- **WHEN** Compile the hooked material and post-processing graphs for WebGPU and WebGL2 and render a reference calibration surface with distinct diffuse and roughness responses.
- **THEN** Each validated hook executes in its declared stage, preserves the 16-unit fragment texture budget and linear-color pipeline invariant, and produces the reference output on both backends.

#### Scenario: Negative control

- **GIVEN** Three fault controls: a slot hook that exceeds the 16-unit fragment texture budget, a material hook that applies early sRGB encoding before tone mapping, and a graph that wires the roughness hook into the base color slot.
- **WHEN** Validate, compile and evaluate each fault control against the convention audit and the distinct-response calibration surface.
- **THEN** The compiler rejects the over-budget hook and the early sRGB encoding hook before GPU compilation, and the miswired roughness-to-color control fails the calibration surface comparison.

### Requirement: SWB6-041 Shader functions branches and bounded loops

The Jenevelle shader compiler shall lower admitted typed functions, conditional branches and bounded loops into equivalent reference evaluations across WebGPU and WebGL2.

Priority SHOULD.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Admitted shader graphs containing typed helper functions, conditional branches and bounded iteration loops paired with a CPU reference evaluator.
- **WHEN** Lower the graphs to WGSL and GLSL ES 300 and execute them across WebGPU and WebGL2 over inputs exercising every function call, branch arm and loop bound.
- **THEN** Both backends produce sampled outputs matching the CPU reference evaluation within the declared precision tolerance.

#### Scenario: Negative control

- **GIVEN** Separate control fixtures that flip a conditional predicate to exercise the untaken branch and that truncate a bounded loop by dropping its final iteration.
- **WHEN** Compare outputs from the modified fixtures against the reference evaluation on WebGPU and WebGL2.
- **THEN** Each control diverges from the reference output beyond the declared precision tolerance and is caught by the verification oracle.

### Requirement: SWB6-042 Structural pipeline variant cache identity

The Jenevelle pipeline cache shall reuse a compiled shader entry only under matching structural IR descriptor, binding layout, attachment formats, sample count and device generation.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** Pipeline requests varying structural IR descriptors, binding layouts, attachment formats, sample counts and device generations, including repeated identical requests and a device-loss generation increment.
- **WHEN** Query the Jenevelle pipeline cache for each request and record hit, miss and eviction outcomes.
- **THEN** Identical full descriptors within the same device generation hit the cached entry, and any difference in IR structure, binding layout, attachment format, sample count or device generation forces a miss and recompilation.

#### Scenario: Negative control

- **GIVEN** Two unequal pipeline descriptors whose truncated short hash keys are forced to collide in the cache index.
- **WHEN** Insert the first compiled entry and request the second unequal descriptor from the pipeline cache.
- **THEN** The cache detects the structural key inequality, refuses to return the colliding entry, and allocates a distinct compiled pipeline entry.

### Requirement: SWB6-043 Non blocking parallel shader compilation

When warming up new material variants, the Jenevelle shader compiler shall schedule asynchronous parallel compilation without polling synchronous link status on the main thread beyond the declared frame-time budget.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A warm-up batch of new material shader variants submitted on WebGPU via asynchronous pipeline creation or on WebGL2 with parallel shader compilation support.
- **WHEN** Measure the longest main-thread task duration and log shader status queries during variant warm-up.
- **THEN** All variants compile asynchronously in parallel and the longest main-thread task stays within the declared frame-time budget with zero synchronous link-status stalls.

#### Scenario: Negative control

- **GIVEN** A fault control that inserts a synchronous compile or link status query immediately after issuing shader compilation during variant warm-up.
- **WHEN** Run the warm-up harness with main-thread call logging and task-duration instrumentation.
- **THEN** The verifier detects the synchronous status query and flags the main-thread stall violation.

### Requirement: SWB6-044 WebGPU compute dispatch and workgroup synchronization

Where a WebGPU compute kernel passes admission, the Jenevelle compute executor shall synchronize workgroup shared memory, barriers and atomics and return the reference storage output across nonmultiple dispatch extents.

Priority SHOULD.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** An admitted WebGPU compute reduction and storage kernel dispatched over an element count that is not a multiple of the workgroup size, flanked by canary guard bytes in the storage buffer.
- **WHEN** Execute the kernel with workgroup shared memory, explicit workgroup barriers and atomic accumulation and read back the output storage buffer and guard regions.
- **THEN** Every active element matches the CPU reference output within declared tolerance and all adjacent canary guard bytes remain untouched.

#### Scenario: Negative control

- **GIVEN** Two fault controls: a nonmultiple dispatch kernel whose bounds check is removed so trailing threads overwrite adjacent guard bytes, and a workgroup reduction kernel whose workgroup barrier edge is dropped.
- **WHEN** Run the compute validator and readback oracle against both fault controls.
- **THEN** The guard-byte check detects out-of-bounds writes on the nonmultiple extent control, and the validator or result oracle detects the missing synchronization barrier in the reduction control.

### Requirement: SWB6-045 Portable WebGL2 ping pong compute subset

If a compute request targets WebGL2 outside the declared ping-pong texture subset, then the Jenevelle runtime shall return a typed unsupported-operation refusal instead of silently skipping the dispatch.

Priority SHOULD.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A WebGL2 runtime receiving a supported ping-pong texture stencil update request and a separate compute request that requires storage-buffer atomics outside the ping-pong subset.
- **WHEN** Dispatch both requests through the Jenevelle compute runtime on WebGL2 and inspect the output textures and return records.
- **THEN** The ping-pong stencil step produces the reference texture readback, and the out-of-subset request returns a typed unsupported-operation refusal record with zero silent no-op dispatches.

#### Scenario: Negative control

- **GIVEN** A fault control on WebGL2 that suppresses the refusal for the unsupported storage-atomic compute request and silently returns a success status without modifying target storage.
- **WHEN** Submit the supported ping-pong stencil step alongside the unsupported storage-atomic request to the runtime verification harness.
- **THEN** The harness detects the missing typed unsupported-operation refusal and fails the portability check.
