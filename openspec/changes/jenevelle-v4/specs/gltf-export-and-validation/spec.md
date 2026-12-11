# Gltf export and validation

## ADDED Requirements

### Requirement: SWB4-221 Export coordinate contract

When the Blender exporter emits GLB, the Jenevelle export pipeline shall preserve the declared coordinate and unit mapping.

#### Scenario: Acceptance

- **GIVEN** A rig with a known asymmetric pose, scale and camera orientation
- **WHEN** Export and re-import the scene
- **THEN** Joint positions, orientation and units match the mapping oracle

#### Scenario: Negative control

- **GIVEN** An incorrect axis conversion or a double scale
- **WHEN** Repeat the round trip
- **THEN** The comparison detects the transform error

### Requirement: SWB4-222 Exported clip identity

When actions are exported, the Jenevelle export pipeline shall retain the manifest mapping from scene clip IDs to asset animations.

#### Scenario: Acceptance

- **GIVEN** A fixture with two slotted actions and repeated display names
- **WHEN** Export the selected clips and inspect the mapping
- **THEN** Identity, duration, slots and interpolation remain resolvable

#### Scenario: Negative control

- **GIVEN** An export profile that merges unrelated tracks by name
- **WHEN** Export the fixture
- **THEN** The clip identity and slot check detects the merge

### Requirement: SWB4-223 Invalid export artifact

If a GLB fails required validation or the release profile, then the Jenevelle export pipeline shall refuse the artifact.

#### Scenario: Acceptance

- **GIVEN** A core GLB with normalized weights and declared extensions
- **WHEN** Validate and optimize it then validate again
- **THEN** The manifest binds the final output bytes and admitted profile

#### Scenario: Negative control

- **GIVEN** A post-optimization artifact with invalid weights, missing clip or unsupported extension
- **WHEN** Run the final profile check
- **THEN** No validation receipt is admitted for that digest

### Requirement: SWB4-224 Publishable artifact provenance

When an export passes the required gates, the Jenevelle export pipeline shall issue a manifest for the validated output bytes.

#### Scenario: Acceptance

- **GIVEN** A pinned export preset, tool versions and final bytes
- **WHEN** Emit the artifact manifest
- **THEN** It records source scene, clip map, profile, validation digest and payload digest

#### Scenario: Negative control

- **GIVEN** A manifest using the digest of the pre-optimization output
- **WHEN** Verify it against final bytes
- **THEN** The digest comparison detects the mismatch

### Requirement: SWB4-225 Optional export profile

Where a negotiated extension is enabled, the Jenevelle export pipeline shall preserve its declared runtime contract.

#### Scenario: Acceptance

- **GIVEN** An approved extension profile and a supported decoder or handler
- **WHEN** Export, validate and load the profile fixture
- **THEN** Its extension-specific samples agree with the core reference comparator

#### Scenario: Negative control

- **GIVEN** A fixture declaring an optional tool output as a required unsupported extension
- **WHEN** Validate for the target profile
- **THEN** The extension policy detects the incompatibility
