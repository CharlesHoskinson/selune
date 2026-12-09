# Hearth 3D primitives (bevy_shape)

## ADDED Requirements

### Requirement: HFD-097 Sphere and cuboid measures

The Hearth sphere and cuboid shall store a radius or half size, build a cuboid from sizes, corners or a side length, report diameter or size, surface area and volume, and return the closest point on the filled shape.

#### Scenario: Acceptance

- **GIVEN** the sphere of radius 1 and the cuboid of size 2 by 4 by 6
- **WHEN** area, volume and closest_point for (5, 0, 0) are read
- **THEN** the sphere has area 12.566371 and volume 4.1887903, the cuboid has area 88 and volume 48, and the closest points are (1, 0, 0) and (1, 0, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores the full size as the half size of the cuboid
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-097 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:30`, `crates/bevy_shape/src/dim3.rs:47`, `crates/bevy_shape/src/dim3.rs:53`, `crates/bevy_shape/src/dim3.rs:62`, `crates/bevy_shape/src/dim3.rs:691`, `crates/bevy_shape/src/dim3.rs:710`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-098 Planes in 3D

The Hearth 3D plane and infinite plane shall store a unit normal, construct from a normal or from three points with the normal oriented by their winding, report the signed distance of a point, project a point onto the plane and give isometries into and out of the xy plane.

#### Scenario: Acceptance

- **GIVEN** the points (0, 0, 0), (1, 0, 0) and (0, 1, 0)
- **WHEN** InfinitePlane3d from_points is built and signed_distance of (0, 0, 2) is read
- **THEN** the normal is (0, 0, 1) and the signed distance is 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that orients the normal by clockwise winding
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-098 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:103`, `crates/bevy_shape/src/dim3.rs:129`, `crates/bevy_shape/src/dim3.rs:147`, `crates/bevy_shape/src/dim3.rs:187`, `crates/bevy_shape/src/dim3.rs:208`, `crates/bevy_shape/src/dim3.rs:230`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-099 Segment 3D construction and transforms

The Hearth 3D segment shall store two endpoints, construct from a direction and length, a scaled direction or a ray and length, report endpoints, center, length and direction, return transformed, translated, rotated, centered, resized and reversed copies and the closest point on the segment, and the Hearth 3D line shares its direction type.

#### Scenario: Acceptance

- **GIVEN** the segment from (0, 0, 0) to (0, 0, 2)
- **WHEN** length, direction and closest_point for (1, 1, 5) are read
- **THEN** the results are 2, (0, 0, 1) and (0, 0, 2)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that clamps the closest point to the first endpoint only
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-099 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:364`, `crates/bevy_shape/src/dim3.rs:384`, `crates/bevy_shape/src/dim3.rs:402`, `crates/bevy_shape/src/dim3.rs:412`, `crates/bevy_shape/src/dim3.rs:424`, `crates/bevy_shape/src/dim3.rs:436`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-100 Polylines in 3D

The Hearth 3D polyline shall store an ordered vertex list built from points and subdivide a segment into a polyline with a given number of interior points.

#### Scenario: Acceptance

- **GIVEN** the segment from (0, 0, 0) to (0, 0, 3)
- **WHEN** with_subdivisions(2) is called
- **THEN** the vertices are spaced 1 apart along z

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the first vertex
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-100 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:631`, `crates/bevy_shape/src/dim3.rs:658`, `crates/bevy_shape/src/dim3.rs:665`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-101 Cylinder capsule and cone measures

The Hearth shape library shall store the cylinder, 3D capsule and cone as a radius and a height or half length along the y axis, report their base circle, slant height, lateral area, base area, total surface area and volume, and convert a capsule to its inner cylinder.

#### Scenario: Acceptance

- **GIVEN** the cylinder of radius 1 and height 2 and the cone of radius 1 and height 1
- **WHEN** lateral_area and volume are read
- **THEN** the cylinder gives 12.566371 and 6.2831855, and the cone gives 4.4428830 and 1.0471976

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the height instead of the slant height for the cone lateral area
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-101 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:784`, `crates/bevy_shape/src/dim3.rs:806`, `crates/bevy_shape/src/dim3.rs:815`, `crates/bevy_shape/src/dim3.rs:825`, `crates/bevy_shape/src/dim3.rs:831`, `crates/bevy_shape/src/dim3.rs:863`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-102 Conical frustum and torus measures

The Hearth shape library shall report for a conical frustum its bottom and top bases, slant height, lateral and base areas, surface area and volume, and for a torus of minor and major radius its inner and outer radius, its kind as ring, horn, spindle or invalid, surface area and volume.

#### Scenario: Acceptance

- **GIVEN** the torus with minor radius 1 and major radius 3, and one with both radii 1
- **WHEN** inner_radius, outer_radius and kind are read
- **THEN** the first gives 2, 4 and ring, and the second gives horn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that classifies equal radii as a spindle torus
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-102 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:1017`, `crates/bevy_shape/src/dim3.rs:1042`, `crates/bevy_shape/src/dim3.rs:1050`, `crates/bevy_shape/src/dim3.rs:1060`, `crates/bevy_shape/src/dim3.rs:1068`, `crates/bevy_shape/src/dim3.rs:1074`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-103 Triangle 3D queries

The Hearth 3D triangle shall report its unit normal or the direction error for a degenerate triangle, whether it is degenerate, acute or obtuse, its centroid, largest side and circumcenter, area and perimeter, and reverse its winding.

#### Scenario: Acceptance

- **GIVEN** the triangle (0, 0, 0), (1, 0, 0), (0, 1, 0)
- **WHEN** normal, centroid and area are read
- **THEN** the results are (0, 0, 1), (0.33333334, 0.33333334, 0) and 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the negated normal
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-103 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:1243`, `crates/bevy_shape/src/dim3.rs:1266`, `crates/bevy_shape/src/dim3.rs:1282`, `crates/bevy_shape/src/dim3.rs:1294`, `crates/bevy_shape/src/dim3.rs:1303`, `crates/bevy_shape/src/dim3.rs:1322`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-104 Tetrahedron measures

The Hearth tetrahedron shall store four vertices and report signed volume, volume, surface area, centroid and its four faces as triangles.

#### Scenario: Acceptance

- **GIVEN** the tetrahedron (0, 0, 0), (1, 0, 0), (0, 1, 0), (0, 0, 1)
- **WHEN** signed_volume, centroid and area are read
- **THEN** the results are 0.16666667 in magnitude, (0.25, 0.25, 0.25) and 2.3660254

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits one face from the area
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-104 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:1440`, `crates/bevy_shape/src/dim3.rs:1465`, `crates/bevy_shape/src/dim3.rs:1477`, `crates/bevy_shape/src/dim3.rs:1491`, `crates/bevy_shape/src/dim3.rs:1501`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-105 Extrusions

The Hearth extrusion shall extrude a 2D primitive along z by a depth into a prism whose surface area is twice the base area plus the base perimeter times the depth and whose volume is the base area times the depth.

#### Scenario: Acceptance

- **GIVEN** the extrusion of a unit square by depth 2
- **WHEN** area and volume are read
- **THEN** the results are 10 and 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the half depth in the volume
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-105 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/dim3.rs:1546`, `crates/bevy_shape/src/dim3.rs:1557`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-106 Primitive and measurement traits

The Hearth shape library shall mark 2D and 3D primitives with a primitive trait and provide perimeter and area for every 2D primitive with finite size and surface area and volume for every 3D primitive with finite size.

#### Scenario: Acceptance

- **GIVEN** the 2D and 3D primitives with finite size
- **WHEN** their measurement functions are evaluated
- **THEN** every one returns a finite nonnegative value equal to Bevy within 1e-5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns zero perimeter for the triangle
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-106 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/lib.rs:53`, `crates/bevy_shape/src/lib.rs:56`, `crates/bevy_shape/src/lib.rs:78`, `crates/bevy_shape/src/lib.rs:87`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
