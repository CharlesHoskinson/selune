# Hearth 2D primitives (bevy_shape)

## ADDED Requirements

### Requirement: HFD-082 Circle and annulus measures

The Hearth circle and annulus shall store a radius or an inner and outer circle, report diameter, thickness as outer minus inner radius, area and perimeter as the sum of both circumferences for the annulus, and return the closest point on the filled shape: the point itself inside the shape, its projection onto the outer circle beyond the outer radius, and for the annulus its projection onto the inner circle inside the hole and the point (inner radius, 0) for the hole center of an annulus with a positive inner radius.

#### Scenario: Acceptance

- **GIVEN** a circle of radius 2 and an annulus with inner radius 1 and outer radius 2
- **WHEN** area, perimeter and closest_point for (4, 0), (1, 1), (0.5, 0) and (0, 0) are evaluated
- **THEN** the circle area is 12.566371 and perimeter 12.566371, the circle returns (2, 0) for (4, 0) and (1, 1) unchanged, and the annulus returns (2, 0) for (4, 0), (1, 1) unchanged and (1, 0) for both (0.5, 0) and (0, 0)

#### Scenario: Bevy reference values

- **GIVEN** the circle of radius 3 and the annulus with radii 2.5 and 3.5
- **WHEN** diameter, thickness, area and perimeter are read
- **THEN** the circle gives diameter 6, area 28.274334 and perimeter 18.849556, and the annulus gives diameter 7, thickness 1, area 18.849556 and perimeter 37.699112

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build whose annulus returns the hole point itself instead of projecting it onto the inner circle
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-082 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:35`, `crates/bevy_shape/src/dim2.rs:52`, `crates/bevy_shape/src/dim2.rs:58`, `crates/bevy_shape/src/dim2.rs:67`, `crates/bevy_shape/src/dim2.rs:85`, `crates/bevy_shape/src/dim2.rs:92`, `crates/bevy_shape/src/dim2.rs:984`, `crates/bevy_shape/src/dim2.rs:993`, `crates/bevy_shape/src/dim2.rs:999`, `crates/bevy_shape/src/dim2.rs:1009`, `crates/bevy_shape/src/dim2.rs:1034`, `crates/bevy_shape/src/dim2.rs:1042`.

Deviation from Bevy v0.20.1: the hole center of an annulus with positive inner radius maps to (inner radius, 0) instead of NaN, because Bevy divides the zero vector by its zero length although its doc promises a point on the inner perimeter, citing crates/bevy_shape/src/dim2.rs:1025 and crates/bevy_shape/src/dim2.rs:1006.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-083 Ellipse measures

The Hearth ellipse shall store two half sizes, build from a full size by halving it, take the semi major and semi minor axes as the larger and smaller half size, report eccentricity, focal length, area as pi times both half sizes, and perimeter as pi times the axis sum for equal semi axes (0 for the zero ellipse) or an axis ratio below 1 plus 1e-5, four times the semi major axis for an axis ratio above 1e4, and otherwise the Gauss-Kummer series truncated after 21 terms.

#### Scenario: Acceptance

- **GIVEN** the ellipse with half sizes 2 and 1 and the ellipse with half sizes 0 and 0
- **WHEN** eccentricity, focal_length, area and perimeter are read
- **THEN** the results for the first are 0.8660254, 1.7320508, 6.2831855 and 9.688448, each within a relative error of 1e-5, and the zero ellipse has perimeter 0

#### Scenario: Bevy reference values

- **GIVEN** the ellipses with half sizes (1, 1), (75000, 0.5), (0.5, 2), (5, 3), (3, 1), (1, 0) and (2, 2)
- **WHEN** perimeter or eccentricity are read
- **THEN** the perimeters of the first four are 6.2831855, 300000, 8.578423 and 25.526999 within a relative error of 1e-5, the area of (3, 1) is 9.424778 and its eccentricity 0.94280905, and the eccentricity of (1, 0) is 1 and of (2, 2) is 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns pi times the axis sum for every ellipse, giving 9.424778 for half sizes 2 and 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-083 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:810`, `crates/bevy_shape/src/dim2.rs:833`, `crates/bevy_shape/src/dim2.rs:843`, `crates/bevy_shape/src/dim2.rs:854`, `crates/bevy_shape/src/dim2.rs:865`, `crates/bevy_shape/src/dim2.rs:874`, `crates/bevy_shape/src/dim2.rs:880`, `crates/bevy_shape/src/dim2.rs:888`, `crates/bevy_shape/src/dim2.rs:896`.

Deviation from Bevy v0.20.1: the zero ellipse has perimeter 0 instead of NaN, because a / b is 0 / 0 there and skips the branch the comment reserves for equal axes, citing crates/bevy_shape/src/dim2.rs:900.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-084 Circular arc geometry

The Hearth 2D arc shall store a radius and half angle, build from a full angle in radians or degrees or a turn fraction, and report angle, length, endpoints symmetric about the positive y axis, midpoint on the y axis, half chord and chord length, chord midpoint, an apothem negative for major arcs, sagitta as radius minus apothem, and minor for half angles up to pi over 2 and major for half angles from pi over 2.

#### Scenario: Acceptance

- **GIVEN** an arc of radius 1 and half angle pi over 4
- **WHEN** length, chord_length, apothem, sagitta, is_minor and is_major are read
- **THEN** the results are 1.5707964, 1.4142135, 0.70710677, 0.29289323, true and false, and the endpoints are (-0.70710677, 0.70710677) and (0.70710677, 0.70710677)

#### Scenario: Half and full circle

- **GIVEN** the arc from_radians(1, pi) and the arc from_degrees(1, 360)
- **WHEN** endpoints, apothem, sagitta, is_minor and is_major are read
- **THEN** the half circle has endpoints (-1, 0) and (1, 0), apothem 0, sagitta 1 and is both minor and major, and the full circle has both endpoints at (0, -1), apothem -1, sagitta 2, is_minor false and is_major true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports the half chord length as the chord length
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-084 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:145`, `crates/bevy_shape/src/dim2.rs:151`, `crates/bevy_shape/src/dim2.rs:160`, `crates/bevy_shape/src/dim2.rs:171`, `crates/bevy_shape/src/dim2.rs:180`, `crates/bevy_shape/src/dim2.rs:186`, `crates/bevy_shape/src/dim2.rs:192`, `crates/bevy_shape/src/dim2.rs:198`, `crates/bevy_shape/src/dim2.rs:210`, `crates/bevy_shape/src/dim2.rs:216`, `crates/bevy_shape/src/dim2.rs:222`, `crates/bevy_shape/src/dim2.rs:228`, `crates/bevy_shape/src/dim2.rs:241`, `crates/bevy_shape/src/dim2.rs:251`, `crates/bevy_shape/src/dim2.rs:259`, `crates/bevy_shape/src/dim2.rs:267`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-085 Circular sector and segment geometry

The Hearth circular sector and segment shall wrap an arc built from a half angle or from radians, degrees or turns, delegate their arc queries to it, report sector area as radius squared times half angle and sector perimeter as two radii plus the arc length, capped at the full circumference for half angles of at least pi, and report segment area as half the radius squared times the angle minus its sine and segment perimeter as chord plus arc length.

#### Scenario: Acceptance

- **GIVEN** a sector and a segment of radius 1 and half angle pi over 2
- **WHEN** area and perimeter are read for both
- **THEN** the sector area is 1.5707964 and its perimeter 5.141593, and the segment area is 1.5707964 and its perimeter 5.141593

#### Scenario: Quarter and full circle

- **GIVEN** the sector and segment from_turns(1, 0.25) and from_degrees(1, 360)
- **WHEN** area and perimeter are read
- **THEN** the quarter sector gives area 0.7853982 and perimeter 3.5707964, the quarter segment area 0.2853982 and perimeter 2.9850099, and the full circle sector and segment give area 3.1415927 and perimeter 6.2831855

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that computes the sector area from the full angle
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-085 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:308`, `crates/bevy_shape/src/dim2.rs:313`, `crates/bevy_shape/src/dim2.rs:325`, `crates/bevy_shape/src/dim2.rs:333`, `crates/bevy_shape/src/dim2.rs:341`, `crates/bevy_shape/src/dim2.rs:351`, `crates/bevy_shape/src/dim2.rs:359`, `crates/bevy_shape/src/dim2.rs:377`, `crates/bevy_shape/src/dim2.rs:409`, `crates/bevy_shape/src/dim2.rs:460`, `crates/bevy_shape/src/dim2.rs:465`, `crates/bevy_shape/src/dim2.rs:473`, `crates/bevy_shape/src/dim2.rs:481`, `crates/bevy_shape/src/dim2.rs:525`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-086 Rhombus measures

The Hearth rhombus shall store half diagonals, build from full diagonals, from a side length or from an inradius as a square, report side as the half diagonal length, circumradius as the larger half diagonal, inradius as the half diagonal product over the side or 0 for a zero side, area and perimeter, and return the closest point on the filled rhombus, which is the point itself inside, a clamped edge or vertex point outside, and the origin for a zero rhombus.

#### Scenario: Acceptance

- **GIVEN** a rhombus with diagonals 4 and 2
- **WHEN** side, area and closest_point for (5, 0) are read
- **THEN** the results are 2.236068, 4 and (2, 0)

#### Scenario: Bevy reference values

- **GIVEN** the rhombus with diagonals 3 and 4, the rhombus with diagonals 2 and 1, and the zero rhombus
- **WHEN** measures and closest points are read
- **THEN** the first gives area 6, perimeter 10, side 2.5, inradius 1.2 and circumradius 2, the second maps (10, 0) to (1, 0), (-0.2, -0.2) to itself and (-0.55, 0.35) to (-0.5, 0.25), and the zero rhombus gives 0 for every measure and the origin for every closest point

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses full diagonals as half diagonals
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-086 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:1081`, `crates/bevy_shape/src/dim2.rs:1089`, `crates/bevy_shape/src/dim2.rs:1097`, `crates/bevy_shape/src/dim2.rs:1106`, `crates/bevy_shape/src/dim2.rs:1113`, `crates/bevy_shape/src/dim2.rs:1121`, `crates/bevy_shape/src/dim2.rs:1135`, `crates/bevy_shape/src/dim2.rs:1174`, `crates/bevy_shape/src/dim2.rs:1180`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-087 Planes and lines in 2D

The Hearth 2D plane and line shall model unbounded primitives through the origin, the plane storing a unit normal that defaults to the y axis and the line storing a unit direction, with plane construction from a vector normalizing it and aborting for a zero, infinite or NaN vector.

#### Scenario: Acceptance

- **GIVEN** the vector (0, 2)
- **WHEN** Plane2d new is called
- **THEN** the plane normal is (0, 1)

#### Scenario: Invalid normal

- **GIVEN** the vector (0, 0)
- **WHEN** Plane2d new is called
- **THEN** the call aborts with the message normal must be nonzero and finite

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores the unnormalized vector
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-087 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:1198`, `crates/bevy_shape/src/dim2.rs:1207`, `crates/bevy_shape/src/dim2.rs:1219`, `crates/bevy_shape/src/dim2.rs:1240`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-088 Segment 2D construction and queries

The Hearth 2D segment shall store two endpoints, build from two points, from a direction and length or a scaled direction centered on the origin, or from a ray and length, report endpoints, center, length, squared length, direction and left and right normals with scaled forms, and for a zero length segment make the try variants return the invalid direction error and the plain direction and normal accessors abort.

#### Scenario: Acceptance

- **GIVEN** the segment from (0, 0) to (2, 0)
- **WHEN** length, center, direction, left_normal and right_normal are read
- **THEN** the results are 2, (1, 0), (1, 0), (0, 1) and (0, -1)

#### Scenario: Centered constructors and zero length

- **GIVEN** from_direction_and_length with the x axis and length 4, and the segment from (1, 1) to (1, 1)
- **WHEN** the endpoints of the first and try_direction of the second are read
- **THEN** the first has endpoints (-2, 0) and (2, 0), and try_direction on the second returns the invalid direction error while direction aborts

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the right normal for left_normal
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-088 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:1279`, `crates/bevy_shape/src/dim2.rs:1289`, `crates/bevy_shape/src/dim2.rs:1301`, `crates/bevy_shape/src/dim2.rs:1313`, `crates/bevy_shape/src/dim2.rs:1334`, `crates/bevy_shape/src/dim2.rs:1340`, `crates/bevy_shape/src/dim2.rs:1346`, `crates/bevy_shape/src/dim2.rs:1358`, `crates/bevy_shape/src/dim2.rs:1369`, `crates/bevy_shape/src/dim2.rs:1375`, `crates/bevy_shape/src/dim2.rs:1387`, `crates/bevy_shape/src/dim2.rs:1398`, `crates/bevy_shape/src/dim2.rs:1406`, `crates/bevy_shape/src/dim2.rs:1419`, `crates/bevy_shape/src/dim2.rs:1430`, `crates/bevy_shape/src/dim2.rs:1438`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-089 Segment 2D transforms and closest point

The Hearth 2D segment shall return copies transformed by an isometry, translated, rotated around the origin, a point or its center, centered at the origin, resized around its center by the length ratio, and reversed by swapping its endpoints, and return the closest point on the segment, clamping the projection of the point to the first or second endpoint.

#### Scenario: Acceptance

- **GIVEN** the segment from (0, 0) to (2, 0)
- **WHEN** resized(4), reversed and closest_point for (5, 1) are evaluated
- **THEN** the results are the segment from (-1, 0) to (3, 0), the segment from (2, 0) to (0, 0) and the point (2, 0)

#### Scenario: Bevy reference values

- **GIVEN** the segment from (0, 0) to (3, 0) and the zero length segment at (0, 0)
- **WHEN** closest_point for (1, 6) and for (-1, 1) is evaluated
- **THEN** the first returns (1, 0), and the zero length segment returns (0, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that resizes about the first endpoint
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-089 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:1445`, `crates/bevy_shape/src/dim2.rs:1455`, `crates/bevy_shape/src/dim2.rs:1461`, `crates/bevy_shape/src/dim2.rs:1467`, `crates/bevy_shape/src/dim2.rs:1476`, `crates/bevy_shape/src/dim2.rs:1482`, `crates/bevy_shape/src/dim2.rs:1489`, `crates/bevy_shape/src/dim2.rs:1499`, `crates/bevy_shape/src/dim2.rs:1507`, `crates/bevy_shape/src/dim2.rs:1514`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-090 Polylines in 2D

The Hearth 2D polyline shall store an ordered vertex list built from any sequence of points, and build from a start point, an end point and a subdivision count n a polyline of n plus 2 evenly spaced vertices that includes both end points.

#### Scenario: Acceptance

- **GIVEN** the start (0, 0), the end (3, 0) and 2 subdivisions
- **WHEN** with_subdivisions is called
- **THEN** the vertices are (0, 0), (1, 0), (2, 0) and (3, 0)

#### Scenario: No subdivisions

- **GIVEN** the start (0, 0), the end (3, 0) and 0 subdivisions
- **WHEN** with_subdivisions is called
- **THEN** the vertices are (0, 0) and (3, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the last vertex
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-090 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:1572`, `crates/bevy_shape/src/dim2.rs:1582`, `crates/bevy_shape/src/dim2.rs:1601`, `crates/bevy_shape/src/dim2.rs:1608`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-091 Triangle 2D queries

The Hearth 2D triangle shall report its winding order from the sign of the cross product of its edges with values within the f32 epsilon as invalid, its circumcircle and circumcenter (non-finite for collinear vertices), degenerate for a cross product length below 1e-6, acute or obtuse by comparing the largest squared side with the sum of the other two so that a right triangle is neither, area, perimeter, and reverse its winding by swapping the first and third vertices.

#### Scenario: Acceptance

- **GIVEN** the triangle (0, 0), (1, 0), (0, 1)
- **WHEN** winding_order, circumcircle, area, is_acute, is_obtuse and reversed are read
- **THEN** the winding is counterclockwise, the circumcircle has center (0.5, 0.5) and radius 0.70710677, the area is 0.5, the triangle is neither acute nor obtuse, and the reversed triangle (0, 1), (1, 0), (0, 0) is clockwise

#### Scenario: Bevy reference values

- **GIVEN** the triangles of the Bevy triangle tests
- **WHEN** area, perimeter, circumcircle, degeneracy and winding are read
- **THEN** (-2, -1), (1, 4), (7, 0) has area 21 and perimeter 22.097439, (10, 2), (-5, -3), (2, -1) has circumcenter (-28.5, 92.5) and radius 98.34887, (-1, 0), (0, 0), (1, 0) is degenerate with a non-finite circumcenter, and (0, 2), (0, -1), (0, -1.2) has the invalid winding order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports clockwise for counterclockwise triangles
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-091 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:1652`, `crates/bevy_shape/src/dim2.rs:1661`, `crates/bevy_shape/src/dim2.rs:1675`, `crates/bevy_shape/src/dim2.rs:1713`, `crates/bevy_shape/src/dim2.rs:1722`, `crates/bevy_shape/src/dim2.rs:1741`, `crates/bevy_shape/src/dim2.rs:1761`, `crates/bevy_shape/src/dim2.rs:1768`, `crates/bevy_shape/src/dim2.rs:1777`, `crates/bevy_shape/src/dim2.rs:1784`, `crates/bevy_shape/src/lib.rs:65`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-092 Rectangle measures

The Hearth rectangle shall store a half size, build from width and height, a full size, two opposite corners in any order or a side length, report size, area and perimeter, and return the closest point on the filled rectangle by clamping the point to the half size box.

#### Scenario: Acceptance

- **GIVEN** the rectangle of width 4 and height 2
- **WHEN** area, perimeter and closest_point for (5, 5) and (0.25, 0.1) are read
- **THEN** the results are 8, 12, (2, 1) and (0.25, 0.1)

#### Scenario: From corners

- **GIVEN** the corners (1.5, 3.5) and (-1.5, -3.5)
- **WHEN** Rectangle from_corners is called
- **THEN** the result equals the rectangle of width 3 and height 7 with area 21 and perimeter 20

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores the full size as the half size
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-092 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:1827`, `crates/bevy_shape/src/dim2.rs:1833`, `crates/bevy_shape/src/dim2.rs:1841`, `crates/bevy_shape/src/dim2.rs:1850`, `crates/bevy_shape/src/dim2.rs:1858`, `crates/bevy_shape/src/dim2.rs:1867`, `crates/bevy_shape/src/dim2.rs:1876`, `crates/bevy_shape/src/dim2.rs:1882`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-093 Polygons and convex polygons

The Hearth polygons shall store their vertices in order, treat a polygon as simple for fewer than 3 vertices, for 3 vertices with nonzero area, or for no crossing or touching of non adjacent edges, and build a convex polygon exposing its vertices that returns the concave error for any consecutive vertex triple whose winding order, collinear counting as invalid, differs from that of the last, first and second vertices, with an unchecked constructor skipping this check, and return the concave error for an empty or single vertex list instead of aborting.

#### Scenario: Acceptance

- **GIVEN** the square (0, 0), (1, 0), (1, 1), (0, 1) and the bow tie (0, 0), (1, 0), (0, 1), (1, 1)
- **WHEN** ConvexPolygon new and Polygon is_simple are called on each
- **THEN** the square is simple and accepted with its vertices in order, and the bow tie is not simple and is rejected with the concave error, and ConvexPolygon new on the empty list returns the concave error

#### Scenario: Bevy reference values

- **GIVEN** the vertex lists of the Bevy polygon tests
- **WHEN** is_polygon_simple is called
- **THEN** the empty list is simple, and the square with a side punching through the opposite side, the square with a vertex touching the opposite side, three collinear points and two identical points with a third are not simple

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts a concave vertex list
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-093 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:1920`, `crates/bevy_shape/src/dim2.rs:1929`, `crates/bevy_shape/src/dim2.rs:1967`, `crates/bevy_shape/src/dim2.rs:1992`, `crates/bevy_shape/src/dim2.rs:2008`, `crates/bevy_shape/src/dim2.rs:2016`, `crates/bevy_shape/src/polygon.rs:259`.

Deviation from Bevy v0.20.1: ConvexPolygon new returns the concave error for an empty or single vertex list instead of panicking on the vertex index len - 1 or 1, which its documented errors do not allow, citing crates/bevy_shape/src/dim2.rs:1995 and crates/bevy_shape/src/dim2.rs:1991.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-094 Regular polygon measures

The Hearth regular polygon shall store a circumcircle and side count, abort on construction for a circumradius with a negative sign or fewer than 3 sides, report circumradius, inradius, side length, internal and external angles in degrees and radians, area and perimeter, and generate its vertices counterclockwise on the circumcircle starting at the top vertex rotated by a given angle.

#### Scenario: Acceptance

- **GIVEN** the regular polygon with circumradius 1 and 4 sides
- **WHEN** side_length, internal_angle_degrees and the first vertex for rotation 0 and for rotation pi over 4 are read
- **THEN** the results are 1.4142135, 90, a vertex within 1e-7 of (0, 1) and a vertex within 1e-7 of (-0.70710677, 0.70710677)

#### Scenario: Bevy reference values

- **GIVEN** the regular polygon with circumradius 3 and 6 sides
- **WHEN** its measures are read
- **THEN** the inradius is 2.598076, the side length 3, the area 23.38268 within 1e-5, the perimeter 18, the internal angle 120 degrees and the external angle 60 degrees

#### Scenario: Invalid construction

- **GIVEN** the circumradius 1 with 2 sides or the circumradius -1 with 4 sides
- **WHEN** RegularPolygon new is called
- **THEN** the call aborts

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that starts the vertices at (1, 0)
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-094 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:2069`, `crates/bevy_shape/src/dim2.rs:2087`, `crates/bevy_shape/src/dim2.rs:2096`, `crates/bevy_shape/src/dim2.rs:2102`, `crates/bevy_shape/src/dim2.rs:2111`, `crates/bevy_shape/src/dim2.rs:2120`, `crates/bevy_shape/src/dim2.rs:2129`, `crates/bevy_shape/src/dim2.rs:2138`, `crates/bevy_shape/src/dim2.rs:2146`, `crates/bevy_shape/src/dim2.rs:2162`, `crates/bevy_shape/src/dim2.rs:2170`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-095 Capsule 2D measures

The Hearth 2D capsule shall store a radius and a half length of its straight section along the y axis, build from a radius and full length, report area as pi times the radius squared plus the inner rectangle area and perimeter as two pi times the radius plus four half lengths, and convert to its inner rectangle of width twice the radius and height twice the half length.

#### Scenario: Acceptance

- **GIVEN** the capsule with radius 1 and length 2
- **WHEN** area, perimeter and to_inner_rectangle are read
- **THEN** the results are 7.141593, 10.283185 and the rectangle of width 2 and height 2

#### Scenario: Bevy reference values

- **GIVEN** the capsule with radius 2 and length 9
- **WHEN** area, perimeter and to_inner_rectangle are read
- **THEN** the results are 48.566371, 30.566371 and the rectangle of width 4 and height 9

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits the end caps from the area
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-095 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:2190`, `crates/bevy_shape/src/dim2.rs:2212`, `crates/bevy_shape/src/dim2.rs:2221`, `crates/bevy_shape/src/dim2.rs:2229`, `crates/bevy_shape/src/dim2.rs:2236`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-096 Rings and insets

The Hearth ring shall pair an outer shape with an inner shape of the same kind, build from a primitive and a thickness by insetting a copy of the primitive by that thickness for the circle, capsule, rectangle, rhombus, triangle, regular polygon and circular segment, and report area as outer minus inner area and perimeter as outer plus inner perimeter.

#### Scenario: Acceptance

- **GIVEN** the circle of radius 2 and thickness 1
- **WHEN** to_ring is applied and area and perimeter are read
- **THEN** the inner radius is 1, the area is 9.424778 and the perimeter is 18.849556

#### Scenario: Rectangle inset

- **GIVEN** the rectangle of width 4 and height 2 and thickness 0.5
- **WHEN** to_ring is applied
- **THEN** the inner rectangle has half size (1.5, 0.5) and the ring area is 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that insets by twice the thickness
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-096 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:2258`, `crates/bevy_shape/src/dim2.rs:2269`, `crates/bevy_shape/src/dim2.rs:2281`, `crates/bevy_shape/src/dim2.rs:2289`, `crates/bevy_shape/src/dim2.rs:2294`, `crates/bevy_shape/src/dim2.rs:2314`, `crates/bevy_shape/src/inset.rs:11`, `crates/bevy_shape/src/inset.rs:23`, `crates/bevy_shape/src/inset.rs:30`, `crates/bevy_shape/src/inset.rs:52`, `crates/bevy_shape/src/inset.rs:63`, `crates/bevy_shape/src/inset.rs:70`, `crates/bevy_shape/src/inset.rs:77`, `crates/bevy_shape/src/inset.rs:88`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
