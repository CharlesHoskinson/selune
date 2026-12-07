# Atmospheric perspective haze

## ADDED Requirements

### Requirement: SWBP-027 Sky row lookup texture

The Jenevelle haze planner shall build a nearest-filtered sky row-average lookup texture.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A sky fixture with varying columns and deliberately different adjacent rows.
- **WHEN** Build the lookup and compare its dimensions and samples with the linear row-average oracle.
- **THEN** A one-pixel-wide texture holds each row average, and nearest sampling selects the expected row without cross-row filtering.

#### Scenario: Negative control

- **GIVEN** A control uses one average for the whole sky or enables linear row filtering.
- **WHEN** Read distinct adjacent rows at their off-center screen coordinates.
- **THEN** The checker detects the color or filtering mismatch.

### Requirement: SWBP-028 Vertical alpha bounds

When a layer contains visible art, the Jenevelle haze planner shall derive its vertical bounds from alpha coverage.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A cropped asset with fully transparent padding above and below nonzero-alpha rows.
- **WHEN** Measure the art bounds in its local pixel coordinates.
- **THEN** Top is the first row with any positive alpha and bottom is one past the last such row.

#### Scenario: Negative control

- **GIVEN** A control uses texture extent or treats the last occupied row as the exclusive bound.
- **WHEN** Compare the resulting bounds with the fixture mask.
- **THEN** The injected bound fails and a fully transparent fixture bypasses haze without division.

### Requirement: SWBP-029 Linear sky blend

Where a layer enables haze, the Jenevelle haze shader shall blend source color toward the selected sky row using the profiled mist weight.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A layered fixture with alternating dark and light pixels and nonzero mist.
- **WHEN** Compare both shaders against the linear reference over the art height.
- **THEN** Color approaches the corresponding sky row with the specified clamped strength and normalized height weight.

#### Scenario: Negative control

- **GIVEN** A control multiplies RGB by a distant color or skips a weight clamp.
- **WHEN** Run the high-contrast and saturation fixtures.
- **THEN** The changed outputs fail the per-channel reference.

### Requirement: SWBP-030 Bit exact alpha plane

The Jenevelle haze shader shall preserve the input alpha bits through the haze operation.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Transparent, partially transparent and opaque texels with finite normalized samples.
- **WHEN** Enable haze and compare alpha at the shader output before compositing.
- **THEN** The output alpha bits equal the fetched input alpha bits at every probe.

#### Scenario: Negative control

- **GIVEN** A control multiplies alpha by the inverse haze weight.
- **WHEN** Compare all alpha probes.
- **THEN** The partial and opaque texels expose the alpha change.

### Requirement: SWBP-031 Screen row lookup

Where a layer is cropped or atlas-packed or displaced vertically, the Jenevelle haze shader shall select its sky lookup row from screen position.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Equivalent pixels in aligned, cropped, atlas-packed and vertically shifted layer instances.
- **WHEN** Render the variants at matching screen rows and compare the sky lookup with the screen reference.
- **THEN** Each variant samples the sky directly behind that screen row while its mist uses local art height.

#### Scenario: Negative control

- **GIVEN** A control derives the sky row from atlas or local texture coordinates.
- **WHEN** Render a shifted crop against distinct sky rows.
- **THEN** The recorded sky row or the blended pixel differs from the reference.

### Requirement: SWBP-032 Independent layer parameters

When two layers share source art, the Jenevelle haze planner shall retain independent haze parameters for each layer.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Two layer identities share a texture but have different amount, mist and bounds.
- **WHEN** Change one layer parameter and submit both layers in the same frame.
- **THEN** Only that layer's parameter block and shade output change.

#### Scenario: Negative control

- **GIVEN** A control mutates a single shared material parameter block.
- **WHEN** Compare the other layer's before and after swatches.
- **THEN** The unaffected layer fails its identity check.

### Requirement: SWBP-033 Zero haze identity

Where haze weight is zero, the Jenevelle haze shader shall return the source pixel bit for bit.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A fixture with amount and mist set to zero and a separate case with global strength set to zero.
- **WHEN** Compare source and output bits at both shader endpoints.
- **THEN** Both controls return exactly the source RGB and alpha bits.

#### Scenario: Negative control

- **GIVEN** A control still perturbs RGB through quantization or color conversion in the zero-weight branch.
- **WHEN** Compare the two disabled cases.
- **THEN** The bit comparison fails.

### Requirement: SWBP-034 Full haze sky identity

Where strength and amount equal one, the Jenevelle haze shader shall return the selected sky row color.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Unit strength and amount with valid mist, plus different source and sky colors.
- **WHEN** Probe every selected opaque RGB sample before final encoding.
- **THEN** The RGB bits equal the selected sky RGB bits and the separate alpha invariant still holds.

#### Scenario: Negative control

- **GIVEN** A control uses the wrong sky row or applies a reduced mixture at full weight.
- **WHEN** Run full haze across different sky rows.
- **THEN** The RGB comparison fails.

### Requirement: SWBP-035 Mountain top blend vector

When the profiled mountain top row is shaded, the Jenevelle haze shader shall match the SpriteCook reference blend within the profiled tolerance.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The first nontransparent art row with amount 0.80, mist 0.20 and unit strength.
- **WHEN** Measure the result against the half-row-centered reference mix at that art row.
- **THEN** Each normalized RGB channel differs by at most 1/255.

#### Scenario: Negative control

- **GIVEN** A control uses zero mist or the next sky row on a fixture chosen to separate the outcomes.
- **WHEN** Compare the same top row with the reference.
- **THEN** The corrupted color exceeds the reference tolerance.

### Requirement: SWBP-036 Gameplay haze bypass

When the scene toggles atmospheric haze, the Jenevelle compositor shall preserve the ground and player pixel data.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** An unchanged camera and lighting with ground and player draws plus a hazed background.
- **WHEN** Compare gameplay RGBA before compositing and sample unoccluded opaque gameplay pixels of each final image.
- **THEN** Both gameplay draws and the visible opaque gameplay samples remain bit-identical.

#### Scenario: Negative control

- **GIVEN** A control routes ground or player draws through the haze material.
- **WHEN** Compare on and off outputs for that draw.
- **THEN** The changed gameplay sample fails.

### Requirement: SWBP-037 Single display encode

The Jenevelle post-processing pipeline shall encode the hazed linear output to sRGB exactly once.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A known linear sky and layer swatch through the haze, compositor and existing output stage.
- **WHEN** Read the linear intermediate and final display values on both backends.
- **THEN** The intermediate matches the linear blend and the final values match the single v5 output transform.

#### Scenario: Negative control

- **GIVEN** A control adds an early haze shader sRGB encode or repeats the final transfer.
- **WHEN** Compare intermediate and final swatches.
- **THEN** The relevant swatch detects the extra transfer.
