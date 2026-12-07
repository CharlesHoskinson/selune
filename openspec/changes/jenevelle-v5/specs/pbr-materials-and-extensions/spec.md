# PBR materials and glTF extensions

## ADDED Requirements

### Requirement: SWB5-001 Metallic roughness material

When a glTF metallic roughness material is decoded, the Jenevelle material decoder shall construct the linear material record specified by the glTF profile.

#### Scenario: Acceptance

- **GIVEN** A fixture with base color, packed metallic roughness, ordinary and ignored channels, all optional maps and a default-only sibling.
- **WHEN** Decode both and sample the same UVs on JS and WasmGC.
- **THEN** The fields, defaults and decoded channels match the pinned Khronos sample and reference table.

#### Scenario: Negative control

- **GIVEN** Base-color texels sampled as linear or metallic read from R.
- **WHEN** Compare the decoded vectors and shaded patches.
- **THEN** The transfer or channel mutant fails the reference check.

### Requirement: SWB5-002 Normal map tangent basis

When a primitive uses a normal map, the Jenevelle material compiler shall construct the profiled tangent basis for that primitive.

#### Scenario: Acceptance

- **GIVEN** Mirrored UV islands with and without valid tangents on a skinned primitive.
- **WHEN** Render signed normal perturbations with supplied tangents and with MikkTSpace generation.
- **THEN** The two paths preserve tangent handedness and produce matching patch normals within the profile tolerance.

#### Scenario: Negative control

- **GIVEN** A fallback that discards tangent sign or uses UV0 for a UV1 normal map.
- **WHEN** Compare mirrored patches under a directional light.
- **THEN** The reversed normal and highlight fail the control.

### Requirement: SWB5-003 Material texture coordinates

When a material uses KHR_texture_transform, the Jenevelle material compiler shall resolve the effective coordinates for each texture slot.

#### Scenario: Acceptance

- **GIVEN** Independent UV0 and UV1 grids with offset, rotation, scale and a transform texCoord override.
- **WHEN** Sample base color, normal and clearcoat maps at selected vertices and pixels.
- **THEN** The CPU and backend UV records match the Khronos transform order and effective set.

#### Scenario: Negative control

- **GIVEN** A missing selected UV set or scale and rotation applied in the opposite order.
- **WHEN** Decode the invalid fixture and compare the order mutant.
- **THEN** The first request is refused and the mutant misses the pinned samples.

### Requirement: SWB5-004 Material coverage and sidedness

When the render planner admits a primitive, the Jenevelle render planner shall assign the profiled coverage and depth policy.

#### Scenario: Acceptance

- **GIVEN** Layered OPAQUE, MASK and BLEND cards, a cutoff-edge texel and a two-sided normal specimen.
- **WHEN** Render both viewing sides and inspect the pass and depth records.
- **THEN** Opaque and masked draws use the prescribed depth-write policy, blend is stable back-to-front and double-sided normals face the viewer correctly.

#### Scenario: Negative control

- **GIVEN** Masked depth written below cutoff or BLEND written into the opaque depth pass.
- **WHEN** Render the overlapping cards and inspect occlusion.
- **THEN** The extra occlusion or wrong coverage is detected.

### Requirement: SWB5-005 Clearcoat lobe

When a material declares KHR_materials_clearcoat, the Jenevelle material compiler shall encode the profiled clearcoat lobe.

#### Scenario: Acceptance

- **GIVEN** Clearcoat factors, roughness and a dedicated normal texture on a scratched sphere.
- **WHEN** Render under a keyed light and compare base and coat highlight ROIs.
- **THEN** The coat highlight and attenuation match the profiled channels and layer order.

#### Scenario: Negative control

- **GIVEN** Clearcoat normal aliased to the base normal.
- **WHEN** Compare the offset highlight ROI.
- **THEN** The lobe shift breaches its bound.

### Requirement: SWB5-006 Transmission volume and IOR

When a material declares transmission, volume or IOR, the Jenevelle material compiler shall encode the profiled dielectric transport inputs.

#### Scenario: Acceptance

- **GIVEN** Thin and thick transmissive swatches over the same opaque HDR background with a range of indices and attenuation distances.
- **WHEN** Render and record refraction, thickness and absorption outputs.
- **THEN** The factor, green thickness channel, Beer-Lambert attenuation and IOR effects match the reference.

#### Scenario: Negative control

- **GIVEN** The transparent pass samples its own active attachment or uses alpha blending for transmission.
- **WHEN** Run the graph validator and the background swatch comparison.
- **THEN** The feedback mutant is refused and the blend substitute fails the reference.

### Requirement: SWB5-007 Specular and sheen lobes

When a material declares KHR_materials_specular or KHR_materials_sheen, the Jenevelle material compiler shall encode the profiled lobe inputs.

#### Scenario: Acceptance

- **GIVEN** Color and scalar specular textures and a sheen fabric ball lit at normal and grazing angles.
- **WHEN** Render the two lobes separately and together.
- **THEN** The channel mapping, dielectric intensity and grazing response match the pinned fixtures.

#### Scenario: Negative control

- **GIVEN** Sheen color treated as linear texture data or sheen roughness read from R.
- **WHEN** Compare grazing and mid-angle patches.
- **THEN** The color or roughness error fails.

### Requirement: SWB5-008 Emissive strength

When a material declares KHR_materials_emissive_strength, the Jenevelle material compiler shall encode emissive intensity in scene-linear units.

#### Scenario: Acceptance

- **GIVEN** An sRGB emissive map, emissive factor and strength above one.
- **WHEN** Capture the emissive patch in pre-tone-map HDR.
- **THEN** The RGB values equal the decoded texture times factor and strength.

#### Scenario: Negative control

- **GIVEN** A clamp of emissive RGB to one before bloom.
- **WHEN** Compare the linear patch and bloom input.
- **THEN** The HDR loss fails the check.

### Requirement: SWB5-009 Unlit material

When a material declares KHR_materials_unlit, the Jenevelle renderer shall shade its base color through the unlit path.

#### Scenario: Acceptance

- **GIVEN** An unlit checker beside a PBR checker with the same alpha settings.
- **WHEN** Change direct lights, shadow map and IBL intensity.
- **THEN** Unlit pre-tone-map color and coverage stay constant while the lit control responds.

#### Scenario: Negative control

- **GIVEN** The unlit variant accidentally multiplies light intensity.
- **WHEN** Compare the two captures of the unlit patch.
- **THEN** The mutant changes the patch.

### Requirement: SWB5-010 Malformed material refusal

If a material references malformed fields or an unsupported required extension, then the Jenevelle material decoder shall refuse material admission.

#### Scenario: Acceptance

- **GIVEN** A current complete frame and individually malformed factors, texture indices and required extension fixtures.
- **WHEN** Submit each new material with a current scene ticket.
- **THEN** A typed field-path refusal preserves the active frame and names the rejected extension when applicable.

#### Scenario: Negative control

- **GIVEN** An optional unknown extension fixture paired with an unknown required extension fixture.
- **WHEN** Run both through the same decoder.
- **THEN** Treating the required extension as optional causes the control to fail.

### Requirement: SWB5-011 Canonical material bytes

When a validated material is compiled, the Jenevelle material packer shall emit the canonical binary material layout.

#### Scenario: Acceptance

- **GIVEN** Equivalent glTF objects with permuted keys and nonzero values in every field.
- **WHEN** Compile on JS and WasmGC and read back bytes on both backends.
- **THEN** The canonical payload, zero padding and all reflected offsets match. The UV table binds at group 1 binding 1 or the matching GLSL UBO point and admits at most 14 entries.

#### Scenario: Negative control

- **GIVEN** A shifted offset, nonzero padding, or a fifteenth UV table entry.
- **WHEN** Run ABI and GPU sentinel checks.
- **THEN** Each mutant fails before material activation.

### Requirement: SWB5-012 Material binding cache identity

When a material binding is requested, the Jenevelle binding cache shall resolve the entry for the full material binding key.

#### Scenario: Acceptance

- **GIVEN** Identical requests, changed sampler and generation keys, and a mixed clearcoat, sheen, transmission, IBL, shadow and opaque-snapshot variant.
- **WHEN** Run the cache and the N02-A unit budget check with the recorded stage limits.
- **THEN** Identical keys reuse a binding. The packed mixed fixture uses at most 16 fragment textures and samplers and preserves its per-slot sampling semantics.

#### Scenario: Negative control

- **GIVEN** A cache key that omits the sampler or generation, or a mixed fixture whose slot packing is incompatible and exceeds the fragment unit cap.
- **WHEN** Restore the device or run the over-budget variant with the same declared profiles.
- **THEN** The stale binding or over-budget variant is refused before submission.
