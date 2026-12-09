# Hearth tooling: Gizmo drawing primitives

## ADDED Requirements

### Requirement: HXT-071 Line segments

When a line, ray, 2D line or 2D ray is drawn in an enabled group, the Hearth gizmo module shall append its start and end points, a ray ending at its start plus its vector and a 2D point taking z 0, to the list buffer of the group with one colour per end, using the given colour at both ends for a single-colour draw and the two given colours for a gradient draw.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/gizmos.rs:403`; `crates/bevy_gizmos/src/gizmos.rs:434`; `crates/bevy_gizmos/src/gizmos.rs:451`; `crates/bevy_gizmos/src/gizmos.rs:722`; `crates/bevy_gizmos/src/gizmos.rs:847`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a line from (0, 0, 0) to (1, 0, 0) and a 2D ray from (0, 0) with vector (0, 2) are drawn
- **THEN** the list buffer holds 4 positions and 4 colours, the ray ending at (0, 2, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws rays to the vector itself
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-071 fails

### Requirement: HXT-072 Line strips are separated by NaN

When a line strip is drawn in an enabled group, the Hearth gizmo module shall append its points to the strip buffer, each with the given colour or for a gradient strip its own colour, followed by one point with NaN coordinates and a NaN colour, so that an empty strip appends only that separator and consecutive strips stay unconnected.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/gizmos.rs:505`; `crates/bevy_gizmos/src/gizmos.rs:583`; `crates/bevy_gizmos/src/gizmos.rs:935`.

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

When a line loop is drawn in an enabled group, the Hearth gizmo module shall draw it as one line strip of its points followed again by its first and second points, so that a single point yields that point twice and an empty point list appends only the strip separator.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/gizmos.rs:536`; `crates/bevy_gizmos/src/gizmos.rs:800`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a loop through 3 points A, B and C is drawn
- **THEN** the strip buffer holds A, B, C, A, B and the separator

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that closes the loop on the first point only
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-073 fails

### Requirement: HXT-074 Rectangles, cubes and boxes

When a rectangle, 2D rectangle, cube or 3D axis-aligned box is drawn in an enabled group, the Hearth gizmo module shall draw a rectangle as a line loop of its corners at plus and minus half its size under the isometry, and draw a cube from the unit cube corners at plus and minus 0.5, or a box from its minimum and maximum corners, under the given transform as a 10-point strip around the front face, across to and around the back face, plus 3 front-to-back segments in the list buffer.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/gizmos.rs:614`; `crates/bevy_gizmos/src/gizmos.rs:637`; `crates/bevy_gizmos/src/gizmos.rs:682`; `crates/bevy_gizmos/src/gizmos.rs:907`; `crates/bevy_gizmos/src/gizmos.rs:941`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a unit cube at the identity transform is drawn
- **THEN** the strip buffer holds 10 points and a separator and the list buffer 6 points, together covering the 12 cube edges with corners at plus and minus 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws only the front face
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-074 fails

### Requirement: HXT-075 Arrows

When an arrow is drawn from a start to an end in an enabled group, the Hearth gizmo module shall draw the shaft as one segment, or for a double-ended arrow as two segments from the midpoint to each end, and draw four tip segments of the set tip length, by default one tenth of the start-to-end distance, from the end pointing back at 45 degrees to the shaft, plus four such tip segments at the start for a double-ended arrow.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/arrows.rs:73`; `crates/bevy_gizmos/src/arrows.rs:94`; `crates/bevy_gizmos/src/arrows.rs:99`; `crates/bevy_gizmos/src/arrows.rs:142`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** an arrow from (0, 0, 0) to (20, 0, 0) is drawn with the double end option
- **THEN** 2 shaft segments from (10, 0, 0) and 8 tip segments of length 2 are drawn, the end tips ending 18.586 along X

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with a fixed tip length of 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-075 fails

### Requirement: HXT-076 Coordinate axes

When axes are drawn for a transform with a base length, the Hearth gizmo module shall draw default arrows from the transformed origin to the transformed points at the base length along local X, Y and, for 3D axes only, Z, coloured basic red, basic green with sRGB green 0.502 and basic blue, keeping only the X and Y coordinates of those points for 2D axes.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/arrows.rs:198`; `crates/bevy_gizmos/src/arrows.rs:229`; `crates/bevy_color/src/palettes/basic.rs:19`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** 3D axes are drawn at the identity with base length 2
- **THEN** a red arrow to (2, 0, 0), a green arrow to (0, 2, 0) and a blue arrow to (0, 0, 2) are drawn, each with tip length 0.2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that swaps the Y and Z colours
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-076 fails

### Requirement: HXT-077 Arcs

When an arc is drawn with an angle and a radius at an isometry in an enabled group, the Hearth gizmo module shall draw a strip of resolution plus 1 evenly spaced points at the radius, starting at local +Y and turning counterclockwise by the angle for a 2D arc and starting at local +X turning around local +Y by the angle clamped to one full turn either way for a 3D arc, using the set resolution or by default the ceiling of 32 times the absolute angle over a full turn.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/arcs.rs:100`; `crates/bevy_gizmos/src/arcs.rs:110`; `crates/bevy_gizmos/src/arcs.rs:488`; `crates/bevy_gizmos/src/arcs.rs:513`; `crates/bevy_gizmos/src/arcs.rs:523`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a 2D arc of a quarter turn with radius 1 is drawn at the identity
- **THEN** a strip of 9 points from (0, 1) to (-1, 0) is drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with a fixed resolution of 32
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-077 fails

### Requirement: HXT-078 Arcs between points

When a short or long arc is drawn from a first point to a second point around a centre, the Hearth gizmo module shall draw an arc of radius equal to the distance from the centre to the first point, starting at the first point, through the signed angle between the two directions for a short 2D arc or that angle minus a full turn for a long 2D arc, and through the unsigned angle for a short 3D arc or a full turn minus a nonzero angle for a long 3D arc.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/arcs.rs:276`; `crates/bevy_gizmos/src/arcs.rs:298`; `crates/bevy_gizmos/src/arcs.rs:409`; `crates/bevy_gizmos/src/arcs.rs:423`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a short and a long 2D arc from (1, 0) to (0, 1) and a long 2D arc from (0, 1) to (1, 0) are drawn about the origin
- **THEN** they turn through a quarter turn with 9 points, minus three quarter turns with 25 points and minus five quarter turns with 41 points

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that swaps short and long arcs
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-078 fails

### Requirement: HXT-079 Circles, ellipses and spheres

When a circle, ellipse or sphere is drawn in an enabled group, the Hearth gizmo module shall draw a circle or ellipse as a closed strip of resolution plus 1 points at its half sizes along local X and Y starting at local +Y, in the local XY plane for 3D, with the set resolution or 32 by default, and draw a sphere as three such circles of its radius perpendicular to its local X, Y and Z axes.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/circles.rs:13`; `crates/bevy_gizmos/src/circles.rs:258`; `crates/bevy_gizmos/src/circles.rs:301`; `crates/bevy_gizmos/src/circles.rs:348`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a circle of radius 1 and a sphere are drawn without a resolution
- **THEN** the circle is a strip of 33 points starting and ending at (0, 1, 0) and the sphere 3 strips of 33 points

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws a sphere as one circle
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-079 fails

### Requirement: HXT-080 Crosses

When a cross is drawn at an isometry with a half size, the Hearth gizmo module shall draw one segment per local axis, X, Y and for a 3D cross Z, from plus to minus the half size along that axis under the isometry.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/cross.rs:40`; `crates/bevy_gizmos/src/cross.rs:73`.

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

When a curve is drawn with a sequence of parameter values, the Hearth gizmo module shall draw one strip through the curve samples at those parameters in order, dropping parameters outside the curve domain, with the given colour or for a gradient curve the colour paired with each kept parameter.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/curves.rs:47`; `crates/bevy_gizmos/src/curves.rs:83`; `crates/bevy_gizmos/src/curves.rs:121`; `crates/bevy_gizmos/src/curves.rs:166`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group and a curve with domain 0 to 1
- **WHEN** the curve is drawn at parameters 0, 0.5, 1 and 2
- **THEN** a strip of 3 sampled points and a separator is drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that clamps out-of-domain parameters into the domain
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-081 fails

### Requirement: HXT-082 Grids

When a grid is drawn with cell counts, spacing, skew and per-axis outer edge switches, the Hearth gizmo module shall draw segments along each axis whose cell count is not 0, centred on the isometry, the cell count minus 1 but at least 1 per perpendicular axis, or the cell count plus 1 where that axis has outer edges on, spaced by the spacing offset by the tangents of the skew angles, a 2D grid treating its third axis as 0 cells with outer edges on and drawing no segment along it.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/grid.rs:164`; `crates/bevy_gizmos/src/grid.rs:368`; `crates/bevy_gizmos/src/grid.rs:387`; `crates/bevy_gizmos/src/grid.rs:408`; `crates/bevy_gizmos/src/grid.rs:437`.

Deviation from Bevy v0.20.1 (council ruling Q5d, fix): Bevy draws the lines along an axis with 0 cells as zero-length segments, so a 2D grid, which passes 0 third-axis cells with outer edges on (`crates/bevy_gizmos/src/grid.rs:168`, `crates/bevy_gizmos/src/grid.rs:170`), adds (x cells + 1) times (y cells + 1) lattice-point segments to the buffer through its third-axis lines (`crates/bevy_gizmos/src/grid.rs:435`, `crates/bevy_gizmos/src/grid.rs:439`). Hearth emits no segment along an axis with 0 cells, for 2D and 3D grids alike; every emitted segment has distinct endpoints and the visible drawing is unchanged.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a 2D grid of 2 by 2 cells with spacing 1 is drawn at the identity without outer edges
- **THEN** the buffer holds exactly 2 segments, from (-1, 0, 0) to (1, 0, 0) and from (0, -1, 0) to (0, 1, 0), and no segment with equal endpoints

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that emits the 9 zero-length third-axis segments of the 2D grid, as Bevy v0.20.1 does
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-082 fails

### Requirement: HXT-083 Rounded rectangles and cuboids

When a rounded rectangle or rounded cuboid is drawn, the Hearth gizmo module shall take the set corner radius, by default one tenth of the smallest size component, limited in magnitude to the smallest half size, draw a rectangle with quarter-arc corners of the set arc resolution, 8 by default, joined by straight edges, concave for a negative radius, as one line for zero area and as a plain rectangle for radius 0, and draw a cuboid as two such rectangles per axis, or as a cube for radius 0.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/rounded_box.rs:92`; `crates/bevy_gizmos/src/rounded_box.rs:103`; `crates/bevy_gizmos/src/rounded_box.rs:136`; `crates/bevy_gizmos/src/rounded_box.rs:176`; `crates/bevy_gizmos/src/rounded_box.rs:206`; `crates/bevy_gizmos/src/rounded_box.rs:273`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a rounded rectangle of size 2 by 4 is drawn
- **THEN** its corner radius is 0.2 and each corner is a strip of 9 points

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build with corner radius 0.1 regardless of size
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-083 fails

### Requirement: HXT-084 2D primitives

When a 2D circle, ellipse, annulus, arc, circular sector, circular segment, capsule, rectangle, rhombus, triangle, polygon, regular polygon or polyline primitive is drawn at an isometry, the Hearth gizmo module shall draw its outline, circles, ellipses and both annulus circles at the set resolutions, 32 by default, arcs, including sector, segment and capsule arcs, at the set resolution or by default the arc angle over a full turn times 32 rounded up, rectangles, rhombi, triangles, polygons and regular polygons as line loops with a repeated closing polygon vertex dropped, and a polyline as an open strip.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/circles.rs:11`; `crates/bevy_gizmos/src/circles.rs:100`; `crates/bevy_gizmos/src/circles.rs:178`; `crates/bevy_gizmos/src/arcs.rs:102`; `crates/bevy_gizmos/src/arcs.rs:523`; `crates/bevy_gizmos/src/primitives/dim2.rs:91`; `crates/bevy_gizmos/src/primitives/dim2.rs:118`; `crates/bevy_gizmos/src/primitives/dim2.rs:152`; `crates/bevy_gizmos/src/primitives/dim2.rs:195`; `crates/bevy_gizmos/src/primitives/dim2.rs:225`; `crates/bevy_gizmos/src/primitives/dim2.rs:293`; `crates/bevy_gizmos/src/primitives/dim2.rs:359`; `crates/bevy_gizmos/src/primitives/dim2.rs:413`; `crates/bevy_gizmos/src/primitives/dim2.rs:671`; `crates/bevy_gizmos/src/primitives/dim2.rs:708`; `crates/bevy_gizmos/src/primitives/dim2.rs:744`; `crates/bevy_gizmos/src/primitives/dim2.rs:779`; `crates/bevy_gizmos/src/primitives/dim2.rs:810`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a circle primitive of radius 1 and an arc primitive of half angle an eighth turn are drawn at the identity
- **THEN** the circle is a strip of 33 points and the arc a strip of 9 points

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses 32 segments for every arc
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-084 fails

### Requirement: HXT-178 2D lines, directions and planes

When a 2D line, segment, direction or plane primitive is drawn at an isometry, the Hearth gizmo module shall draw a line as a segment from plus to minus 100000 along its direction with an optional arrow from minus 50 to the origin, a segment between its points as a line or optionally an arrow, a direction as an arrow of length 50, and a plane as its line, an arrow of length 50 along the normal and an arrow of length 50 along the line direction.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/primitives/dim2.rs:61`; `crates/bevy_gizmos/src/primitives/dim2.rs:494`; `crates/bevy_gizmos/src/primitives/dim2.rs:540`; `crates/bevy_gizmos/src/primitives/dim2.rs:637`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a 2D line primitive along X with the arrow option is drawn at the identity
- **THEN** a segment from (100000, 0) to (-100000, 0) and an arrow from (-50, 0) to the origin are drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that draws a line of total length 100000
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-178 fails

### Requirement: HXT-085 3D primitives

When a 3D sphere, cylinder, cone, conical frustum, capsule or torus primitive is drawn at an isometry, the Hearth gizmo module shall draw its outline with the set resolutions, by default 3 circles of 32 segments for a sphere, 2 circles of 5 segments joined by 5 side lines for a cylinder or conical frustum, a base circle of the base resolution with lines to the apex from the height resolution, 5 each, for a cone, 4 circles of 5 segments joined at each of their 6 closed-circle points, the first one twice, by 4 quarter arcs of 5 segments for a torus, and 2 cap circles of 32 segments, 4 side lines and 4 meridian quarter arcs per cap at the default arc resolution for a capsule.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/primitives/dim3.rs:78`; `crates/bevy_gizmos/src/primitives/dim3.rs:412`; `crates/bevy_gizmos/src/primitives/dim3.rs:428`; `crates/bevy_gizmos/src/primitives/dim3.rs:498`; `crates/bevy_gizmos/src/primitives/dim3.rs:522`; `crates/bevy_gizmos/src/primitives/dim3.rs:541`; `crates/bevy_gizmos/src/primitives/dim3.rs:657`; `crates/bevy_gizmos/src/primitives/dim3.rs:754`; `crates/bevy_gizmos/src/primitives/dim3.rs:858`; `crates/bevy_gizmos/src/primitives/dim3.rs:892`; `crates/bevy_gizmos/src/primitives/helpers.rs:36`.

Deviation from Bevy v0.20.1 (council ruling Q5-rule, fix): Bevy documents the cone base resolution as the number of lines for the cone base (`crates/bevy_gizmos/src/primitives/dim3.rs:578`) and sets it through `resolution` and `base_resolution` (`crates/bevy_gizmos/src/primitives/dim3.rs:592`, `crates/bevy_gizmos/src/primitives/dim3.rs:602`), but draws both the base circle and the apex lines from the height resolution alone (`crates/bevy_gizmos/src/primitives/dim3.rs:657`), so a set base resolution has no effect. Hearth draws the base circle with the base resolution and the apex lines from the height resolution; with both at the default of 5 the drawing is unchanged.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a cylinder primitive is drawn without a resolution
- **THEN** each of its 2 circles has 5 segments and 5 side segments join them

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that uses 32 segments for cylinders
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-085 fails

### Requirement: HXT-179 3D lines, planes and polyhedra

When a 3D direction, line, segment, polyline, triangle, cuboid, tetrahedron or plane primitive is drawn at an isometry, the Hearth gizmo module shall draw a direction as an arrow of length 1, a line as an arrow of length 1 plus a segment from plus to minus 10000 along its direction, a segment or polyline as its points, a triangle as a loop, a cuboid or tetrahedron as its 12 or 6 edges, and a plane as its normal arrow plus a grid of the set cells and spacing, 3 by 3 cells of 1 by default.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/primitives/dim3.rs:56`; `crates/bevy_gizmos/src/primitives/dim3.rs:144`; `crates/bevy_gizmos/src/primitives/dim3.rs:160`; `crates/bevy_gizmos/src/primitives/dim3.rs:198`; `crates/bevy_gizmos/src/primitives/dim3.rs:343`; `crates/bevy_gizmos/src/primitives/dim3.rs:923`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** a 3D line primitive along X is drawn at the identity
- **THEN** an arrow from the origin to (1, 0, 0) and a segment from (10000, 0, 0) to (-10000, 0, 0) are drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that extends 3D lines to 100000
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-179 fails

### Requirement: HXT-086 Stroke text layout

When stroke text is laid out with a font size, the Hearth gizmo module shall scale the Simplex glyphs by the font size over 21, advance each character from space to tilde by its glyph advance and any other character by the space advance of 16, move a tab to the next multiple of 4 space advances, move down by 1.3 times the scaled glyph height of 28 per newline, and measure the text as its widest line by its line count times that line height.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/stroke_text.rs:34`; `crates/bevy_gizmos/src/stroke_text.rs:93`; `crates/bevy_gizmos/src/stroke_text.rs:363`; `crates/bevy_gizmos/src/simplex_stroke_font.rs:9`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** the Simplex font at font size 21
- **WHEN** the texts "A\nB" and "A\tB" are measured
- **THEN** they measure 21 by 72.8 and 85 by 36.4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that expands a tab to 4 spaces after the current position
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-086 fails

### Requirement: HXT-087 Stroke text drawing

When stroke text is drawn at an isometry with an anchor and a font size, the Hearth gizmo module shall draw each glyph stroke of 2 or more points as one line strip, repeating the second point of a closed stroke, in the colour of its text section, offset by the measured text size times the difference of (-0.5, 0.5) and the anchor so that the anchor point of the text bounds lies at the isometry origin.

Source: Bevy v0.20.1 `crates/bevy_gizmos/src/stroke_text.rs:132`; `crates/bevy_gizmos/src/stroke_text.rs:139`; `crates/bevy_gizmos/src/stroke_text.rs:262`; `crates/bevy_gizmos/src/stroke_text.rs:346`.

Bridge ops: none (host-free); bridge gaps: none (groups and gaps are defined in design.md).

#### Scenario: Acceptance

- **GIVEN** an enabled group
- **WHEN** the text "I" is drawn at font size 21 with a centre anchor at the identity
- **THEN** one strip from (0, 9.8, 0) to (0, -11.2, 0) is drawn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build: a build that ignores the anchor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HXT-087 fails
