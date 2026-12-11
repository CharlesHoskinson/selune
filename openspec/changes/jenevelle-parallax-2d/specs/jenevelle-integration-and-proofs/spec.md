# Jenevelle integration and proofs

## ADDED Requirements

### Requirement: SWBP-038 Cross target interface parity

The Jenevelle parallax packages shall expose byte-identical public interfaces across the supported MoonBit targets.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The parallax runtime and proof-kernel packages checked with the pinned MoonBit toolchain.
- **WHEN** Generate their interfaces independently for native, JS and wasm-gc.
- **THEN** Each package yields byte-identical generated interface bytes across all three targets.

#### Scenario: Negative control

- **GIVEN** A control introduces a target-only public method.
- **WHEN** Regenerate and compare the interfaces.
- **THEN** The target-only export fails the parity check.

### Requirement: SWBP-039 Dual backend shader ABI

The Jenevelle shader emitter shall encode the parallax pass for WGSL and GLSL ES 300 under the v5 render ABI.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** An admitted parallax draw using the same canonical uniforms, bindings and pixel fixtures.
- **WHEN** Compile both emitted shaders and inspect their layouts and actual draw output.
- **THEN** Both layouts satisfy the pinned ABI and asymmetric pixel comparisons preserve orientation and coverage.

#### Scenario: Negative control

- **GIVEN** A control swaps a binding, misaligns a record or applies an extra vertical flip.
- **WHEN** Run ABI validation and the asymmetric pixel fixture.
- **THEN** Each mutated interface or orientation fails its matching check.

### Requirement: SWBP-040 Strict browser content policy

The Jenevelle browser shell shall run parallax under the carried-forward strict content security policy.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Both viewport flavors served with the pinned v5 policy.
- **WHEN** Load the parallax scene and inspect requests and policy reports.
- **THEN** The shipped path uses the admitted origin and content rules without application violations.

#### Scenario: Negative control

- **GIVEN** A control adds a prohibited inline script or unpinned deferred shader.
- **WHEN** Load the affected route.
- **THEN** The policy or manifest validation refuses the resource and the check records the violation.

### Requirement: SWBP-041 Initial loader budget

When the initial loader closure is measured, the Jenevelle budget verifier shall enforce the carried-forward Brotli budget.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Both initial flavor closures and their verified RC4 baselines.
- **WHEN** Measure unique reachable initial bytes using Brotli q11/w22 and compare the per-flavor delta.
- **THEN** Each flavor is at most 16384 bytes and its delta fits the smaller of 147 bytes and the baseline headroom.

#### Scenario: Negative control

- **GIVEN** A control exceeds the cap or the inherited per-flavor delta.
- **WHEN** Remeasure the initial closure with the injected bytes.
- **THEN** The verifier refuses each exceeded budget.

### Requirement: SWBP-042 Deferred parallax activation

When the semantic shell has hydrated, the Jenevelle browser shell shall activate parallax assets through the verified deferred manifest.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Cold requests for both v5 viewport flavors and a scene with parallax enabled.
- **WHEN** Record requests before hydration and during feature activation.
- **THEN** Heavy parallax assets stay outside the initial closure and load only from digest-verified entries on activation.

#### Scenario: Negative control

- **GIVEN** A control eagerly imports the parallax shader while the byte budget still passes.
- **WHEN** Compare the request phase and dependency graph.
- **THEN** The deferred asset control fails before credit.

### Requirement: SWBP-043 Dual prelude kernel obligations

The Jenevelle parallax proof runner shall discharge the chunk window and modulo kernel obligations under both supported proof preludes.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** Pure integer kernels called by the admitted phase and chunk planner, with positive premises and witnesses.
- **WHEN** Run the default and machine integer proof preludes with the proposed negative controls.
- **THEN** The valid kernels discharge both runs and each removed premise or broken operation triggers its expected refusal.

#### Scenario: Negative control

- **GIVEN** A control uses truncating modulo or performs unguarded bounded addition.
- **WHEN** Run the matching proof with the injected fault.
- **THEN** The affected proof or machine-integer range check fails.

### Requirement: SWBP-044 Chunk and zoom model controls

The Jenevelle parallax model checker shall distinguish the profiled chunk and zoom invariants from their single-fault mutants.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** The pinned chunk lifecycle and zoom coverage models with a reached witness for each named invariant.
- **WHEN** Exercise the models and strict mutants under recorded finite bounds.
- **THEN** The clean invariants hold. Each mutant violates its declared set and no mutant survives.

#### Scenario: Negative control

- **GIVEN** A control drops exit reconciliation or uses unzoomed visible width.
- **WHEN** Exercise each mutant against its corresponding invariant.
- **THEN** Each bad transition yields the designated counterexample.

### Requirement: SWBP-045 Live Chromium pixel verification

When Chromium renders the parallax fixtures, the Jenevelle browser harness shall verify the live pixels for each required backend.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A candidate-bound scene and pinned positive and negative pixel controls for Chromium WebGPU and WebGL2.
- **WHEN** Compile and submit the emitted GPU draws, read back pixels and verify each backend independently.
- **THEN** Both backend receipts match the applicable geometry, coverage, pivot, alpha and haze references.

#### Scenario: Negative control

- **GIVEN** A control substitutes a static checkpoint or a different backend for the requested live draw.
- **WHEN** Inspect the submitted work, backend classification and pixel receipt.
- **THEN** The harness withholds credit for the requested backend.

### Requirement: SWBP-046 Current generation evidence

When a browser verification result is admitted, the Jenevelle render evidence gate shall bind it to the current candidate generation.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A replay of the current candidate with known asset digests, current renderer generation and observed backend.
- **WHEN** Validate the receipt and compare its claimed scope with the live observation.
- **THEN** The gate records the exact backend and verdict at L0 for those bytes, with hardware credit only under the v5 qualification rules.

#### Scenario: Negative control

- **GIVEN** A control swaps a previous generation or marks unavailable WebGPU as a hardware pass.
- **WHEN** Submit each receipt to the admission gate.
- **THEN** The gate refuses the stale generation or the inflated verdict.
