# Hearth 2D primitives (bevy_shape)

## ADDED Requirements

### Requirement: HFD-082 Circle and annulus measures

The Hearth circle and annulus shall store a radius or an inner and outer circle, report diameter and thickness, area and perimeter, and return the closest point on the filled shape to a given point, which is the point itself for points inside.

#### Scenario: Acceptance

- **GIVEN** a circle of radius 2 and an annulus with radii 1 and 2
- **WHEN** area, perimeter and closest_point for (4, 0) and (0.5, 0) are evaluated
- **THEN** the circle area is 12.566371, perimeter 12.566371, the closest points are (2, 0) and for the annulus (1, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the center as the closest point for inside points
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-082 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:35`, `crates/bevy_shape/src/dim2.rs:52`, `crates/bevy_shape/src/dim2.rs:58`, `crates/bevy_shape/src/dim2.rs:67`, `crates/bevy_shape/src/dim2.rs:962`, `crates/bevy_shape/src/dim2.rs:984`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-083 Ellipse measures

The Hearth ellipse shall store two half sizes, build from a full size, report eccentricity, focal length, semi major and semi minor axes, area as pi times the half sizes, and perimeter by the Bevy series approximation within 1e-3 relative error of the exact value.

#### Scenario: Acceptance

- **GIVEN** the ellipse with half sizes 2 and 1
- **WHEN** eccentricity, focal_length, area and perimeter are read
- **THEN** the results are 0.8660254, 1.7320508, 6.2831855 and 9.688448 within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses Ramanujan first approximation with error above 1e-3
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-083 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:810`, `crates/bevy_shape/src/dim2.rs:833`, `crates/bevy_shape/src/dim2.rs:843`, `crates/bevy_shape/src/dim2.rs:854`, `crates/bevy_shape/src/dim2.rs:865`, `crates/bevy_shape/src/dim2.rs:874`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-084 Circular arc geometry

The Hearth 2D arc shall construct itself from a radius and a half angle given in radians, degrees or turns, and report angle, length, endpoints, midpoint, chord length and midpoint, apothem, sagitta and whether it is a minor or major arc, including the zero angle, zero radius, quarter, half and full circle cases.

#### Scenario: Acceptance

- **GIVEN** an arc of radius 1 and half angle pi over 4
- **WHEN** length, chord_length, sagitta and is_minor are read
- **THEN** the results are 1.5707964, 1.4142135, 0.29289323 and true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports the half chord length as the chord length
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-084 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:123`, `crates/bevy_shape/src/dim2.rs:145`, `crates/bevy_shape/src/dim2.rs:151`, `crates/bevy_shape/src/dim2.rs:160`, `crates/bevy_shape/src/dim2.rs:171`, `crates/bevy_shape/src/dim2.rs:180`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-085 Circular sector and segment geometry

The Hearth circular sector and circular segment shall wrap an arc, be built from radians, degrees or turns, report half angle, angle, radius, arc length, chord and midpoint, apothem and sagitta from the arc, and report sector area as half angle times radius squared and segment area as sector area minus the triangle.

#### Scenario: Acceptance

- **GIVEN** a sector and a segment of radius 1 and half angle pi over 2
- **WHEN** area is read for both
- **THEN** the sector area is 1.5707964 and the segment area is 1.5707964

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that computes the sector area from the full angle
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-085 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:291`, `crates/bevy_shape/src/dim2.rs:325`, `crates/bevy_shape/src/dim2.rs:333`, `crates/bevy_shape/src/dim2.rs:341`, `crates/bevy_shape/src/dim2.rs:351`, `crates/bevy_shape/src/dim2.rs:359`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-086 Rhombus measures

The Hearth rhombus shall store half diagonals, build from a side length or an inradius as a square, report side, circumradius and inradius, area and perimeter, and return the closest point on the filled rhombus.

#### Scenario: Acceptance

- **GIVEN** a rhombus with diagonals 4 and 2
- **WHEN** side, area and closest_point for (5, 0) are read
- **THEN** the results are 2.236068, 4 and (2, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses full diagonals as half diagonals
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-086 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:1062`, `crates/bevy_shape/src/dim2.rs:1081`, `crates/bevy_shape/src/dim2.rs:1089`, `crates/bevy_shape/src/dim2.rs:1097`, `crates/bevy_shape/src/dim2.rs:1106`, `crates/bevy_shape/src/dim2.rs:1113`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-087 Planes and lines in 2D

The Hearth 2D plane and line shall store a unit normal or a direction through the origin as unbounded primitives, normalizing the given vector and returning the direction error for a zero, infinite or NaN vector.

#### Scenario: Acceptance

- **GIVEN** the vector (0, 2) and the vector (0, 0)
- **WHEN** Plane2d new is called for each
- **THEN** the first gives normal (0, 1) and the second fails the direction check

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores the unnormalized vector
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-087 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:1198`, `crates/bevy_shape/src/dim2.rs:1219`, `crates/bevy_shape/src/dim2.rs:1240`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-088 Segment 2D construction and queries

The Hearth 2D segment shall store two endpoints, build from a direction and length, a scaled direction, or a ray and length, and report its endpoints, center, length, squared length, direction and scaled direction, the left and right normals and their scaled forms, with try variants returning the direction error for a zero length segment.

#### Scenario: Acceptance

- **GIVEN** the segment from (0, 0) to (2, 0)
- **WHEN** length, direction, left_normal and right_normal are read
- **THEN** the results are 2, (1, 0), (0, 1) and (0, -1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the right normal for left_normal
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-088 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:1261`, `crates/bevy_shape/src/dim2.rs:1279`, `crates/bevy_shape/src/dim2.rs:1289`, `crates/bevy_shape/src/dim2.rs:1301`, `crates/bevy_shape/src/dim2.rs:1313`, `crates/bevy_shape/src/dim2.rs:1321`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-089 Segment 2D transforms and closest point

The Hearth 2D segment shall return copies transformed by an isometry, translated, rotated around the origin, a point or its center, centered at the origin, resized around its center, and reversed, and return the closest point on the segment to a given point.

#### Scenario: Acceptance

- **GIVEN** the segment from (0, 0) to (2, 0)
- **WHEN** resized(4) and closest_point for (5, 1) are evaluated
- **THEN** the results are the segment from (-1, 0) to (3, 0) and the point (2, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that resizes about the first endpoint
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-089 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:1445`, `crates/bevy_shape/src/dim2.rs:1455`, `crates/bevy_shape/src/dim2.rs:1461`, `crates/bevy_shape/src/dim2.rs:1467`, `crates/bevy_shape/src/dim2.rs:1476`, `crates/bevy_shape/src/dim2.rs:1482`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-090 Polylines in 2D

The Hearth 2D polyline shall store an ordered vertex list built from points and subdivide a segment into a polyline with a given number of interior points.

#### Scenario: Acceptance

- **GIVEN** the segment from (0, 0) to (3, 0)
- **WHEN** with_subdivisions(2) is called
- **THEN** the vertices are (0, 0), (1, 0), (2, 0) and (3, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the last vertex
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-090 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:1572`, `crates/bevy_shape/src/dim2.rs:1601`, `crates/bevy_shape/src/dim2.rs:1608`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-091 Triangle 2D queries

The Hearth 2D triangle shall report its winding order as clockwise, counterclockwise or invalid for degenerate input, its circumcircle and circumcenter, whether it is degenerate, acute or obtuse, area and perimeter, and reverse its winding.

#### Scenario: Acceptance

- **GIVEN** the triangle (0, 0), (1, 0), (0, 1)
- **WHEN** winding_order, circumcircle and area are read
- **THEN** the winding is counterclockwise, the circumcircle has center (0.5, 0.5) and radius 0.70710677, and the area is 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports clockwise for counterclockwise triangles
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-091 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:1633`, `crates/bevy_shape/src/dim2.rs:1652`, `crates/bevy_shape/src/dim2.rs:1661`, `crates/bevy_shape/src/dim2.rs:1675`, `crates/bevy_shape/src/dim2.rs:1713`, `crates/bevy_shape/src/dim2.rs:1722`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-092 Rectangle measures

The Hearth rectangle shall store a half size, build from width and height, a full size, two corners or a side length, report size, area and perimeter, and return the closest point on the filled rectangle.

#### Scenario: Acceptance

- **GIVEN** the rectangle of width 4 and height 2
- **WHEN** area, perimeter and closest_point for (5, 5) are read
- **THEN** the results are 8, 12 and (2, 1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores the full size as the half size
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-092 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:1808`, `crates/bevy_shape/src/dim2.rs:1827`, `crates/bevy_shape/src/dim2.rs:1833`, `crates/bevy_shape/src/dim2.rs:1841`, `crates/bevy_shape/src/dim2.rs:1850`, `crates/bevy_shape/src/dim2.rs:1858`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-093 Polygons and convex polygons

The Hearth polygons shall store their vertices in order, report whether a general polygon has no self intersection, expose the vertices of a convex polygon, and return the concave error for a convex polygon built from vertices that are not convex.

#### Scenario: Acceptance

- **GIVEN** the vertices of a square and of a bow tie
- **WHEN** ConvexPolygon new and Polygon is_simple are called
- **THEN** the square is accepted and the bow tie is not simple and is rejected as concave

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts a concave vertex list
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-093 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:1900`, `crates/bevy_shape/src/dim2.rs:1920`, `crates/bevy_shape/src/dim2.rs:1929`, `crates/bevy_shape/src/dim2.rs:1956`, `crates/bevy_shape/src/dim2.rs:1967`, `crates/bevy_shape/src/dim2.rs:1992`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-094 Regular polygon measures

The Hearth regular polygon shall store a circumcircle and side count of at least 3, report circumradius, inradius, side length, internal and external angles in degrees and radians, area and perimeter, and generate vertices starting at a given rotation.

#### Scenario: Acceptance

- **GIVEN** the regular polygon with circumradius 1 and 4 sides
- **WHEN** side_length, internal_angle_degrees and the vertices with rotation 0 are read
- **THEN** the results are 1.4142135, 90 and vertices starting at (0, 1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that starts the vertices at (1, 0)
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-094 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:2042`, `crates/bevy_shape/src/dim2.rs:2069`, `crates/bevy_shape/src/dim2.rs:2087`, `crates/bevy_shape/src/dim2.rs:2096`, `crates/bevy_shape/src/dim2.rs:2102`, `crates/bevy_shape/src/dim2.rs:2111`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-095 Capsule 2D measures

The Hearth 2D capsule shall store a radius and half length along the y axis, report area and perimeter, and convert to its inner rectangle.

#### Scenario: Acceptance

- **GIVEN** the capsule with radius 1 and length 2
- **WHEN** area, perimeter and to_inner_rectangle are read
- **THEN** the results are 7.141593, 10.283185 and the rectangle of size 2 by 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits the end caps from the area
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-095 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:2190`, `crates/bevy_shape/src/dim2.rs:2212`, `crates/bevy_shape/src/dim2.rs:2221`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-096 Rings and insets

The Hearth ring shall pair an outer shape with an inner shape of the same kind, build from a primitive and a thickness by insetting the primitive uniformly, and report area as outer minus inner and perimeter as outer plus inner.

#### Scenario: Acceptance

- **GIVEN** the circle of radius 2 and thickness 1
- **WHEN** to_ring is applied and area is read
- **THEN** the inner radius is 1 and the area is 9.424778

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that insets by twice the thickness
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-096 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim2.rs:2258`, `crates/bevy_shape/src/dim2.rs:2269`, `crates/bevy_shape/src/dim2.rs:2281`, `crates/bevy_shape/src/dim2.rs:2302`, `crates/bevy_shape/src/inset.rs:11`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
