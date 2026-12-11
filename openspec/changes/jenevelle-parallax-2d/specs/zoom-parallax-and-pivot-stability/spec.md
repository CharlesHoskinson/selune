# Zoom parallax and pivot stability

## ADDED Requirements

### Requirement: SWBP-022 Depth coupled growth

When camera zoom changes, the Jenevelle parallax planner shall apply the profiled depth-coupled layer growth.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A fixed camera center with sky, gameplay and foreground scroll factors.
- **WHEN** Read the on-screen scale and layer-local scale at each zoom sample.
- **THEN** The screen growth equals 1 + (zoom - 1) * scroll. Layer scale equals growth divided by camera zoom.

#### Scenario: Negative control

- **GIVEN** A control applies the full camera zoom to every layer.
- **WHEN** Compare sky and foreground scales with the oracle.
- **THEN** The two affected scales fail.

### Requirement: SWBP-023 Screen center pivot

When only zoom changes, the Jenevelle parallax planner shall keep the same layer point at the screen center.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** An off-origin camera center, unequal scroll axes and a unique marker under the pivot.
- **WHEN** Sweep admitted zoom values across unity.
- **THEN** The marker stays at the screen center for each snapshot.

#### Scenario: Negative control

- **GIVEN** A control scales around the origin or a tile corner.
- **WHEN** Repeat the off-origin zoom sweep.
- **THEN** The marker moves away from the screen center.

### Requirement: SWBP-024 Zoom adjusted coverage

When a valid zoom changes the visible layer interval, the Jenevelle parallax planner shall cover the zoom-adjusted viewport.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A viewport near a tile boundary at the admitted zoom extremes.
- **WHEN** Measure the visible interval and the repeat or chunk span on each enabled axis.
- **THEN** The visible width equals view width divided by growth, and the published geometry covers that interval without a gap.

#### Scenario: Negative control

- **GIVEN** A control uses unzoomed width during zoom-out.
- **WHEN** Run the wider viewport case.
- **THEN** The uncovered edge fails the coverage oracle.

### Requirement: SWBP-025 Zoom growth vector

When the camera uses the profiled zoom factor, the Jenevelle parallax planner shall match the exact SpriteCook growth vector.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Zoom 1.75 and scroll factors 0, 0.08, 0.27, 0.60, 1 and 1.45.
- **WHEN** Compare the unrounded scale values with the rational growth oracle.
- **THEN** The exact results are 1.00, 1.06, 1.2025, 1.45, 1.75 and 2.0875.

#### Scenario: Negative control

- **GIVEN** A control rounds growth to two decimal places before applying the transform.
- **WHEN** Compare the scale and its visualized decimal representation separately.
- **THEN** The exact check detects the premature rounding.

### Requirement: SWBP-026 Invalid zoom refusal

If camera zoom or computed layer growth is nonpositive, then the Jenevelle parallax planner shall refuse the zoom update.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Positive zoom and positive finite growth for an admitted scene.
- **WHEN** Commit the new camera zoom.
- **THEN** The planner publishes a valid interval and transform.

#### Scenario: Negative control

- **GIVEN** Separate controls supply zero zoom, negative zoom and positive zoom with zero or negative foreground growth.
- **WHEN** Submit each value.
- **THEN** The planner refuses before division, leaves the active snapshot intact and emits no partial draw.
