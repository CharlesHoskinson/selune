# Hearth tooling: Gizmo drawing primitives

## ADDED Requirements

### Requirement: HXT-071 Line segments

When a line, ray or 2D line is drawn, the Hearth gizmo module shall append its two end points, a ray ending at its start plus its vector, with one colour per end to the list buffer of the group, using the same colour at both ends for a single-colour draw and the two given colours for a gradient draw.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/gizmos.rs:403`, `crates/bevy_gizmos/src/gizmos.rs:451`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a line from (0, 0, 0) to (1, 0, 0) and a 2D ray from (0, 0) with vector (0, 2) are drawn
- **THEN** the list buffer holds 4 positions, the ray ending at (0, 2, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws rays to the vector itself
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-071 fails

### Requirement: HXT-072 Line strips are separated by NaN

When a line strip is drawn, the Hearth gizmo module shall append its points to the strip buffer followed by one point with NaN coordinates and a NaN colour, so that consecutive strips stay unconnected.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/gizmos.rs:497`, `crates/bevy_gizmos/src/gizmos.rs:935`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** two strips of 3 points each are drawn
- **THEN** the strip buffer holds 8 positions with NaN at positions 4 and 8

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build without the NaN separator
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-072 fails

### Requirement: HXT-073 Line loops close on the first point

When a line loop is drawn, the Hearth gizmo module shall draw it as a strip of its points followed by its first point, drawing nothing for an empty point list.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/gizmos.rs:525`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a loop through 3 points A, B and C is drawn
- **THEN** the strip buffer holds A, B, C, A and the separator

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that leaves the loop open
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-073 fails

### Requirement: HXT-074 Rectangles, cubes and boxes

When a rectangle, cube or 3D axis-aligned box is drawn, the Hearth gizmo module shall draw the outline of its corners at its isometry and size as line segments and strips in the given colour.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/gizmos.rs:610`, `crates/bevy_gizmos/src/gizmos.rs:632`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a unit cube at the origin is drawn
- **THEN** the drawn segments cover the 12 cube edges with corners at plus and minus 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws only the front face
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-074 fails

### Requirement: HXT-075 Arrows

When an arrow is drawn from a start to an end, the Hearth gizmo module shall draw the shaft and four tip lines of the set tip length, one tenth of the arrow length by default, and with the double end option the same tip at the start.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/arrows.rs:129`, `crates/bevy_gizmos/src/arrows.rs:61`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** an arrow from (0, 0, 0) to (10, 0, 0) is drawn with the double end option
- **THEN** a shaft and 8 tip lines of length 1 are drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with a fixed tip length of 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-075 fails

### Requirement: HXT-076 Coordinate axes

When axes are drawn for a transform with a base length, the Hearth gizmo module shall draw arrows from the transformed origin to the transformed unit X, Y and, for 3D, Z points scaled by the base length in red, green and blue.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/arrows.rs:197`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** axes are drawn at the identity with base length 2
- **THEN** a red arrow to (2, 0, 0), a green arrow to (0, 2, 0) and a blue arrow to (0, 0, 2) are drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that swaps the Y and Z colours
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-076 fails

### Requirement: HXT-077 Arcs

When an arc is drawn with an angle and a radius, the Hearth gizmo module shall draw a strip of resolution plus 1 points on the arc, with the set resolution or by default the ceiling of 32 times the absolute angle over a full turn.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/arcs.rs:523`, `crates/bevy_gizmos/src/arcs.rs:46`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a 2D arc of a quarter turn with radius 1 is drawn
- **THEN** a strip of 9 points from angle 0 to a quarter turn is drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with a fixed resolution of 32
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-077 fails

### Requirement: HXT-078 Arcs between points

When a short or long arc is drawn between two points about a centre, the Hearth gizmo module shall draw the arc from the first point that turns toward the second point through the smaller or the larger angle with the radius of the first point.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/arcs.rs:223`, `crates/bevy_gizmos/src/arcs.rs:402`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a short and a long 2D arc from (1, 0) to (0, 1) about the origin are drawn
- **THEN** they turn through a quarter turn and three quarter turns

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that swaps short and long arcs
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-078 fails

### Requirement: HXT-079 Circles, ellipses and spheres

When a circle, ellipse or sphere is drawn, the Hearth gizmo module shall draw its outline loops with the set resolution, 32 segments by default, drawing a sphere as three great circles in the planes of its local axes.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/circles.rs:11`, `crates/bevy_gizmos/src/circles.rs:207`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a circle of radius 1 and a sphere are drawn
- **THEN** the circle has 32 segments and the sphere 3 loops of 32 segments

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws a sphere as one circle
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-079 fails

### Requirement: HXT-080 Crosses

When a cross is drawn at an isometry with a half size, the Hearth gizmo module shall draw one segment per local axis through the centre from minus to plus the half size.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/cross.rs:32`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a 3D cross with half size 1 is drawn at the origin
- **THEN** 3 segments along X, Y and Z of length 2 are drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws segments of length 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-080 fails

### Requirement: HXT-081 Curves

When a curve is drawn with a sequence of parameter values, the Hearth gizmo module shall draw a strip through the curve samples at those parameters, coloured by the colour sampled at each point for gradient curves.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/curves.rs:41`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a curve is drawn at parameters 0, 0.5 and 1
- **THEN** a strip of 3 sampled points is drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that samples only the end points
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-081 fails

### Requirement: HXT-082 Grids

When a grid is drawn with a cell count and spacing, the Hearth gizmo module shall draw the inner lines of the grid centred on its isometry, sheared by the skew, and draw the outer edges only on the axes where outer edges are switched on.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/grid.rs:342`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a 2D grid of 2 by 2 cells with spacing 1 is drawn without outer edges
- **THEN** one inner line per axis is drawn through the centre

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that always draws outer edges
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-082 fails

### Requirement: HXT-083 Rounded rectangles and cuboids

When a rounded rectangle or cuboid is drawn, the Hearth gizmo module shall draw its straight edges and corner arcs with the set arc resolution, 8 by default, and the set corner radius, one tenth of the smallest side by default, drawing a plain rectangle or cuboid for radius 0.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/rounded_box.rs:393`, `crates/bevy_gizmos/src/rounded_box.rs:267`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a rounded rectangle of size 2 by 4 is drawn
- **THEN** its corner radius is 0.2 and each corner has 8 segments

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with corner radius 0.1 regardless of size
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-083 fails

### Requirement: HXT-084 2D primitives

When a 2D primitive shape is drawn, the Hearth gizmo module shall draw its outline at the isometry, with circular shapes at the set resolution, 32 segments by default, annuli with inner and outer resolutions, and lines and rays extended to a length of 100000 with an optional arrow.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/primitives/dim2.rs:23`, `crates/bevy_gizmos/src/primitives/dim2.rs:20`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a 2D line primitive with the arrow option is drawn
- **THEN** a segment of length 100000 through the origin with an arrow tip is drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws only a unit-length segment
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-084 fails

### Requirement: HXT-085 3D primitives

When a 3D primitive shape is drawn, the Hearth gizmo module shall draw its outline at the isometry with the set resolution, by default 5 segments for round shapes and 4 for capsules, and planes as grids with the given cell count and spacing.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/primitives/dim3.rs:14`, `crates/bevy_gizmos/src/primitives/dim3.rs:20`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a cylinder primitive is drawn without a resolution
- **THEN** its circles have 5 segments

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses 32 segments for cylinders
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-085 fails

### Requirement: HXT-086 Stroke text layout

When stroke text is laid out with a font size, the Hearth gizmo module shall scale the Simplex glyphs by the font size over 21, advance by the glyph advance for the 95 characters from space to tilde and by the space advance for other characters, expand tabs to 4 spaces and move down by 1.3 times the scaled height of 28 per new line.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/stroke_text.rs:29`, `crates/bevy_gizmos/src/simplex_stroke_font.rs:1408`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the Simplex font at font size 21
- **WHEN** the text "A\nB" is measured
- **THEN** the second line starts 36.4 units below the first

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with line height 1.0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-086 fails

### Requirement: HXT-087 Stroke text drawing

When stroke text is drawn at an isometry with an anchor, the Hearth gizmo module shall draw every glyph stroke as a line strip offset so that the anchor point of the text bounds lies at the isometry origin, using the colour of each section for text sections.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/stroke_text.rs:123`, `crates/bevy_gizmos/src/stroke_text.rs:211`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** the text "I" is drawn with a centre anchor at the origin
- **THEN** its stroke is centred on the origin

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the anchor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-087 fails
