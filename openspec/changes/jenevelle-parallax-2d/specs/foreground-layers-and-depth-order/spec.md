# Foreground layers and depth order

## ADDED Requirements

### Requirement: SWBP-006 Foreground depth admission

If a layer scrolls faster than the world on either axis at gameplay depth or behind it, then the Jenevelle parallax planner shall refuse the layer configuration.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A layer with a factor above 1 and a depth above gameplay.
- **WHEN** Submit its profile before creating any draw resources.
- **THEN** The planner admits the foreground layer.

#### Scenario: Negative control

- **GIVEN** The same layer at gameplay depth and below it.
- **WHEN** Submit each invalid depth.
- **THEN** Both submissions give a typed refusal and preserve the active plan.

### Requirement: SWBP-007 Stable compositing order

The Jenevelle parallax compositor shall order draws by the profiled back-to-front depth order.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Overlapping sky, background, gameplay and foreground layers with equal-depth peers.
- **WHEN** Submit the same scene through both backends with reordered preparation completion.
- **THEN** Draw order is sky, background, gameplay, foreground and the authored ordinal resolves equal depth within each plane.

#### Scenario: Negative control

- **GIVEN** A control reverses the depth sort or breaks its tie using readiness order.
- **WHEN** Read the draw list and overlapping pixels.
- **THEN** The trace rejects the wrong group or tie order.

### Requirement: SWBP-008 Foreground alpha occlusion

When a foreground texel overlaps gameplay, the Jenevelle parallax compositor shall apply source-over coverage from the texel alpha.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Foreground texels with zero, partial and full alpha over a known gameplay swatch.
- **WHEN** Read back the overlapping positions under the same layer order.
- **THEN** Zero alpha exposes gameplay, partial alpha matches the linear source-over reference and full alpha covers gameplay.

#### Scenario: Negative control

- **GIVEN** A control forces all foreground texels opaque.
- **WHEN** Compare the transparent and partial intersections with the reference.
- **THEN** Both intersections fail the pixel control.

### Requirement: SWBP-009 Elevated foreground margin

When a foreground configuration uses faster-than-world scroll, the Jenevelle parallax planner shall reserve its configured elevated coverage margin.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A gameplay margin and a larger configured foreground margin for the other layer at equal geometry.
- **WHEN** Pan forward and backward and inspect the reserved repeat or chunk span before draw.
- **THEN** The foreground span uses the larger margin on both edges.

#### Scenario: Negative control

- **GIVEN** A foreground production profile selects the gameplay margin or a smaller one.
- **WHEN** Validate that profile.
- **THEN** The planner refuses the configuration before replacing the active span.
