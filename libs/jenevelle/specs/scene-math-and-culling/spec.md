# Scene graph math and per view culling

## ADDED Requirements

### Requirement: SWB6-001 Atomic graph edit rejection

If a scene graph edit batch introduces a parent cycle or invalid node reference, then the Jenevelle scene graph shall reject the batch and preserve the preceding committed revision.

Priority MUST.

Evidence ceiling L3m.

#### Scenario: Acceptance

- **GIVEN** A committed scene graph revision holds a valid parent-child transform hierarchy, and an edit batch contains a valid node move followed by a cyclic parent edge or an out-of-range node reference.
- **WHEN** Evaluate the batch under the formal atomic-rejection model and attempt to commit the batch in the runtime.
- **THEN** The scene graph rejects the entire batch, leaves the revision counter unchanged, and preserves every preceding local and world transform byte for byte.

#### Scenario: Negative control

- **GIVEN** A control applies the valid move before checking the cyclic parent reassignment or invalid node reference.
- **WHEN** Submit the mixed edit batch and compare all node transforms and the revision counter against the preceding committed snapshot.
- **THEN** The checker detects the partial mutation and rejects the non-atomic commit before publication.

### Requirement: SWB6-002 Dirty subtree matrix recomputation

When a parent transform changes, the Jenevelle scene graph shall recompute world matrices only for dirty nodes and affected descendants.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A committed scene graph contains two independent sibling subtrees with clean cached world matrices, and a parent node in the first subtree changes its local transform.
- **WHEN** Propagate dirty flags in topological order and evaluate world matrices for the new revision.
- **THEN** World matrix multiplications execute only for the modified parent and its descendants, while the clean sibling subtree incurs zero matrix recomputations and keeps unchanged world matrices.

#### Scenario: Negative control

- **GIVEN** An always-dirty control marks every graph node dirty on each frame even when local transforms do not change.
- **WHEN** Mutate one subtree and count matrix multiplications performed on the clean sibling subtree.
- **THEN** The nonzero multiplication count on the clean sibling subtree fails the dirty-propagation check.

### Requirement: SWB6-003 Backend clip depth projection

The Jenevelle camera projector shall map near and far planes of perspective and orthographic cameras to the clip depth range of the active GPU backend.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** Admitted perspective and orthographic cameras with valid near and far planes and reference viewport points evaluated on both the OpenGL negative-one-to-one and WebGPU zero-to-one backends.
- **WHEN** Build each backend projection matrix and project near-plane, far-plane and viewport-corner points to normalized device coordinates.
- **THEN** Near-plane points map to minus one on OpenGL and zero on WebGPU, far-plane points map to plus one on both backends, and projected viewport points match the declared backend references within tolerance.

#### Scenario: Negative control

- **GIVEN** A control swaps the OpenGL negative-one-to-one and WebGPU zero-to-one clip depth mappings while keeping camera parameters fixed.
- **WHEN** Project reference near-plane and midpoint depth samples under the active backend configuration.
- **THEN** The projected clip depth violates the active backend range and fails the projection check.

### Requirement: SWB6-004 Per view frustum culling

When a render pass prepares draws for a camera or shadow view, the Jenevelle visibility culler shall submit only primitives whose committed world bounds intersect that view frustum.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A committed scene contains camera-visible meshes, a shadow caster outside the camera frustum but inside the shadow view frustum, and an off-frustum mesh outside both views.
- **WHEN** Prepare draw lists for the camera pass and the shadow pass from the committed world bounding volumes and compare the culled camera frame against a cull-disabled frame.
- **THEN** The off-frustum mesh issues zero draws in both passes, the shadow caster is culled from the camera pass yet submitted to the shadow pass, and the culled camera frame hash equals the cull-disabled reference frame.

#### Scenario: Negative control

- **GIVEN** One control inverts a frustum clip-plane normal and another control reuses camera-frustum culling for the shadow pass.
- **WHEN** Run both render passes across the camera-visible mesh, the shadow-only caster and the off-frustum mesh.
- **THEN** The checker detects the dropped visible object or missing shadow caster and fails the per-view culling test.

### Requirement: SWB6-005 Layer filtered world raycaster

When a layer-filtered world ray queries the committed scene, the Jenevelle raycaster shall return distance-ordered hits carrying stable object, primitive and instance identifiers.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A committed scene places static, skinned and instanced meshes across distinct 32-bit visibility layer masks and casts seeded random screen-unprojected and world rays with an active layer mask.
- **WHEN** Intersect the committed scene with the raycaster and compare the returned hit list against a brute-force CPU intersection oracle.
- **THEN** Returned hits match the oracle in non-decreasing ray-distance order, omit masked-out objects, and carry stable object, primitive and instance identifiers.

#### Scenario: Negative control

- **GIVEN** A closer object on a disabled visibility layer sits in front of the selected instance, or a control injects a half-pixel screen-coordinate offset or evaluates bind-pose geometry for a skinned mesh.
- **WHEN** Cast the layer-filtered ray toward the selected instance and skinned surface.
- **THEN** The checker rejects any hit from the closer masked object and catches the hit mismatch caused by the half-pixel offset or bind-pose mutant.

### Requirement: SWB6-006 Dynamic BVH raycast equivalence

When a supported mesh geometry or pose revision commits, the Jenevelle spatial index shall match exhaustive ray intersection hits across the reference fixture corpus.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A reference fixture corpus of static, transformed and dynamically edited meshes is indexed in the spatial BVH and a geometry or pose edit commits a new revision.
- **WHEN** Query both the updated BVH spatial index and an exhaustive triangle intersector with seeded rays across the committed revision.
- **THEN** Both queries return identical hit counts, ray distances, triangle indices and object identifiers for every ray in the corpus.

#### Scenario: Negative control

- **GIVEN** A control retains pre-edit BVH bounding volumes after a committed edit moves a hit triangle across a BVH split plane.
- **WHEN** Cast a ray intersecting the moved triangle against both the stale BVH and the exhaustive intersector.
- **THEN** The stale BVH misses the moved triangle while the exhaustive oracle records a hit, failing the equivalence check.

### Requirement: SWB6-007 Distance and mask LOD selection

When the scene evaluates view distance and visibility masks, the Jenevelle level-of-detail selector shall activate the configured detail tier for each visible object.

Priority MUST.

Evidence ceiling L1.

#### Scenario: Acceptance

- **GIVEN** A scene object defines ordered level-of-detail tiers with distance thresholds and 32-bit visibility layer masks, and the camera traverses each threshold distance.
- **WHEN** Evaluate the level-of-detail selector against the committed world position, view distance and active view layer mask.
- **THEN** The selector activates the configured visible detail tier for each distance range and respects the active layer mask.

#### Scenario: Negative control

- **GIVEN** The camera crosses inside the high-detail distance threshold while the target high-detail layer mask is disabled in the active view.
- **WHEN** Resolve the active detail tier and compare with a control that ignores layer masks during level-of-detail selection.
- **THEN** The disabled detail tier remains inactive and the mask-ignoring control fails the selection check.

### Requirement: SWB6-008 Deterministic rational frame time

When a recorded rational tick sequence replays, the Jenevelle rational clock shall publish identical sampled times and pose revisions across runs.

Priority MUST.

Evidence ceiling L2.

#### Scenario: Acceptance

- **GIVEN** A recorded sequence of rational ticks containing variable fractional increments and pause intervals runs twice in independent executions.
- **WHEN** Advance the rational clock through the recorded sequence and inspect sampled frame times and evaluated pose revisions at every tick.
- **THEN** Both runs publish bit-identical sampled rational times, canonical float values and pose revision hashes at every step.

#### Scenario: Negative control

- **GIVEN** A control reads host wall-clock time during a paused interval of the replayed tick sequence.
- **WHEN** Replay the same recorded sequence across two runs separated in wall time.
- **THEN** The published sampled time or pose revision diverges across runs and fails the deterministic replay check.

### Requirement: SWB6-009 Deterministic draw sorting and state cache

The Jenevelle draw submitter shall sort opaque draws front to back, sort blended draws back to front with stable identifier tie-breaking, and elide redundant GPU state calls in steady state.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A committed frame contains opaque meshes at distinct depths, overlapping alpha-blended meshes including equal-depth pairs with distinct draw identifiers, and repeated steady-state draws sharing pipeline bindings.
- **WHEN** Submit consecutive identical frames and inspect draw execution order, blended overlap pixels and the backend GPU state call log.
- **THEN** Opaque draws submit front to back, blended draws submit back to front with equal-depth ties ordered by stable draw identifier, and steady-state frames emit zero redundant GPU state calls.

#### Scenario: Negative control

- **GIVEN** One control reverses blended draw order across overlapping translucent geometry and a second control mutates external GPU state without state-cache resynchronization.
- **WHEN** Render the blended overlap region and audit live GPU state against the submitter state cache.
- **THEN** Reversed blended order alters the target pixel region relative to reference, and the unresynchronized external GPU state mutation is detected as a state-cache mismatch.
