# Lighting shadow arrays and IBL

## ADDED Requirements

### Requirement: SWB6-046 Deterministic bounded light selection

When a populated scene submits light candidates for a view, the Jenevelle lighting planner shall pack up to sixty-four lights in deterministic priority and stable-identifier order and report the overflow count.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A populated view submitting sixty-five or more valid light candidates with mixed priorities and stable identifiers.
- **WHEN** Run the Jenevelle lighting planner to select and pack the canonical 80-byte std140 light buffer for the view.
- **THEN** The planner packs at most sixty-four lights in deterministic priority and stable-identifier tie-break order, matches the canonical UBO layout digest, and reports the exact overflow count of dropped candidates.

#### Scenario: Negative control

- **GIVEN** Sixty-five equal-priority light candidates submitted in multiple shuffled input permutations.
- **WHEN** Run the lighting planner on each permutation and compare the selected stable identifiers and reported overflow counts.
- **THEN** Every permutation publishes the identical ordered list of sixty-four stable identifiers and an overflow count of one, while a fault control that breaks ties by input order fails permutation invariance.

### Requirement: SWB6-047 Canonical multi type light execution and unknown refusal

If a light descriptor names a light type outside the admitted directional, point, spot, ambient, hemisphere and rectangular set, then the Jenevelle runtime shall refuse the frame with a typed refusal record rather than aliasing the light to directional shading.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Valid scene light lists exercising directional, point, spot, ambient, hemisphere and rectangular light types across up to sixty-four packed entries, including a fixture where slot sixty-four is the sole active emitter.
- **WHEN** Execute the canonical light block in the Jenevelle runtime and compare lit regions against the CPU lighting oracle.
- **THEN** Every admitted light type evaluates its own canonical shading branch within tolerance, spot cones remain dark outside their outer angle, and slot sixty-four illuminates its target region visibly as sole emitter.

#### Scenario: Negative control

- **GIVEN** Two fault controls: a scene submitting an unknown light type tag outside the six admitted types, and a legacy-aliasing control that evaluates a spot light through the directional branch or drops lights past slot four.
- **WHEN** Submit each control to the runtime admission check and regional lighting comparison.
- **THEN** The runtime refuses the unknown light tag with a typed refusal record without issuing a mis-shaded draw, the directional-alias control fails outside the spot outer cone, and the four-light cap control fails the slot-sixty-four sole-emitter test.

### Requirement: SWB6-048 Point light inverse square falloff parity

The Jenevelle runtime lighting shader shall evaluate point-light distance attenuation using the canonical inverse-square formula defined by the MoonBit lighting profile.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A point light positioned above a multi-distance calibration plane spanning near-field, mid-field and cutoff-range sample points.
- **WHEN** Render the calibration plane with the Jenevelle runtime lighting shader and compare linear radiance at each distance against the MoonBit lighting profile CPU oracle.
- **THEN** Sampled irradiance follows the canonical inverse-square attenuation with Frostbite range windowing and matches the MoonBit CPU oracle within the declared tolerance across all distances.

#### Scenario: Negative control

- **GIVEN** A fault control that substitutes the softened runtime distance denominator formula in the point-light attenuation shader.
- **WHEN** Evaluate the same multi-distance calibration plane against the MoonBit lighting profile oracle.
- **THEN** Near-field and mid-field radiance errors exceed the declared tolerance and fail the parity check.

### Requirement: SWB6-049 Rectangular area light LTC shading

Where a scene includes an admitted rectangular area emitter, the Jenevelle lighting shader shall reproduce the linearly transformed cosine irradiance across width, height, orientation and surface roughness sweeps.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Calibration scenes containing an admitted rectangular area emitter swept across emitter width, height, surface orientation and material roughness ladders on metallic and dielectric receivers.
- **WHEN** Render each sweep configuration with the LTC lookup tables and compare specular highlight shape and irradiance against the reference LTC oracle.
- **THEN** Highlight extent, orientation anisotropy and roughness-dependent falloff match the reference LTC irradiance within the declared tolerance across every sweep point.

#### Scenario: Negative control

- **GIVEN** Two fault controls: replacing the rectangular emitter with an equal-flux point light at the rectangle center, and swapping the two LTC lookup tables in the shader bindings.
- **WHEN** Render the width, orientation and roughness sweep fixtures with each fault control and compare against the reference LTC oracle.
- **THEN** Both the equal-flux point-light substitution and the swapped LTC lookup-table control diverge from the reference highlight geometry and radiance beyond tolerance.

### Requirement: SWB6-050 Directional cascaded shadow map splits

Where a directional light enables cascaded shadows, the Jenevelle shadow renderer shall render three to four texel-snapped cascades whose coverage matches the reference across split boundaries without shimmer.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A directional shadow-casting light configured with three or four cascades, a shadow caster positioned across cascade split boundaries, and a camera translating by sub-texel increments.
- **WHEN** Render the directional cascades into the depth texture array, evaluate receiver shadow coverage across split boundaries, and compare consecutive sub-texel camera frames.
- **THEN** Shadow coverage matches the reference across every split boundary without seam steps above tolerance, and texel-snapped cascade origins keep shadow edges stable without temporal shimmer.

#### Scenario: Negative control

- **GIVEN** Two fault controls: moving a caster across a cascade split with mismatched cascade bounds, and disabling shadow-origin texel snapping under sub-texel camera translation.
- **WHEN** Evaluate split-boundary coverage and frame-to-frame shadow-edge variance on both controls.
- **THEN** The split-boundary check detects coverage discontinuity on the mismatched split control, and the temporal stability check detects edge shimmer exceeding tolerance when texel snapping is disabled.

### Requirement: SWB6-051 Layered spot shadow projection

Where a spot light enables shadow casting, the Jenevelle shadow renderer shall render and sample its assigned perspective depth-array layer within the outer cone angle.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Two differently aimed shadow-casting spot lights with distinct assigned layers in the depth texture array and occluders placed inside each light cone.
- **WHEN** Render each spot light perspective depth layer and sample shadow occlusion across the lit receivers using the canonical bias profile.
- **THEN** Each spot light casts accurate perspective shadows from its own assigned depth-array layer inside its outer cone with zero light leakage outside the cone and zero surface acne.

#### Scenario: Negative control

- **GIVEN** Two fault controls: swapping the assigned depth-array layers between the two differently aimed spot lights, and zeroing the shadow depth bias on a sloped receiver.
- **WHEN** Run the shadow mask classifier on both fault controls.
- **THEN** The layer-swap control fails the per-light occlusion mask comparison, and the zero-bias control triggers detected shadow acne violations.

### Requirement: SWB6-052 Six face point shadow occlusion

Where a point light enables omnidirectional shadow casting, the Jenevelle shadow renderer shall evaluate occlusion across all six assigned cube faces without seam discontinuities.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A shadow-casting point light surrounded by distinguishable blockers positioned across all six cube faces and straddling cube-face seam edges.
- **WHEN** Render all six assigned depth-array face layers and evaluate omnidirectional shadow occlusion on the surrounding enclosure.
- **THEN** Every blocker casts its reference shadow silhouette on its corresponding cube face, and occlusion transitions continuously across face seams without gaps or steps.

#### Scenario: Negative control

- **GIVEN** A fault control that binds only a single depth map or omits an opposite face layer while distinct blockers sit on opposite faces and along a cube seam.
- **WHEN** Run the omnidirectional shadow mask check across all six face regions and seam strips.
- **THEN** The checker detects missing opposite-face shadows and seam discontinuity errors exceeding tolerance.

### Requirement: SWB6-053 Deterministic shadow layer budget degradation

When requested shadow casters exceed the available depth-array layer budget, the Jenevelle shadow planner shall allocate disjoint live layer spans in deterministic priority order and record every degraded caster.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** Shadow-casting directional cascades, spot lights and six-face point lights whose total requested layers exceed the backend depth-array layer budget.
- **WHEN** Execute the Jenevelle shadow planner and inspect the published live layer spans and degradation report.
- **THEN** Every admitted caster owns a pairwise-disjoint contiguous layer span within the budget in deterministic priority order, and every unallocated or reduced caster is explicitly listed in the degradation record.

#### Scenario: Negative control

- **GIVEN** A shadow plan state with exactly five free depth-array layers remaining and an incoming request for a six-face point shadow caster.
- **WHEN** Submit the six-face point shadow request to the shadow planner.
- **THEN** The planner refuses partial allocation of five layers, preserves all previously allocated disjoint spans intact, and records the point shadow caster as degraded.

### Requirement: SWB6-054 Rotated IBL irradiance specular and skybox background

The Jenevelle environment pipeline shall apply the commanded environment yaw rotation identically to diffuse irradiance, roughness-mipped specular reflections and optional blurred skybox backgrounds.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A calibrated directional HDR environment rendered with diffuse and roughness-ladder metallic spheres and an optional blurred 3D skybox background at zero degrees and ninety degrees commanded yaw rotation.
- **WHEN** Rotate the environment by ninety degrees and measure diffuse irradiance lobes, roughness-mipped specular highlight centroids and blurred skybox orientation, then toggle the skybox background off.
- **THEN** Diffuse irradiance, specular reflections across every roughness mip and the blurred skybox background all shift together by ninety degrees within tolerance, and disabling the background restores the configured clear color.

#### Scenario: Negative control

- **GIVEN** Three fault controls: injecting a fifteen-degree yaw offset mutant into specular PMREM sampling while leaving diffuse irradiance unchanged, leaving the environment unrotated under a ninety-degree yaw command, and leaving the skybox active when background rendering is disabled.
- **WHEN** Run the rotated IBL alignment check and background-off clear-color check across all three controls.
- **THEN** The alignment checker flags the fifteen-degree yaw offset and unrotated environment mutants, and the background check detects clear-color mismatch when the skybox remains drawn.
