# Seamless tiling and repeat

## ADDED Requirements

### Requirement: SWBP-010 Continuous repeat axes

Where a layer enables repeat, the Jenevelle parallax renderer shall cover the enabled repeat axes across the viewport.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A seamless asymmetric tile with both repeat axes enabled and its boundaries visible.
- **WHEN** Pan through positive and negative horizontal and vertical tile boundaries and capture seam pixels.
- **THEN** The enabled axes keep continuous coverage and each boundary matches wrapped reference sampling.

#### Scenario: Negative control

- **GIVEN** A control wraps the horizontal coordinate but clamps the vertical coordinate at the tile edge.
- **WHEN** Pan through a vertical boundary.
- **THEN** The asymmetric edge pixels fail the two-axis reference.

### Requirement: SWBP-011 Euclidean phase

The Jenevelle parallax phase kernel shall return the Euclidean phase for each signed position and positive period.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** Positions on both sides of zero, exact multiples and signed extremes with positive periods.
- **WHEN** Compare quotient and phase with exact integer floor division on each axis.
- **THEN** The decomposition reconstructs the position and the phase is in the half-open interval from zero to the period.

#### Scenario: Negative control

- **GIVEN** A control uses truncating remainder for a negative nonmultiple.
- **WHEN** Run the negative-origin fixture.
- **THEN** The checker detects a negative or incorrect phase.

### Requirement: SWBP-012 Travel independent phase

When a camera returns to a previously sampled position, the Jenevelle parallax planner shall reproduce the same local repeat phase.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A path with large signed coordinates beyond exact Double integer precision and reproducible fractional offsets.
- **WHEN** Run the path in both directions across period boundaries and compare the resulting phases at identical snapshots.
- **THEN** Each phase matches the exact rational reference and both visits match before GPU conversion.

#### Scenario: Negative control

- **GIVEN** A control converts the absolute origin to Double or accumulates fractional deltas.
- **WHEN** Run the same path and compare with the exact phase.
- **THEN** The first lost coordinate or accumulated phase change fails.

### Requirement: SWBP-013 Repeat and chunk phase parity

When the same strip is drawn by repeat and by chunks, the Jenevelle parallax renderer shall match their wrapped positions within the profiled tolerance.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The same divisible strip in repeat and chunk modes at signed offsets near a seam.
- **WHEN** Compare the art positions with cyclic distance modulo the strip width.
- **THEN** The positions agree within 0.01 px.

#### Scenario: Negative control

- **GIVEN** A control changes one chunk phase by a full pixel.
- **WHEN** Compare around the seam.
- **THEN** The cyclic error exceeds 0.01 px.

### Requirement: SWBP-014 Invalid dimension refusal

If a repeat period or chunk dimension is nonpositive or a chunk width does not divide its strip width, then the Jenevelle parallax planner shall refuse the layer configuration.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Positive repeat dimensions and a positive chunk width that divides the strip width.
- **WHEN** Submit the geometry profile.
- **THEN** The planner admits the geometry and constructs its phase domain.

#### Scenario: Negative control

- **GIVEN** Separate controls supply zero, a negative dimension and a nondividing width.
- **WHEN** Submit each invalid profile.
- **THEN** Each submission returns a typed refusal before division or allocation, with the active plan preserved.

### Requirement: SWBP-015 Nonfinite input refusal

If a parallax transform input is nonfinite, then the Jenevelle parallax planner shall refuse the frame update.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A committed frame with finite camera, scroll and extent values.
- **WHEN** Prepare the frame in repeat and chunk modes.
- **THEN** Both modes publish a valid plan.

#### Scenario: Negative control

- **GIVEN** Individual inputs contain NaN or either infinity.
- **WHEN** Inject each value into the candidate transform data.
- **THEN** The current plan remains active and no partial resource or phase update appears.
