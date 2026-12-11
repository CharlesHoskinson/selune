# Motion review and capture

## ADDED Requirements

### Requirement: SWB4-121 Deterministic frame capture

When capture receives a pinned sample request, the Jenevelle capture service shall emit the frame indexed by that request.

#### Scenario: Acceptance

- **GIVEN** A clip with a rational frame rate, selected revision and explicit frame sequence
- **WHEN** Capture Blender and web frames at the same sample times
- **THEN** Frame artifacts carry identical sample keys and correct source identities

#### Scenario: Negative control

- **GIVEN** A browser capture driven by wall time
- **WHEN** Replay the fixture on a delayed schedule
- **THEN** Frame identity or pose comparison detects drift

### Requirement: SWB4-122 Motion metric trace

When a capture sequence completes, the Jenevelle motion reviewer shall emit its specified motion metrics with diagnostic artifacts.

#### Scenario: Acceptance

- **GIVEN** A reference clip with known foot contacts, curvature, root trajectory and transition markers
- **WHEN** Compute metrics and render the contact sheet, trails and plots
- **THEN** The results report units, thresholds, frame range and expected values

#### Scenario: Negative control

- **GIVEN** A clip with injected foot slide or loop discontinuity
- **WHEN** Evaluate it using the same thresholds
- **THEN** The relevant metric reports the offending frame range

### Requirement: SWB4-123 Stale review inputs

If review evidence references a different scene or clip identity, then the Jenevelle motion reviewer shall refuse the evidence.

#### Scenario: Acceptance

- **GIVEN** A receipt with matching scene, GLB, clip and clock keys
- **WHEN** Attach it to a candidate
- **THEN** The review screen exposes it for that revision

#### Scenario: Negative control

- **GIVEN** A previous clip receipt after the scene revision changes
- **WHEN** Try to reuse the receipt
- **THEN** The approval gate rejects the stale evidence

### Requirement: SWB4-124 Review stage progression

When a shot advances a review stage, the Jenevelle review controller shall require its configured current revision gates.

#### Scenario: Acceptance

- **GIVEN** A shot with reviewed blocking, spline and polish artifacts
- **WHEN** Advance the shot through the stages
- **THEN** Each transition cites the checklist, metrics and approval for that stage

#### Scenario: Negative control

- **GIVEN** A transition mutant that accepts missing evidence or human approval
- **WHEN** Attempt polish approval
- **THEN** The gate control identifies the invalid transition

### Requirement: SWB4-125 Readable evidence surfaces

When a report or contact sheet is requested, the Jenevelle HTML view shall render the evidence in its semantic reading surface.

#### Scenario: Acceptance

- **GIVEN** A report with metrics, captions and source digests
- **WHEN** Load the Read surface with scripts disabled and navigate its text
- **THEN** Tables, captions and provenance are present in reading order

#### Scenario: Negative control

- **GIVEN** A report with a canvas-only contact sheet or missing caption
- **WHEN** Load the route with scripts disabled
- **THEN** The semantic check detects the missing evidence

### Requirement: SWB4-126 Human final approval record

When a shot receives final artistic approval, the Jenevelle review controller shall record the named approval for the reviewed revision.

#### Scenario: Acceptance

- **GIVEN** A candidate with current technical evidence and an explicit human approval action
- **WHEN** Approve it
- **THEN** The receipt binds the approval and stated criteria to the reviewed shot

#### Scenario: Negative control

- **GIVEN** A vision-model critique supplied in place of an approval
- **WHEN** Try to finalize the shot
- **THEN** The gate remains pending human review

### Requirement: SWB4-127 Invalid capture sample

If a sample request is outside the declared clip interval, then the Jenevelle capture service shall refuse the request.

#### Scenario: Acceptance

- **GIVEN** A terminal frame within the declared interval
- **WHEN** Capture that frame
- **THEN** The frame index matches its exact time

#### Scenario: Negative control

- **GIVEN** A negative frame or arithmetic overflow
- **WHEN** Submit the request
- **THEN** No render or publication begins
