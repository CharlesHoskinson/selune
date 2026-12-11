# PBR materials and texture pipeline

## ADDED Requirements

### Requirement: SWB6-019 Material extension refusal isolation

If a material requests an unsupported required slot or extension, then the Jenevelle material admission validator shall refuse the update with a typed refusal record and preserve the active material.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** An admitted glTF material is active on the scene and a subsequent material payload declares an unsupported required extension or references a missing required resource slot.
- **WHEN** Submit the invalid material payload to the Jenevelle material admission validator and inspect the refusal record and active material state.
- **THEN** The validator returns a typed refusal record naming the failing requirement while the previously admitted material state and rendered frame hash remain unchanged.

#### Scenario: Negative control

- **GIVEN** A material payload binds a required texture slot to TEXCOORD_1 on a mesh primitive that provides only TEXCOORD_0.
- **WHEN** Submit the payload to the admission validator and compare against a permissive mutant that falls back to TEXCOORD_0 or overwrites the active material.
- **THEN** The validator rejects the payload with a missing UV set refusal and preserves the active material, whereas the permissive mutant fails the isolation check.

### Requirement: SWB6-020 Per slot UV set and affine transform

The Jenevelle material shader shall sample each active texture slot using its declared UV set index and affine KHR texture transform matrix.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A glTF primitive provides both TEXCOORD_0 and TEXCOORD_1 attributes and assigns per-slot KHR_texture_transform offset, rotation, scale and texCoord overrides across material slots.
- **WHEN** Pack the UV table entries and render the Khronos texture-transform and multi-UV reference fixtures.
- **THEN** Each sampled region matches the expected transformed UV0 or UV1 color and occlusion values within the pinned tolerance.

#### Scenario: Negative control

- **GIVEN** Distinct checkerboard textures are bound to UV0 and UV1 with an affine rotation applied exclusively to the occlusion slot.
- **WHEN** Render the fixture under a UV0-only mutant and an identity-transform mutant.
- **THEN** Both mutants fail region color and occlusion comparisons against the reference capture.

### Requirement: SWB6-021 Fragment and vertex texture unit budget

The Jenevelle resource binder shall enforce queried fragment, vertex and combined texture-unit limits across all active material, deformation, IBL and shadow slots before shader compilation.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A fully extended PBR material variant with IBL maps, comparison shadow array, pass-exclusive unit 15 assignment and vertex deformation textures is prepared for a device with a 16-unit fragment floor.
- **WHEN** Plan texture-unit assignments and verify lossless channel packs against sampler, UV set, transform, dimension and mip compatibility receipts before shader compilation.
- **THEN** Every admitted variant stays within the queried fragment, vertex and combined unit limits and never binds mutually exclusive SSAO and opaque-snapshot targets simultaneously.

#### Scenario: Negative control

- **GIVEN** A material variant assigns distinct samplers or UV transforms to channels proposed for packing, or requests one texture unit above the queried stage limit.
- **WHEN** Run the pre-compile resource binder and unit-budget verifier on each offending variant.
- **THEN** The binder refuses both variants before shader compilation rather than emitting an over-budget or incompatibly packed binding plan.

### Requirement: SWB6-022 Unlit material light independence

Where a material selects the unlit extension, the Jenevelle renderer shall emit its pre-output base color unchanged across light, shadow and environment rig changes.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A glTF mesh using KHR_materials_unlit is placed in a scene alongside directional lights, cast shadows and an IBL environment rig.
- **WHEN** Capture linear pre-output and presented frames across two distinct lighting, shadow and environment intensity configurations.
- **THEN** The unlit mesh pixels remain identical across all light and environment changes while honoring base color factors, textures and alpha modes.

#### Scenario: Negative control

- **GIVEN** The unlit mesh is rendered next to a lit PBR control mesh while directional light and environment intensities sweep across their range.
- **WHEN** Execute a light-multiply mutant that shades the unlit primitive through the lit PBR path and measure pixel delta on both meshes.
- **THEN** The lit control mesh responds to the sweep as expected and the verifier detects pixel drift on the unlit mesh under the mutant.

### Requirement: SWB6-023 Sheen and dielectric specular lobes

Where a material enables sheen or dielectric specular extensions, the Jenevelle PBR shader shall match the reference lobe radiance for each factor and texture across incidence angles.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Material fixtures enable KHR_materials_sheen with color and roughness maps and KHR_materials_specular with factor and color maps across normal and grazing view angles.
- **WHEN** Render the extension suite with Charlie sheen NDF, sheen IBL energy conservation and dielectric F0 specular modulation and compare sampled regions against the named reference renderer.
- **THEN** Radiance across normal and grazing incidence regions stays within the pinned color tolerance for every active factor and texture.

#### Scenario: Negative control

- **GIVEN** Baseline captures of the sheen and dielectric specular fixtures at normal and grazing incidence.
- **WHEN** Zero each sheen or specular factor and texture map individually, or disable the extension lobe in the shader, and measure region radiance deltas.
- **THEN** Every zeroed or ignored control diverges from the baseline by more than the pinned tolerance.

### Requirement: SWB6-024 Independent clearcoat roughness and normal maps

Where a material enables clearcoat maps, the Jenevelle PBR shader shall sample the clearcoat intensity, clearcoat roughness and clearcoat normal textures independently from the base layer.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A KHR_materials_clearcoat fixture specifies distinct base normal, base roughness, clearcoat intensity, clearcoat roughness and clearcoat normal maps with a non-unit clearcoat normal scale.
- **WHEN** Render the dual-layer fixture under directional and environment lighting and sample coat highlight width and perturbed reflection angles.
- **THEN** The clearcoat lobe responds independently to the clearcoat intensity, roughness and normal maps while the base layer retains its own roughness and normal response.

#### Scenario: Negative control

- **GIVEN** The dual-normal clearcoat fixture configured with orthogonal base and coat normal perturbations and spatially varying coat roughness.
- **WHEN** Bind the base normal map to both layers or drop the clearcoat roughness texture and compare against the reference capture.
- **THEN** The dual-normal and coat-roughness checks detect the missing coat perturbation and roughness modulation and fail.

### Requirement: SWB6-025 Production PBR BRDF and multiscatter IBL parity

The Jenevelle shared PBR shader shall reproduce calibrated GGX specular response, multiscatter environment lighting and volume attenuation across the studio reference sweep within the pinned tolerance.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The shared shader generator emits production PBR code driving the executing renderer across the studio metallic, roughness, occlusion and volume reference sweep.
- **WHEN** Render the reference matrix with correlated GGX direct specular, multiscatter IBL roughness mips, crevice occlusion and Beer-Lambert volume absorption and compare against the studio reference envelopes.
- **THEN** Specular highlight intensity, multi-scatter albedo retention, crevice-to-plane occlusion ratio and volume attenuation stay within the pinned tolerances across the sweep.

#### Scenario: Negative control

- **GIVEN** The studio reference sweep with calibrated metallic-roughness spheres and occluded crevices.
- **WHEN** Substitute a single-light diffuse Lambert shader, force constant-1 occlusion, or disable roughness mip selection in the IBL lookup.
- **THEN** Each mutant fails its specular highlight, crevice ratio or roughness-sweep comparison against the reference tolerance.

### Requirement: SWB6-026 Transmission refraction smoothness and attenuation

Where a material enables screen-space transmission and volume absorption, the Jenevelle renderer shall refract the mipped opaque scene snapshot without stair-step aliasing along geometric silhouettes.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A transmissive KHR_materials_transmission and KHR_materials_volume glass mesh is positioned in front of a high-contrast striped reference card.
- **WHEN** Blit the opaque pass into the mipped floating-point scene snapshot and render the refracted mesh with filtered roughness-mip sampling, clamped refraction offsets and thickness-based absorption.
- **THEN** The refracted stripes and glass silhouette satisfy the pinned smoothness and volume attenuation metrics with no stair-step aliasing artifacts.

#### Scenario: Negative control

- **GIVEN** The striped reference card behind the transmissive glass mesh.
- **WHEN** Substitute nearest-neighbor snapshot sampling, force mip level zero regardless of roughness, or remove refraction offset clamping.
- **THEN** Each mutant produces measurable stair-step aliasing or border bleed that fails the transmission smoothness gate.

### Requirement: SWB6-027 Linear texture decode and single display encode

The Jenevelle color pipeline shall decode color textures to linear light, read non-color data textures without sRGB conversion, and apply display encoding once at final presentation.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A calibration scene containing sRGB color textures for base color, emissive, specular color and sheen color alongside linear data textures for normal, metallic-roughness, occlusion, clearcoat and thickness slots, plus a nonlinear grayscale ramp.
- **WHEN** Upload textures using the per-slot transfer table with browser colorspace conversion disabled, execute linear lighting, and apply final display encoding at presentation.
- **THEN** Color slots decode to linear light, data slots preserve exact raw channel values, and the presented calibration ramp matches the single-encoded reference values within the pinned tolerance.

#### Scenario: Negative control

- **GIVEN** The calibration normal-map mesh and nonlinear grayscale ramp fixture.
- **WHEN** Decode the normal map through an sRGB texture format or apply display transfer encoding twice before presentation.
- **THEN** The normal shading bias and double-encoded ramp luminance exceed the pinned tolerance and fail verification.
