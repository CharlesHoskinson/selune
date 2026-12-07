# Lighting and shadow maps

## ADDED Requirements

### Requirement: SWB5-021 Punctual light evaluation

When directional point or spot lights are visible, the Jenevelle light evaluator shall compute their profiled linear irradiance.

#### Scenario: Acceptance

- **GIVEN** Directional, point and spot fixtures at known distances and cone angles from KHR_lights_punctual.
- **WHEN** Sample linear irradiance along the reference grid.
- **THEN** Directional response is independent of distance and point and spot samples match inverse-square, range and cone profiles.

#### Scenario: Negative control

- **GIVEN** A gamma-space, linear-distance or hard-cone mutant.
- **WHEN** Compare the irradiance grid.
- **THEN** The affected samples exceed the profile bound.

### Requirement: SWB5-022 Hemisphere and ambient fill

While an ambient or hemisphere light is active, the Jenevelle light evaluator shall compute the configured diffuse fill.

#### Scenario: Acceptance

- **GIVEN** Opposite normals and a horizontal grayball normal under separate sky-ground and ambient setups.
- **WHEN** Measure pre-tonemap diffuse RGB.
- **THEN** The hemisphere weights and constant ambient contribution match the analytic values.

#### Scenario: Negative control

- **GIVEN** A normal sign flip or extra multiplication of ambient by direct irradiance.
- **WHEN** Repeat the samples.
- **THEN** The top or bottom patch fails.

### Requirement: SWB5-023 Bounded light selection

When the light planner receives a list above the active resource limit, the Jenevelle light planner shall select the deterministic bounded light list.

#### Scenario: Acceptance

- **GIVEN** A scene with more lights than the device profile permits and equal-priority ties.
- **WHEN** Shuffle input order and render the same frame on each backend.
- **THEN** The same sorted IDs, overflow count and in-bounds packed bytes appear in every run.

#### Scenario: Negative control

- **GIVEN** A tie resolved by insertion order or an overrun of the final slot.
- **WHEN** Compare selected IDs and canaries.
- **THEN** The order or byte-bound control fails.

### Requirement: SWB5-024 Per frame shadow casters

When a shadow map is rendered, the Jenevelle shadow planner shall submit the profiled caster set for the current pose.

#### Scenario: Acceptance

- **GIVEN** A platform and an animated skinned rig with a masked caster.
- **WHEN** Capture depth and receiver shadows at two declared clip samples.
- **THEN** The depth moves with the rig and the mask holes survive without shift in pass order.

#### Scenario: Negative control

- **GIVEN** The bind pose reused for caster geometry or the mask skipped.
- **WHEN** Compare shadow region masks over both samples.
- **THEN** The mutant changes the receiver mask beyond the profile.

### Requirement: SWB5-025 Cascaded shadow fitting

When the active camera changes, the Jenevelle shadow planner shall fit the configured directional cascades to its current frustum.

#### Scenario: Acceptance

- **GIVEN** A moving perspective camera and a caster spanning a cascade split.
- **WHEN** Inspect split distances, fitted receiver bounds and texel-snapped transforms.
- **THEN** Splits are monotonic, covered receivers remain inside the cascade and sub-texel camera movement preserves the snapped origin.

#### Scenario: Negative control

- **GIVEN** An unsnapped origin or a clipped final cascade.
- **WHEN** Run the camera rail and inspect receiver coverage.
- **THEN** Jitter or coverage loss is detected.

### Requirement: SWB5-026 Shadow filtering and bias

When a shadowed surface is sampled, the Jenevelle shadow evaluator shall apply the profiled PCF and slope bias rule.

#### Scenario: Acceptance

- **GIVEN** A lit plane, a grazing receiver and a contact wedge with analytic shadow coverage. Pin depth and slope bias, the PCF edge band, and the depth format independently for each tested backend profile.
- **WHEN** Render each backend and depth-format pair and compare its classified shadow mask outside its pinned edge band.
- **THEN** The configured taps match the profile and the count of acne and detached-shadow pixels outside that profile's edge band is zero.

#### Scenario: Negative control

- **GIVEN** A forced zero bias and a separately forced excess bias on each pinned backend and depth-format pair.
- **WHEN** Repeat the mask classification with the corresponding edge band.
- **THEN** The controls detect acne and detached contact respectively on each pair.

### Requirement: SWB5-027 Shadow resource capability gate

If a shadow allocation exceeds the active backend resource profile, then the Jenevelle shadow planner shall refuse that shadow allocation.

#### Scenario: Acceptance

- **GIVEN** A selected shadow degraded profile and a request beyond its texture or layer budget.
- **WHEN** Run resource admission before device allocation.
- **THEN** The request yields the typed shadow capability diagnostic and the declared retained lighting mode.

#### Scenario: Negative control

- **GIVEN** A truncated allocation presented as a complete shadow set.
- **WHEN** Inspect render-plan and evidence records.
- **THEN** The mismatch causes refusal before submission.

### Requirement: SWB5-028 Shadow pass order

When the shadow planner schedules a frame, the Jenevelle pass planner shall emit shadow passes in stable dependency order.

#### Scenario: Acceptance

- **GIVEN** Two directional casters plus a spot and point caster with stable IDs.
- **WHEN** Permute inputs and compare the planned cascade and point-face sequences.
- **THEN** Each face mask and output slice appears once in the canonical order before its consumer.

#### Scenario: Negative control

- **GIVEN** Two faces write the same layer or a shadow read is scheduled first.
- **WHEN** Validate the graph.
- **THEN** The duplicate-write or read-before-write mutant fails.

### Requirement: SWB5-029 Punctual shadow projections

When a point or spot light casts a shadow, the Jenevelle shadow renderer shall use the profiled light projection.

#### Scenario: Acceptance

- **GIVEN** A spot cone and asymmetric point occluders across adjacent cube faces, with depths near both canonical clip boundaries.
- **WHEN** Capture shadow depth and receiver masks using the declared coordinate conversions and frozen shadow depth formats.
- **THEN** The spot projection, point face adjacency and near/far behavior match the reference masks on both backends.

#### Scenario: Negative control

- **GIVEN** A WebGPU shader using the WebGL2 minus-one-to-one Z projection unchanged, and a WebGL2 shader with an extra flip of render-target V.
- **WHEN** Run the fixtures separately and compare clipping, receiver masks and face adjacency.
- **THEN** The depth and orientation controls detect their corresponding mutants.
