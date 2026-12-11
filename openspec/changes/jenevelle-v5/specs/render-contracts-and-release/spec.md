# Render contracts and release gates

## ADDED Requirements

### Requirement: SWB5-121 Renderer ABI layout compatibility

When a shader variant is linked, the Jenevelle renderer shall admit only the profiled ABI layout.

#### Scenario: Acceptance

- **GIVEN** A canonical descriptor and reflected WGSL and GLSL bindings for the mixed packed fixture and its UV table.
- **WHEN** Check offsets, strides, dynamic alignment, stage texture and sampler limits and shader-read sentinels.
- **THEN** Both backends read the same bytes and the receipt contains the observed stage limits and frozen per-variant allocation.

#### Scenario: Negative control

- **GIVEN** An offset, stride, binding index or fragment-unit count that exceeds the canonical descriptor.
- **WHEN** Run the linker and sentinel tests.
- **THEN** The invalid layout cannot become active.

### Requirement: SWB5-122 Renderer backend parity

When a fixture is designated for backend parity, the Jenevelle parity verifier shall compare the matched WGSL and GLSL outputs.

#### Scenario: Acceptance

- **GIVEN** The same admitted IR, current pose, camera and asymmetric off-axis fixture on both backends.
- **WHEN** Capture linear and final values with separate native depth projection and one render-target V conversion.
- **THEN** Depth clipping and orientation are equivalent in the comparison domain and per-feature metrics meet the frozen profile.

#### Scenario: Negative control

- **GIVEN** The WebGL2 minus-one-to-one projection used directly on WebGPU and an independently injected extra V flip at the WebGL2 render-target sample.
- **WHEN** Compare the near plane, asymmetric color quadrants and shadow ROIs with the pinned references.
- **THEN** The control detects the wrong-Z and flipped-V outputs separately.

### Requirement: SWB5-123 Semantic startup order

When a viewport route first loads, the Jenevelle browser shell shall deliver the profiled semantic startup sequence.

#### Scenario: Acceptance

- **GIVEN** A route with JavaScript disabled and a cold reload using the pinned rig.
- **WHEN** Inspect first-response HTML and measure the ordered runtime events.
- **THEN** Heading, controls, revision, evidence and static keyframe are available in HTML and hydration precedes heavy initialization.

#### Scenario: Negative control

- **GIVEN** A client-only route or a shader fetched before first semantic paint.
- **WHEN** Run the v4 and v5 startup controls.
- **THEN** The absent content or early fetch fails.

### Requirement: SWB5-124 Initial Brotli loader budget

When the initial loader closure is measured, the Jenevelle budget verifier shall enforce the 16384 byte Brotli limit.

#### Scenario: Acceptance

- **GIVEN** Both RC4 flavor roots and both N10-A v5 stub roots carrying one root digest and trigger, plus the inherited v4 roots.
- **WHEN** Compress each reachable resource with q11 and w22, sum unique bytes per flavor and compare that flavor's measured delta.
- **THEN** Each flavor keeps the cap at 16384 bytes and adds at most 147 bytes relative to its verified RC4 closure.

#### Scenario: Negative control

- **GIVEN** A deferred shader or recovery module pulled into either eager graph.
- **WHEN** Measure both actual initial closures and check their deferred import lists.
- **THEN** The eager import fails the closure control even if the small fixture still fits the byte cap.

### Requirement: SWB5-125 Accessible renderer states

When renderer status or controls change, the Jenevelle browser shell shall preserve the v4 accessibility contract.

#### Scenario: Acceptance

- **GIVEN** Midnight and Vellum at both phone orientations, keyboard focus, reduced motion and fallback controls.
- **WHEN** Rerun the P2 and lifecycle fixtures with the v5 shell.
- **THEN** Contrast, 48 by 48 CSS pixel targets, 8 CSS pixel separation and keyboard focus satisfy the v4 profile.

#### Scenario: Negative control

- **GIVEN** An overlapping touch target, low-contrast badge or autoplay under reduced motion.
- **WHEN** Run controls with pointer, touch and keyboard.
- **THEN** The relevant accessibility check fails.

### Requirement: SWB5-126 Isolated Jenevelle proof audit

When Jenevelle proof registration is integrated, the Selune merge gate shall verify the four upstream ledgers with unchanged proof pins.

#### Scenario: Acceptance

- **GIVEN** The upstream base and a candidate with a dedicated spec/JenevelleProofAudit.lean target.
- **WHEN** Check the shared ProofAudit digest and run fresh coverage and audit for the four affected ledgers.
- **THEN** The shared source matches upstream and each affected ledger reports zero stale sources.

#### Scenario: Negative control

- **GIVEN** A mutation that appends the Jenevelle audit to shared ProofAudit.lean.
- **WHEN** Run the same pin and ledger checks.
- **THEN** The gate detects stale or changed upstream inputs.

### Requirement: SWB5-127 Evidence tier and receipt gate

When a v5 gate settles, the Jenevelle release verifier shall record the audited evidence tier and exact verdict for the candidate tree.

#### Scenario: Acceptance

- **GIVEN** L0 empirical, L1 bounded, L2 dual-prelude and L3 kernel receipts plus intentionally open rows.
- **WHEN** Run the evidence assembler on the target tree.
- **THEN** The report preserves scope, tools, input hashes and exact observed verdicts.

#### Scenario: Negative control

- **GIVEN** A bounded or hardware-unknown result promoted to proved or passed.
- **WHEN** Validate the mutated report.
- **THEN** Scope or verdict inflation causes rejection.
