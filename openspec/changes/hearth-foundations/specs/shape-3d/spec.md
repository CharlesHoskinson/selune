# Hearth 3D primitives (bevy_shape)

## ADDED Requirements

### Requirement: HFD-097 Sphere and cuboid measures

The Hearth sphere and cuboid shall store a radius or half size, build a cuboid from three side lengths, a size vector, two corners (half the absolute difference) or one side length, report diameter or size, surface area and volume, and return the closest point on the filled shape centered at the origin, returning a point inside or on the shape unchanged and clamping or projecting an outside point onto the surface.

#### Scenario: Acceptance

- **GIVEN** the sphere of radius 1 and the cuboid of size 2 by 4 by 6
- **WHEN** area, volume and closest_point for (5, 0, 0) are read
- **THEN** the sphere has area 12.566371 and volume 4.1887903, the cuboid has area 88 and volume 48, and the closest points are (1, 0, 0) and (1, 0, 0)

#### Scenario: Inside points and corners

- **GIVEN** the sphere of radius 1 and Cuboid from_corners (3, 1, 0) and (1, 2, 4)
- **WHEN** closest_point for (0.25, 0.1, 0.3) on the sphere and size of the cuboid are read
- **THEN** the sphere returns (0.25, 0.1, 0.3) unchanged and the cuboid size is (2, 1, 4)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores the full size as the half size of the cuboid
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-097 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:47`, `crates/bevy_shape/src/dim3.rs:53`, `crates/bevy_shape/src/dim3.rs:62`, `crates/bevy_shape/src/dim3.rs:80`, `crates/bevy_shape/src/dim3.rs:86`, `crates/bevy_shape/src/dim3.rs:710`, `crates/bevy_shape/src/dim3.rs:716`, `crates/bevy_shape/src/dim3.rs:724`, `crates/bevy_shape/src/dim3.rs:733`, `crates/bevy_shape/src/dim3.rs:741`, `crates/bevy_shape/src/dim3.rs:750`, `crates/bevy_shape/src/dim3.rs:759`, `crates/bevy_shape/src/dim3.rs:767`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-098 Planes in 3D

The Hearth 3D plane and infinite plane shall store a unit normal, panic on a zero or non-finite normal, build from three points with the normal (b - a) x (c - a) and return the centroid of the points as the translation (the bounded plane keeping its default half size 0.5 by 0.5), panic for collinear points, report the signed distance of a point and project it onto the plane under a given isometry, and give isometries that map the plane into the xy plane and back.

#### Scenario: Acceptance

- **GIVEN** the points (0, 0, 0), (1, 0, 0) and (0, 1, 0)
- **WHEN** InfinitePlane3d from_points is built and signed_distance of (0, 0, 2) under the identity isometry is read
- **THEN** the normal is (0, 0, 1), the translation is (0.33333334, 0.33333334, 0) and the signed distance is 2

#### Scenario: Bevy reference points

- **GIVEN** the points (1, 0, 0), (0, 0, 1) and (-1, 0, 0)
- **WHEN** Plane3d from_points is built
- **THEN** the normal is (0, -1, 0), the half size is (0.5, 0.5) and the translation is (0, 0, 0.33333334)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that orients the normal by clockwise winding
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-098 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:129`, `crates/bevy_shape/src/dim3.rs:147`, `crates/bevy_shape/src/dim3.rs:208`, `crates/bevy_shape/src/dim3.rs:230`, `crates/bevy_shape/src/dim3.rs:243`, `crates/bevy_shape/src/dim3.rs:252`, `crates/bevy_shape/src/dim3.rs:281`, `crates/bevy_shape/src/dim3.rs:312`, `crates/bevy_shape/src/dim3.rs:344`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-099 Segment 3D construction and transforms

The Hearth 3D segment and line shall store two endpoints or a unit direction, build a segment centered on the origin from a direction and length or a scaled direction or from a ray origin and length, report endpoints, center, length, squared length, scaled direction and unit direction (panicking for zero length, with a fallible variant), return transformed, translated, rotated, centered, resized around the center and reversed copies, and clamp the closest point to the endpoints.

#### Scenario: Acceptance

- **GIVEN** the segment from (0, 0, 0) to (0, 0, 2)
- **WHEN** length, direction and closest_point for (1, 1, 5) are read
- **THEN** the results are 2, (0, 0, 1) and (0, 0, 2)

#### Scenario: Construction and resizing

- **GIVEN** from_direction_and_length with direction (0, 0, 1) and length 4, and the segment from (0, 0, 0) to (0, 0, 4)
- **WHEN** the first endpoints and resized(2) of the second are read
- **THEN** the first segment is (0, 0, -2) to (0, 0, 2) and the resized segment is (0, 0, 1) to (0, 0, 3)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that clamps the closest point to the first endpoint only
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-099 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:364`, `crates/bevy_shape/src/dim3.rs:402`, `crates/bevy_shape/src/dim3.rs:412`, `crates/bevy_shape/src/dim3.rs:424`, `crates/bevy_shape/src/dim3.rs:436`, `crates/bevy_shape/src/dim3.rs:457`, `crates/bevy_shape/src/dim3.rs:463`, `crates/bevy_shape/src/dim3.rs:481`, `crates/bevy_shape/src/dim3.rs:492`, `crates/bevy_shape/src/dim3.rs:504`, `crates/bevy_shape/src/dim3.rs:514`, `crates/bevy_shape/src/dim3.rs:526`, `crates/bevy_shape/src/dim3.rs:541`, `crates/bevy_shape/src/dim3.rs:548`, `crates/bevy_shape/src/dim3.rs:558`, `crates/bevy_shape/src/dim3.rs:573`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-100 Polylines in 3D

The Hearth 3D polyline shall store an ordered vertex list built from points and, given a start point, an end point and a subdivision count n, build n + 2 evenly spaced vertices from the start to the end inclusive.

#### Scenario: Acceptance

- **GIVEN** the start (0, 0, 0), the end (0, 0, 3) and 2 subdivisions
- **WHEN** with_subdivisions is called
- **THEN** the vertices are (0, 0, 0), (0, 0, 1), (0, 0, 2) and (0, 0, 3)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the first vertex
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-100 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:641`, `crates/bevy_shape/src/dim3.rs:658`, `crates/bevy_shape/src/dim3.rs:665`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-101 Cylinder capsule and cone measures

The Hearth shape library shall store the cylinder as a radius and half height, the 3D capsule as a radius and half length and the cone as a radius and height along the y axis, report the cylinder base circle, lateral area and base area, the cone base circle, slant height, lateral area and base area, the surface area and volume of all three, and convert a capsule to the cylinder of the same radius and half height.

#### Scenario: Acceptance

- **GIVEN** the cylinder of radius 1 and height 2 and the cone of radius 1 and height 1
- **WHEN** lateral_area and volume are read
- **THEN** the cylinder gives 12.566371 and 6.2831855, and the cone gives 4.442883 and 1.0471976

#### Scenario: Bevy reference values

- **GIVEN** the cylinder, capsule and cone of radius 2 and height or length 9
- **WHEN** area and volume are read
- **THEN** the cylinder gives 138.23007 and 113.097336, the capsule gives 163.36282 and 146.60765, and the cone gives 70.49447 and 37.699111, within 1e-5 relative

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the height instead of the slant height for the cone lateral area
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-101 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:806`, `crates/bevy_shape/src/dim3.rs:815`, `crates/bevy_shape/src/dim3.rs:825`, `crates/bevy_shape/src/dim3.rs:831`, `crates/bevy_shape/src/dim3.rs:839`, `crates/bevy_shape/src/dim3.rs:845`, `crates/bevy_shape/src/dim3.rs:885`, `crates/bevy_shape/src/dim3.rs:895`, `crates/bevy_shape/src/dim3.rs:906`, `crates/bevy_shape/src/dim3.rs:913`, `crates/bevy_shape/src/dim3.rs:955`, `crates/bevy_shape/src/dim3.rs:960`, `crates/bevy_shape/src/dim3.rs:970`, `crates/bevy_shape/src/dim3.rs:978`, `crates/bevy_shape/src/dim3.rs:984`, `crates/bevy_shape/src/dim3.rs:992`, `crates/bevy_shape/src/dim3.rs:998`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-102 Conical frustum and torus measures

The Hearth shape library shall report for a conical frustum its bottom and top base circles, slant height, lateral and base areas, surface area and volume, and for a torus of minor and major radius, also built from an inner and outer radius, its inner and outer radius, surface area, volume and its kind as invalid for a non-positive or non-finite radius and otherwise ring, horn or spindle as the major radius is greater than, equal to or less than the minor radius.

#### Scenario: Acceptance

- **GIVEN** the torus with minor radius 1 and major radius 3, and one with both radii 1
- **WHEN** inner_radius, outer_radius and kind are read
- **THEN** the first gives 2, 4 and ring, and the second gives horn

#### Scenario: Bevy reference values

- **GIVEN** Torus new(-0.5, 1), Torus new(1.5, 1) and the frustum with radius_top 1, radius_bottom 2 and height 9
- **WHEN** kind, surface area and volume are read
- **THEN** the tori are spindle and invalid, and the frustum gives slant height 9.055386, area 101.05296 and volume 65.97345

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that classifies equal radii as a spindle torus
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-102 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:1042`, `crates/bevy_shape/src/dim3.rs:1050`, `crates/bevy_shape/src/dim3.rs:1060`, `crates/bevy_shape/src/dim3.rs:1068`, `crates/bevy_shape/src/dim3.rs:1074`, `crates/bevy_shape/src/dim3.rs:1080`, `crates/bevy_shape/src/dim3.rs:1087`, `crates/bevy_shape/src/dim3.rs:1095`, `crates/bevy_shape/src/dim3.rs:1162`, `crates/bevy_shape/src/dim3.rs:1176`, `crates/bevy_shape/src/dim3.rs:1184`, `crates/bevy_shape/src/dim3.rs:1197`, `crates/bevy_shape/src/dim3.rs:1219`, `crates/bevy_shape/src/dim3.rs:1226`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-103 Triangle 3D queries

The Hearth 3D triangle shall report its unit normal (b - a) x (c - a) or the invalid direction error for a cross product of zero, infinite or NaN length, report whether it is degenerate (that cross product shorter than 1e-6, so a degenerate triangle with a small nonzero cross product still has a normal), acute or obtuse by comparing squared side lengths (a right triangle being neither), its centroid, largest side, circumcenter (the midpoint of the largest side for a degenerate triangle), area and perimeter, and reverse its winding by swapping the first and last vertex.

#### Scenario: Acceptance

- **GIVEN** the triangle (0, 0, 0), (1, 0, 0), (0, 1, 0)
- **WHEN** normal, centroid and area are read
- **THEN** the results are (0, 0, 1), (0.33333334, 0.33333334, 0) and 0.5

#### Scenario: Degenerate triangle

- **GIVEN** the triangle (0, 0, 0), (1, 0, 0), (2, 0, 0) and the triangle (0, 0, 0), (0.001, 0, 0), (0, 0.0001, 0)
- **WHEN** is_degenerate, normal and circumcenter are read
- **THEN** the first is degenerate, its normal returns the direction error and its circumcenter is (1, 0, 0), and the second is degenerate while its normal is (0, 0, 1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the negated normal
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-103 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:1282`, `crates/bevy_shape/src/dim3.rs:1294`, `crates/bevy_shape/src/dim3.rs:1303`, `crates/bevy_shape/src/dim3.rs:1322`, `crates/bevy_shape/src/dim3.rs:1341`, `crates/bevy_shape/src/dim3.rs:1359`, `crates/bevy_shape/src/dim3.rs:1367`, `crates/bevy_shape/src/dim3.rs:1392`, `crates/bevy_shape/src/dim3.rs:1413`, `crates/bevy_shape/src/dim3.rs:1422`, `crates/bevy_math/src/direction.rs:588`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-104 Tetrahedron measures

The Hearth tetrahedron shall store four vertices and report the signed volume as the determinant of the edge vectors from the first vertex divided by 6, the volume as its absolute value, the surface area as the sum of the four face areas, the centroid as the vertex mean and its four faces as the triangles (b, c, d), (d, c, a), (a, b, d) and (c, b, a) for vertices a, b, c and d.

#### Scenario: Acceptance

- **GIVEN** the tetrahedron (0, 0, 0), (1, 0, 0), (0, 1, 0), (0, 0, 1)
- **WHEN** signed_volume, centroid and area are read
- **THEN** the results are 0.16666667, (0.25, 0.25, 0.25) and 2.3660254

#### Scenario: Negative orientation

- **GIVEN** the default tetrahedron (0.5, 0.5, 0.5), (-0.5, 0.5, -0.5), (-0.5, -0.5, 0.5), (0.5, -0.5, -0.5)
- **WHEN** signed_volume, volume and area are read
- **THEN** the results are -0.33333334, 0.33333334 and 3.4641016

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits one face from the area
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-104 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:1477`, `crates/bevy_shape/src/dim3.rs:1491`, `crates/bevy_shape/src/dim3.rs:1501`, `crates/bevy_shape/src/dim3.rs:1515`, `crates/bevy_shape/src/dim3.rs:1531`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-105 Extrusions

The Hearth extrusion shall store a 2D primitive and half the given depth along z, and report a surface area of twice the base area plus the base perimeter times the depth and a volume of the base area times the depth.

#### Scenario: Acceptance

- **GIVEN** the extrusion of a unit square by depth 2
- **WHEN** area and volume are read
- **THEN** the results are 10 and 2

#### Scenario: Bevy reference values

- **GIVEN** the extrusion of the circle of radius 0.75 by depth 2.5
- **WHEN** area and volume are read
- **THEN** the results are 15.315264 and 4.417865

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the half depth in the volume
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-105 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:1557`, `crates/bevy_shape/src/dim3.rs:1567`, `crates/bevy_shape/src/dim3.rs:1572`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-106 Primitive and measurement traits

The Hearth shape library shall mark 2D and 3D primitives and the direction types with primitive marker traits, and provide perimeter and area for the 2D shapes Bevy measures (circle, circular sector and segment, ellipse, annulus, rhombus, triangles, rectangle, regular polygon, 2D capsule, ring and bounded 3D plane) and surface area and volume for the 3D shapes Bevy measures (sphere, cuboid, cylinder, 3D capsule, cone, conical frustum, torus, tetrahedron and extrusion).

#### Scenario: Acceptance

- **GIVEN** the triangle (0, 0, 0), (1, 0, 0), (0, 1, 0) and the sphere of radius 4
- **WHEN** their measurement functions are evaluated
- **THEN** the triangle has perimeter 3.4142137 and area 0.5, and the sphere has area 201.06193 and volume 268.08257, within 1e-5 relative

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns zero perimeter for the triangle
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-106 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/lib.rs:53`, `crates/bevy_shape/src/lib.rs:56`, `crates/bevy_shape/src/lib.rs:58`, `crates/bevy_shape/src/lib.rs:78`, `crates/bevy_shape/src/lib.rs:87`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
