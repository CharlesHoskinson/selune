# Scroll factor and camera synchronization

## ADDED Requirements

### Requirement: SWBP-001 Committed camera snapshot

When the camera commits a frame, the Jenevelle parallax planner shall derive layer placement from that frame snapshot.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A scripted pan changes both axes and reverses direction on successive commits.
- **WHEN** Compare each submitted position and camera revision with the same committed frame.
- **THEN** Every layer uses the current camera and viewport snapshot, including the first frame after reversal.

#### Scenario: Negative control

- **GIVEN** A layer update uses the preceding camera revision.
- **WHEN** Submit the first frame after a reversal.
- **THEN** The checker detects the stale revision and displacement before publication.

### Requirement: SWBP-002 Independent axis displacement

The Jenevelle parallax planner shall compute each layer offset from the scroll factor of its axis.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A layer specifies distinct horizontal and vertical factors and the camera moves in both axes.
- **WHEN** Read the layer origin and the screen displacement on each axis.
- **THEN** World origin equals camera edge times one minus the corresponding factor, and screen displacement uses that factor.

#### Scenario: Negative control

- **GIVEN** A control applies the horizontal factor to the vertical axis.
- **WHEN** Compare the asymmetric pan with the axis-specific calculation.
- **THEN** The vertical position fails the comparison.

### Requirement: SWBP-003 Camera slide vector

When the camera moves right by the profile distance, the Jenevelle parallax planner shall match the SpriteCook slide vector.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** The six scroll factors in the slide profile at unity zoom.
- **WHEN** Move the camera right by 100 px and measure the signed horizontal translations in screen space.
- **THEN** Translations are 0, -8, -27, -60, -100 and -145 px within 0.001 px of their references.

#### Scenario: Negative control

- **GIVEN** The control clamps scroll 1.45 to 1.
- **WHEN** Measure the last layer with the same pan.
- **THEN** Its error exceeds 0.001 px.

### Requirement: SWBP-004 Camera and world locks

The Jenevelle parallax planner shall preserve the reference transforms for zero and unit scroll.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A screen-pinned marker, a plain world sprite and matching layers at scroll 0 and 1.
- **WHEN** Pan both axes through origin and change zoom.
- **THEN** The zero layer tracks the screen marker and the unit layer follows the world sprite on the matching axes.

#### Scenario: Negative control

- **GIVEN** A control adds camera motion to the zero layer or scales the unit layer by camera zoom twice.
- **WHEN** Compare both trajectories with their references.
- **THEN** Each modified trajectory fails its corresponding comparison.

### Requirement: SWBP-005 Screen resolution sampling

Where the pixel art profile uses an integer art scale, the Jenevelle parallax renderer shall rasterize the layer at screen resolution.

Priority MUST.

Evidence ceiling L0.

#### Scenario: Acceptance

- **GIVEN** A slow layer at scroll 0.08, integer art scale and a pan that crosses screen pixels between art-pixel steps.
- **WHEN** Inspect transform traces and capture frames from the viewport backing surface.
- **THEN** Nearest art sampling remains crisp and the layer advances at screen-pixel increments within an art pixel.

#### Scenario: Negative control

- **GIVEN** A control snaps translation at art resolution before enlargement.
- **WHEN** Compare the frame positions with the screen-resolution draw.
- **THEN** The checker detects the repeated-position staircase.
