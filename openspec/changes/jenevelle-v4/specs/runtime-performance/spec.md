# Runtime performance

## ADDED Requirements

### Requirement: SWB4-061 Phase zero workload matrix

When Phase 0 runs, the Jenevelle benchmark harness shall record output equivalent results for the four pinned workloads across the four execution targets.

#### Scenario: Acceptance

- **GIVEN** The hierarchy, skinning, meshing and particle fixtures
- **WHEN** Run plain JS, MoonBit JS, WasmGC and linear Wasm
- **THEN** The receipt names fixture, backend and equivalent results or explicit unsupported cases

#### Scenario: Negative control

- **GIVEN** A run that changes the scene or skips a target
- **WHEN** Analyze the matrix
- **THEN** The affected comparison is excluded from selection

### Requirement: SWB4-062 Measured backend selection

When the benchmark review selects a hot kernel backend, the Jenevelle backend selection gate shall reference its eligible measured comparison.

#### Scenario: Acceptance

- **GIVEN** A complete paired benchmark matrix and correctness traces
- **WHEN** Select a target per kernel
- **THEN** Each selection names a comparable CPU and full-frame result

#### Scenario: Negative control

- **GIVEN** A faster kernel that fails correctness or omits upload cost
- **WHEN** Attempt selection
- **THEN** The candidate is refused

### Requirement: SWB4-063 GPU staging measurements

When a benchmark submits a frame, the Jenevelle benchmark harness shall record CPU packing and upload measurements for that frame.

#### Scenario: Acceptance

- **GIVEN** A pinned frame and instrumented queue
- **WHEN** Run the original and batched variants
- **THEN** The receipt includes calls, bytes, time, allocation and full-frame observations

#### Scenario: Negative control

- **GIVEN** An upload path omitted from the trace
- **WHEN** Review the receipt
- **THEN** The acceptance check identifies the missing measurement

### Requirement: SWB4-064 Representative browser trace

When the browser trace fixture executes, the Jenevelle browser harness shall record the complete prescribed interaction and metric distributions.

#### Scenario: Acceptance

- **GIVEN** Cold desktop and throttled phone runs on the pinned skinned scene
- **WHEN** Capture first paint, boot, 60 frames, five keyframe seeks, a clip change and inspector activity
- **THEN** The receipt reports FCP, LCP, long tasks, TBT, interaction latency and frame distributions

#### Scenario: Negative control

- **GIVEN** A trace with no paint or clip-switch marker
- **WHEN** Validate the trace
- **THEN** The receipt check flags the missing measure

### Requirement: SWB4-065 Release loader measurement

When the generated WasmGC release shell builds, the Jenevelle release harness shall record the compressed reachable loader size for each flavor.

#### Scenario: Acceptance

- **GIVEN** Both production flavors with their reachable loader graphs
- **WHEN** Compress the distinct modules using the v3 Brotli profile
- **THEN** The recorded size meets the inherited 16384-byte limit or carries its approved exception

#### Scenario: Negative control

- **GIVEN** A flavor-specific worker bootstrap excluded from accounting
- **WHEN** Measure the closure
- **THEN** The acceptance check detects the omission

### Requirement: SWB4-066 Qualified performance receipts

When performance evidence is published, the Jenevelle benchmark harness shall record its complete comparison provenance.

#### Scenario: Acceptance

- **GIVEN** Pinned toolchains, browsers and reference scenes
- **WHEN** Capture results across repeated samples
- **THEN** Receipt binds artifact, versions, machine, viewport, backend, fixture, warmup, samples and percentiles

#### Scenario: Negative control

- **GIVEN** A receipt copied from another scene revision
- **WHEN** Compare it to the candidate
- **THEN** The source digest check detects the stale evidence

### Requirement: SWB4-067 Staging feasibility probe

When the WasmGC staging prototype runs, the Jenevelle benchmark harness shall record the available byte staging path for each tested profile.

#### Scenario: Acceptance

- **GIVEN** Pinned default and fallback browser profiles
- **WHEN** Probe writable host-visible byte storage and the shared-memory isolation precondition
- **THEN** The recipe identifies direct usable staging or the selected linear Wasm or copied packet fallback

#### Scenario: Negative control

- **GIVEN** A direct path using an opaque GC array as a typed byte view
- **WHEN** Run the byte checksum probe
- **THEN** The path is excluded if bytes are unavailable or differ

### Requirement: SWB4-068 Browser review matrix

When the pinned viewport fixture is reviewed, the Jenevelle browser harness shall record the prescribed browser and viewport cases.

#### Scenario: Acceptance

- **GIVEN** Chromium, Firefox, WebKit and Brave coverage with both themes
- **WHEN** Execute D1 through D5 and P1 through P3 as scoped in the design
- **THEN** The receipt cites inspected captures and observable interaction results

#### Scenario: Negative control

- **GIVEN** A review that only takes screenshots or omits the phone case
- **WHEN** Audit the case index
- **THEN** The check exposes the unexecuted case
