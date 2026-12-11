# IBL and PMREM environments

## ADDED Requirements

### Requirement: SWB5-041 Radiance RGBE decoding

When an HDR environment is decoded, the Jenevelle environment decoder shall emit the profiled scene-linear equirectangular pixels.

#### Scenario: Acceptance

- **GIVEN** A legal Radiance RGBE image with known RLE and orientation, a small legacy scanline fixture, and an outdoor sun texel with exactly one finite channel above 65504.
- **WHEN** Decode the exact bytes on the supported targets and encode the half-float upload.
- **THEN** Dimensions and orientation match the reference, only the sun channel clamps to 65504, and the clamp count is one.

#### Scenario: Negative control

- **GIVEN** A truncated scanline and a separate mutant that rejects the legal outdoor fixture, omits the clamp or reports zero clamped channels.
- **WHEN** Run strict decoding and compare the upload and count against the pinned reference.
- **THEN** The malformed input is refused and each incorrect sun treatment fails.

### Requirement: SWB5-042 Diffuse environment irradiance

When an admitted HDR environment is convolved, the Jenevelle irradiance pipeline shall produce the profiled diffuse irradiance map.

#### Scenario: Acceptance

- **GIVEN** A constant HDR and a directional impulse oriented to a known world axis.
- **WHEN** Build the irradiance map and sample all cube axes.
- **THEN** The constant yields the analytic normalization and the impulse aligns with the expected axes.

#### Scenario: Negative control

- **GIVEN** Radiance multiplied by an extra pi or a reversed vertical axis.
- **WHEN** Compare the same samples.
- **THEN** The normalization or orientation control fails.

### Requirement: SWB5-043 Specular environment prefilter

When an HDR environment is prefiltered, the Jenevelle PMREM pipeline shall produce its profiled GGX roughness mip sequence.

#### Scenario: Acceptance

- **GIVEN** A bright HDR impulse and uniform panorama.
- **WHEN** Build the full specular mip sequence with the pinned sample pattern.
- **THEN** Uniform energy remains within bounds and the impulse broadens along the roughness levels.

#### Scenario: Negative control

- **GIVEN** A roughness sampler that always picks level zero.
- **WHEN** Run the roughness ramp test.
- **THEN** The highlight-width sequence fails.

### Requirement: SWB5-044 Split sum BRDF lookup

When an IBL shader evaluates the specular environment lobe, the Jenevelle IBL shader shall apply the profiled split sum BRDF lookup.

#### Scenario: Acceptance

- **GIVEN** A pinned LUT oracle and a roughness by view-angle material sweep.
- **WHEN** Sample LUT texels and compare linear output on each backend.
- **THEN** The scale and bias axes and endpoint interpolation match the oracle within the signed profile.

#### Scenario: Negative control

- **GIVEN** The view-angle and roughness coordinates are swapped.
- **WHEN** Render the sweep.
- **THEN** The asymmetric comparison detects the swap.

### Requirement: SWB5-045 Environment generation identity

When an environment bake completes, the Jenevelle environment cache shall publish one complete bake matching the active generation identity.

#### Scenario: Acceptance

- **GIVEN** Two environment jobs with distinct digests and a device replacement between submission and completion.
- **WHEN** Deliver a late first job after the current job begins.
- **THEN** The current binding uses one complete identity and the old result cannot activate.

#### Scenario: Negative control

- **GIVEN** A result accepted using digest alone during device loss.
- **WHEN** Inspect the active map and resource audit.
- **THEN** The old-generation activation is detected.

### Requirement: SWB5-046 Analytic environment fallback

If the active scene has no admitted HDR environment, then the Jenevelle IBL renderer shall select the profiled analytic hemisphere environment.

#### Scenario: Acceptance

- **GIVEN** Identical scene state with no environment, a refused HDR and a valid HDR.
- **WHEN** Run environment selection after each case.
- **THEN** The first two use the same deterministic fallback and the valid map appears only after a complete bake.

#### Scenario: Negative control

- **GIVEN** A blank map presented as valid HDR or an absent map causing undefined lighting.
- **WHEN** Inspect status and sample the grayball.
- **THEN** The reported mode or pixels fail.

### Requirement: SWB5-047 Environment resource admission

If an environment bake exceeds the profiled memory budget, then the Jenevelle IBL planner shall refuse the bake request.

#### Scenario: Acceptance

- **GIVEN** A known mip allocation within the profile and one above its byte budget.
- **WHEN** Preflight both with the same device limits.
- **THEN** Only the in-budget bake reaches allocation and the original environment stays active on refusal.

#### Scenario: Negative control

- **GIVEN** An overflow in mip byte accumulation or a missing level counted as free.
- **WHEN** Run boundary and overflow controls.
- **THEN** The resource checker detects the invalid plan.

### Requirement: SWB5-048 Environment chunk identity

When the first HDR environment is requested, the Jenevelle environment loader shall verify its deferred chunk identity before admitting the bake.

#### Scenario: Acceptance

- **GIVEN** A static SSR route and a later request for the pinned HDR chunk.
- **WHEN** Record requests, verify the digest and trigger PMREM.
- **THEN** The initial loader excludes the chunk and the later verified bytes alone reach the baker.

#### Scenario: Negative control

- **GIVEN** A mutated chunk with its original filename or an eager preload on the first response.
- **WHEN** Run the digest and network-event checks.
- **THEN** The first input is refused and the eager request fails its ordering check.
