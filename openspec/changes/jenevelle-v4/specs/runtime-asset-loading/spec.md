# Runtime asset loading

## ADDED Requirements

### Requirement: SWB4-041 GLB envelope admission

If a GLB envelope has an invalid header or chunk layout, then the Jenevelle GLB loader shall reject the asset.

#### Scenario: Acceptance

- **GIVEN** A pinned core GLB version 2 fixture
- **WHEN** Parse its header and JSON and BIN chunks
- **THEN** The normalized manifest agrees with the fixture

#### Scenario: Negative control

- **GIVEN** A truncated payload, duplicate JSON chunk or length mismatch
- **WHEN** Submit it
- **THEN** The loader refuses before allocation from declared lengths

### Requirement: SWB4-042 Accessor bounds

If an accessor addresses bytes outside its declared view, then the Jenevelle GLB loader shall reject the accessor.

#### Scenario: Acceptance

- **GIVEN** An interleaved, aligned accessor whose final element fits the declared view
- **WHEN** Decode it
- **THEN** Samples equal the expected values

#### Scenario: Negative control

- **GIVEN** A stride or count that crosses the view or overflows arithmetic
- **WHEN** Decode it
- **THEN** No out-of-range bytes are read

### Requirement: SWB4-043 Core skinned asset profile

When a validated GLB conforms to the core scene profile, the Jenevelle GLB loader shall admit its normalized scene.

#### Scenario: Acceptance

- **GIVEN** A self-contained indexed skinned GLB with TRS, morph targets and animation tracks
- **WHEN** Load and sample it
- **THEN** Nodes, indices, influences and clip identities match the oracle

#### Scenario: Negative control

- **GIVEN** The fixture with an out-of-range joint or unsupported skin layout
- **WHEN** Try admission
- **THEN** The current scene remains active

### Requirement: SWB4-044 Required extension support

If a GLB requires an extension outside the negotiated profile, then the Jenevelle GLB loader shall reject the asset.

#### Scenario: Acceptance

- **GIVEN** A profile with audited meshopt support and a meshopt fixture
- **WHEN** Activate the profile and load the fixture
- **THEN** The selected decoder yields the reference geometry

#### Scenario: Negative control

- **GIVEN** A required Draco, KTX2 or KHR_animation_pointer extension with its handler disabled
- **WHEN** Load the asset
- **THEN** The refusal names the required extension

### Requirement: SWB4-045 Active asset demand

When a scene selection changes, the Jenevelle asset loader shall schedule only the selected revision and clip until another resource is requested.

#### Scenario: Acceptance

- **GIVEN** A route with secondary clips, contact sheets and optional decoders
- **WHEN** Select one core clip then request a second clip
- **THEN** Only the needed resources load at each step

#### Scenario: Negative control

- **GIVEN** An eager-load mutant
- **WHEN** Open the initial route
- **THEN** The network log detects unrequested work

### Requirement: SWB4-046 Worker asset preparation

When an admitted asset needs heavy decoding, the Jenevelle asset loader shall prepare its buffers through the worker staging boundary.

#### Scenario: Acceptance

- **GIVEN** A supported skinned GLB and current WorkerPool ticket
- **WHEN** Decode and hand off the asset
- **THEN** The main thread receives validated packed output for the active ticket

#### Scenario: Negative control

- **GIVEN** A decode reply delivered after clip replacement
- **WHEN** Process the reply
- **THEN** The staging control detects any mutation of the active asset

### Requirement: SWB4-047 Asset identity admission

If an asset payload differs from its validated publication manifest, then the Jenevelle asset loader shall reject the payload.

#### Scenario: Acceptance

- **GIVEN** A manifest and matching GLB bytes
- **WHEN** Admit the candidate revision
- **THEN** The content digest and clip identity stay associated

#### Scenario: Negative control

- **GIVEN** A substituted payload with the same filename
- **WHEN** Load under the pinned manifest
- **THEN** The digest mismatch is exposed and the old asset remains active

### Requirement: SWB4-048 Static refusal presentation

When asset admission fails, the Jenevelle asset view shall display the typed reason with the last accepted checkpoint.

#### Scenario: Acceptance

- **GIVEN** A working scene and an unsupported replacement asset
- **WHEN** Attempt the replacement
- **THEN** The static checkpoint and precise refusal are visible in HTML and the viewport status

#### Scenario: Negative control

- **GIVEN** A mutant that clears the scene and emits a generic error
- **WHEN** Run the failure case
- **THEN** The fixture detects both loss of checkpoint and loss of diagnostic
