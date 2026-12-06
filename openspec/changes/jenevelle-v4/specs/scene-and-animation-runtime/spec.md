# Scene and animation runtime

## ADDED Requirements

### Requirement: SWB4-001 Invalid scene graph

If a scene edit introduces a cycle or an unknown parent, then the Jenevelle scene graph shall reject the edit.

#### Scenario: Acceptance

- **GIVEN** A three-node hierarchy with stable node IDs
- **WHEN** Reparent the leaf under a known sibling
- **THEN** The edit commits one new graph revision

#### Scenario: Negative control

- **GIVEN** A graph with root A and child B
- **WHEN** Reparent A beneath B
- **THEN** The prior graph and revision stay active

### Requirement: SWB4-002 World transform propagation

When a hierarchy snapshot is evaluated, the Jenevelle transform evaluator shall produce parent-before-child world transforms.

#### Scenario: Acceptance

- **GIVEN** A noncommuting parent rotation and child translation
- **WHEN** Evaluate a three-level hierarchy
- **THEN** World matrices match independent parent-times-local products

#### Scenario: Negative control

- **GIVEN** The same hierarchy with a multiplication-order mutant
- **WHEN** Evaluate the leaf
- **THEN** The reference detects the changed world transform

### Requirement: SWB4-003 Time indexed pose sampling

When a clip is sampled at an explicit time, the Jenevelle pose evaluator shall return the pose for that time under the clip interpolation mode.

#### Scenario: Acceptance

- **GIVEN** A pinned clip with LINEAR, STEP and CUBICSPLINE tracks
- **WHEN** Sample keys, midpoints and clip ends
- **THEN** Output matches the pinned interpolation oracle for each mode

#### Scenario: Negative control

- **GIVEN** A STEP track with different adjacent keys
- **WHEN** Replace STEP with LINEAR
- **THEN** The midpoint comparison detects the interpolated pose

### Requirement: SWB4-004 Declared animation transitions

When an animation transition guard becomes true, the Jenevelle animation graph shall produce the configured blend trajectory.

#### Scenario: Acceptance

- **GIVEN** Two pinned pose clips and a declared blend duration
- **WHEN** Advance the explicit sample clock through the transition
- **THEN** The endpoints and interpolation samples match the blend curve

#### Scenario: Negative control

- **GIVEN** A transition guard that remains false
- **WHEN** Inject an unguarded transition
- **THEN** The state-machine control detects entry into the target state

### Requirement: SWB4-005 Skinning palette

When a bound skin is sampled, the Jenevelle pose evaluator shall produce the joint palette in declared joint order.

#### Scenario: Acceptance

- **GIVEN** A skinned fixture with nonidentity inverse binds
- **WHEN** Sample the fixture at a pinned frame
- **THEN** The palette and skinned vertices match the independent oracle

#### Scenario: Negative control

- **GIVEN** Two joints with different bind matrices
- **WHEN** Swap their palette entries
- **THEN** The deformation control detects the error

### Requirement: SWB4-006 Invalid animation input

If an animation input contains an invalid sample time or a nonfinite transform, then the Jenevelle pose evaluator shall reject the input.

#### Scenario: Acceptance

- **GIVEN** A finite clip and a valid sample time
- **WHEN** Sample the reference clip
- **THEN** The pose is admitted

#### Scenario: Negative control

- **GIVEN** A clip with a NaN transform
- **WHEN** Evaluate it
- **THEN** The evaluator returns the typed refusal without publishing a pose

### Requirement: SWB4-007 Deterministic simulation steps

When a simulation replays the same initial state and fixed-step inputs, the Jenevelle simulation shall reproduce the target profile output.

#### Scenario: Acceptance

- **GIVEN** A fixed seed, tick sequence and indexed IK targets, spring inputs, voxel cells and particles
- **WHEN** Replay the profile twice
- **THEN** Ordered outputs agree under the profile comparator

#### Scenario: Negative control

- **GIVEN** A particle or spring mutant that reads wall time
- **WHEN** Replay on different wall-clock schedules
- **THEN** The comparer detects the difference

### Requirement: SWB4-008 Bounded IK with root motion

When the selected IK profile evaluates an unreachable target, the Jenevelle motion evaluator shall return the finite pose selected by the profile's iteration limit and error rule.

#### Scenario: Acceptance

- **GIVEN** A finite rest rig, limb constraints and an unreachable target
- **WHEN** Evaluate the pinned solver budget and compare root-motion extraction to the sampled root track
- **THEN** The solver terminates with finite constrained joints and the expected root displacement

#### Scenario: Negative control

- **GIVEN** A mutant that ignores joint limits or applies root displacement twice
- **WHEN** Run the same clip
- **THEN** The joint or displacement oracle detects the error

### Requirement: SWB4-009 Legacy runtime compatibility

When a v3 save migrates into a v4 installation, the Jenevelle runtime shall preserve the v3 save reload resume contract.

#### Scenario: Acceptance

- **GIVEN** A pinned v2-origin save with terrain, edits, inventory and position
- **WHEN** Migrate then perform v3 menu save, reload and resume
- **THEN** The normalized saved state matches the v3 oracle

#### Scenario: Negative control

- **GIVEN** A persisted world with an injected interrupted commit
- **WHEN** Resume from the last durable state
- **THEN** The migration test detects any partial publish
