# Geometry instancing and wide lines

## ADDED Requirements

### Requirement: SWB6-010 Checked interleaved vertex layouts

The Jenevelle geometry validator shall enforce declared byte offsets, strides, component formats and instance divisors for every admitted vertex layout.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** An interleaved vertex buffer and layout descriptor specify per-attribute byte offsets, stride, component formats, vertex count and optional instance divisors that fit within the buffer byte length.
- **WHEN** Validate all attribute spans with overflow-safe bounds arithmetic and configure the admitted vertex array layout.
- **THEN** The validator admits the buffer, reproduces the declared offsets, stride, component formats and divisors without de-interleaving, and keeps every vertex attribute read inside buffer bounds.

#### Scenario: Negative control

- **GIVEN** An interleaved vertex layout overruns the final attribute past the end of the vertex buffer by one component.
- **WHEN** Submit the malformed layout to the geometry validator prior to GPU buffer creation.
- **THEN** The validator rejects the layout before any GPU upload occurs.

### Requirement: SWB6-011 Instanced mesh constant draw count

Where compatible repeated geometry shares a material in a render pass, the Jenevelle runtime shall submit all visible instances in one instanced draw call per pass.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A committed scene places K visible instances of compatible repeated geometry sharing one material inside the active render pass.
- **WHEN** Execute the render pass across increasing values of K and inspect the backend draw call log and vertex attribute divisor state.
- **THEN** All K visible instances render through one instanced draw call per pass with per-instance divisors active, keeping pass draw count constant as K scales.

#### Scenario: Negative control

- **GIVEN** A control disables the vertex attribute divisor or expands K visible instances into K separate non-instanced draw calls.
- **WHEN** Render the K-instance fixture and inspect both the backend draw log and rendered coverage.
- **THEN** The checker detects either collapsed single-transform rendering or K separate draw calls exceeding the constant per-pass draw limit.

### Requirement: SWB6-012 Per instance color and transform attributes

When one instance updates its transform or color attribute, the Jenevelle instancing uploader shall apply the updated attribute solely to that stable instance identifier.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** An instanced mesh assigns distinct transforms, colors and stable instance identifiers to its instances, and one target instance mutates its transform or color attribute.
- **WHEN** Upload the updated instance attribute data and verify rendered transforms, colors and ID-color readback across all instances.
- **THEN** Only the target instance reflects the updated transform or color, while every other instance preserves its prior transform, color and stable identifier.

#### Scenario: Negative control

- **GIVEN** A control removes an earlier visible instance and compacts the visible instance list without maintaining stable instance identifier mapping.
- **WHEN** Update and read back the middle instance color and pick identifier from the compacted draw.
- **THEN** The readback detects the mismatched color or shifted instance identifier and fails the stability check.

### Requirement: SWB6-013 Batched mesh multi draw index ranges

Where compatible heterogeneous meshes share a vertex buffer, the Jenevelle batched draw submitter shall execute the admitted visible index ranges and preserve stable source identifiers.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Multiple compatible heterogeneous meshes occupy contiguous vertex and index subranges inside a shared batched buffer, each carrying a stable source identifier.
- **WHEN** Execute the admitted visible index ranges through the multi-draw path and compare rendered color and ID readback against the portable range-loop fallback.
- **THEN** Both submission paths produce matching pixels and preserve the stable source identifier of every visible subrange.

#### Scenario: Negative control

- **GIVEN** A middle index range is removed from the visible batch list while a control shifts remaining source identifiers or retains a stale index count.
- **WHEN** Compare the multi-draw pass output and ID readback against the portable range-loop fallback.
- **THEN** The checker detects the divergent rendering or shifted source identifier between the two paths.

### Requirement: SWB6-014 Indexed procedural primitive generation

The Jenevelle geometry builder shall generate indexed plane, box, sphere, cylinder, cone and torus meshes matching the declared winding, unit normals, texture coordinates and bounds.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** Valid positive dimensions and segment counts within the vertex allocation budget for plane, box, sphere, cylinder, cone and torus fixtures.
- **WHEN** Generate each indexed primitive mesh and inspect vertex counts, index bounds, outward winding, unit normals, texture coordinates and bounding volumes.
- **THEN** Every index lies strictly within the vertex range, every vertex normal has unit length within tolerance, texture coordinates match the declared parametrization, bounding volumes enclose all vertices, and outward winding passes back-face culling checks.

#### Scenario: Negative control

- **GIVEN** A negative radius, a segment count exceeding the vertex allocation budget, or a control that inverts triangle index winding.
- **WHEN** Invoke the geometry builder on the invalid parameters and test the inverted-winding mesh with back-face culling enabled.
- **THEN** Invalid dimensions and over-budget allocations fail admission before buffer allocation, and inverted triangle winding fails the back-face visibility test.

### Requirement: SWB6-015 Finite curve and tube frame generation

The Jenevelle curve generator shall emit finite sampled polylines and parallel-transport tube frames for line, cubic Bezier and Catmull-Rom paths across the admitted domain.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Admitted line, cubic Bezier and Catmull-Rom 3D curve definitions with valid sample counts and positive tube radii.
- **WHEN** Sample polyline points, tangents and parallel-transport Bishop tube frames across the admitted parameter domain.
- **THEN** Every emitted position, tangent, normal and binormal is finite, every cross-section frame is orthonormal within tolerance, and frames transport without twist flips across inflection points.

#### Scenario: Negative control

- **GIVEN** Coincident control points and a hairpin segment producing a near-reversing tangent.
- **WHEN** Evaluate the curve generator and compare against a control using unguarded Frenet cross-product frames.
- **THEN** The unguarded control produces non-finite vectors or discontinuous frame flips that fail finiteness and continuity checks, while the generator handles or rejects degenerate spans fail-closed.

### Requirement: SWB6-016 Device pixel aware wide lines

The Jenevelle wide-line renderer shall preserve the requested screen-space pixel width for polylines and independent segments across zoom, resize, device pixel ratio changes and near-plane clipping.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Polylines and independent line segments configured with a requested screen-space width above one pixel under camera zoom, viewport resize, device pixel ratios one and two, and segments crossing the near clip plane.
- **WHEN** Render the wide-line quads into the viewport backing surface and measure stroke thickness in rendered pixels.
- **THEN** Measured stroke thickness matches the requested screen-space pixel width scaled by device pixel ratio across all zooms, resizes and near-plane clipped spans without perspective blowup.

#### Scenario: Negative control

- **GIVEN** One control draws raw one-pixel hardware line primitives and a second control skips near-plane segment clipping at device pixel ratios one and two.
- **WHEN** Measure stroke thickness across both pixel ratios and inspect segments crossing the near plane.
- **THEN** Raw line primitives remain clamped at one pixel and unclipped near-plane segments fail stroke width and coverage checks.

### Requirement: SWB6-017 Crease angle edge geometry extraction

The Jenevelle edge extractor shall emit boundary edges and crease edges exceeding the configured dihedral threshold for every admitted indexed mesh.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** An admitted indexed mesh containing open boundary edges, sharp dihedral creases above the configured threshold angle and smooth interior edges below the threshold.
- **WHEN** Extract edge segments from triangle adjacency and face-normal dihedral angles at the configured threshold.
- **THEN** Every open boundary edge and every crease edge above the threshold is emitted once, and smooth interior edges below the threshold are omitted.

#### Scenario: Negative control

- **GIVEN** A flat coplanar quad triangulated into two triangles sharing an interior diagonal.
- **WHEN** Run edge extraction with a positive crease threshold and compare against a control that emits every triangle edge.
- **THEN** The checker detects any emitted interior diagonal on the flat quad and fails the crease-angle extraction test.

### Requirement: SWB6-018 Cross pass instanced geometry coherence

When an instanced mesh renders in a committed frame, the Jenevelle runtime shall apply identical per-instance transforms across the color pass, the shadow pass, the depth prepass and the planar reflection pass.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A committed frame places an instanced mesh with distinct per-instance transforms above a reflective shadow-receiving surface with color, shadow, depth prepass and planar reflection passes enabled.
- **WHEN** Execute all four render passes from the committed instance transform buffer and compare rendered color silhouettes, depth coverage, shadow footprints and reflected silhouettes.
- **THEN** Every instance aligns identically across the color pass, shadow pass, depth prepass and planar reflection pass with zero detached silhouettes.

#### Scenario: Negative control

- **GIVEN** A control omits per-instance transform application in the shadow pass or the planar reflection pass.
- **WHEN** Render the committed frame and inspect shadow footprints and planar reflection silhouettes against the color pass.
- **THEN** The checker detects detached or collapsed shadow and reflection silhouettes and fails cross-pass coherence.
