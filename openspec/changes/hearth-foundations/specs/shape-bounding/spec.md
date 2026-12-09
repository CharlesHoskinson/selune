# Hearth bounding volumes and ray casts (bevy_shape)

## ADDED Requirements

### Requirement: HFD-111 Bounding volume operations

The Hearth bounding volumes shall report center, half size and visible area, test containment of another volume, merge two volumes, grow and shrink by an amount, scale around the center, and translate, rotate and transform by an isometry, with rotation of an axis-aligned box giving the box that bounds the rotated box.

#### Scenario: Acceptance

- **GIVEN** the 2D box from (-1, -1) to (1, 1)
- **WHEN** it is rotated by 45 degrees and merged with the box from (0, 0) to (3, 3)
- **THEN** the rotated box has half size 1.4142135 and the merged box spans (-1.4142135, -1.4142135) to (3, 3)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that rotates the corners without recomputing the bounds
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-111 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/mod.rs:13`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-112 Volume intersection tests

The Hearth bounding volumes shall report intersection between two boxes, two circles or spheres, and a box with a circle or sphere, counting touching boundaries as intersecting.

#### Scenario: Acceptance

- **GIVEN** the boxes from (0, 0) to (1, 1) and from (1, 1) to (2, 2) and the circle at (3, 3) with radius 0.5
- **WHEN** the intersection tests are evaluated
- **THEN** the two boxes intersect and the box and the circle do not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that treats touching boxes as separate
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-112 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/mod.rs:104`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-113 Axis aligned box 2D

The Hearth 2D axis-aligned box shall build from a center and half size or from a point cloud under an isometry, return its bounding circle and the closest point inside it, and satisfy the bounding volume operations.

#### Scenario: Acceptance

- **GIVEN** the points (1, 1), (-2, 0) and (0, 3)
- **WHEN** from_point_cloud with the identity is built and closest_point for (5, 5) is read
- **THEN** the box spans (-2, 0) to (1, 3) and the closest point is (1, 3)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the isometry rotation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-113 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/bounded2d/mod.rs:27`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:47`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:57`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:72`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:94`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:104`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-114 Bounding circle

The Hearth bounding circle shall build from a center and radius or from a point cloud under an isometry as the circle around the center of the points that reaches the farthest point, report radius, return its bounding box and closest point, and satisfy the bounding volume operations.

#### Scenario: Acceptance

- **GIVEN** the points (1, 0) and (-1, 0)
- **WHEN** from_point_cloud with the identity is built
- **THEN** the circle has center (0, 0) and radius 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the first point as the center
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-114 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/bounded2d/mod.rs:478`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:488`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:501`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:520`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:526`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:538`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-115 Axis aligned box 3D

The Hearth 3D axis-aligned box shall build from a center and half size, from a min and max corner or from a point cloud under an isometry, return its bounding sphere and the closest point inside it, and satisfy the bounding volume operations.

#### Scenario: Acceptance

- **GIVEN** the corners (0, 0, 0) and (2, 2, 2)
- **WHEN** from_min_max is built and the bounding sphere is read
- **THEN** the sphere has center (1, 1, 1) and radius 1.7320508

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the half size length as the diameter
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-115 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/bounded3d/mod.rs:36`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:55`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:65`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:76`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:89`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:114`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-116 Bounding sphere

The Hearth bounding sphere shall build from a center and radius or from a point cloud under an isometry, report radius, return its bounding box and closest point, and satisfy the bounding volume operations.

#### Scenario: Acceptance

- **GIVEN** the bounding sphere at (0, 0, 0) with radius 2
- **WHEN** closest_point for (5, 0, 0) and the bounding box are read
- **THEN** the results are (2, 0, 0) and the box from (-2, -2, -2) to (2, 2, 2)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the center as the closest point
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-116 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/bounded3d/mod.rs:506`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:515`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:528`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:550`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:556`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:568`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-117 Primitive bounds in 2D

The Hearth 2D primitives shall each return the tight axis-aligned box and a bounding circle under an isometry, as Bevy does for circle, arc, sector, segment, ellipse, annulus, rhombus, plane, line, polyline, triangles, rectangle, polygon, regular polygon and capsule.

#### Scenario: Acceptance

- **GIVEN** the rectangle of half size (1, 2) under a 90 degree rotation
- **WHEN** aabb_2d is computed
- **THEN** the box has half size (2, 1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the rotation for rectangles
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-117 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:456`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:472`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:625`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:773`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:788`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:804`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-118 Primitive bounds in 3D

The Hearth 3D primitives and 2D extrusions shall each return the tight axis-aligned box and a bounding sphere under an isometry, as Bevy does for sphere, planes, lines, segments, polylines, cuboid, cylinder, capsule, cone, frusta, torus, triangle and every extruded 2D primitive.

#### Scenario: Acceptance

- **GIVEN** the cylinder of radius 1 and height 2 at the identity
- **WHEN** aabb_3d is computed
- **THEN** the box spans (-1, -1, -1) to (1, 1, 1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the full height as the half height
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-118 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/bounded3d/extrusion.rs:193`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-119 Ray casts in 2D

The Hearth 2D ray cast shall store a ray, a maximum distance and the reciprocal direction, return the distance to the first hit with a box or circle, 0 for an origin inside, or none for a miss, and sweep a box or circle along the ray to return the collision distance.

#### Scenario: Acceptance

- **GIVEN** the ray from (0, 0) along x with maximum 10 and the circle at (5, 0) with radius 1
- **WHEN** circle_intersection_at is evaluated
- **THEN** the result is 4, and a circle at (5, 5) gives none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the exit distance instead of the entry distance
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-119 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/raycast2d.rs:14`, `crates/bevy_shape/src/bounding/raycast2d.rs:25`, `crates/bevy_shape/src/bounding/raycast2d.rs:30`, `crates/bevy_shape/src/bounding/raycast2d.rs:39`, `crates/bevy_shape/src/bounding/raycast2d.rs:44`, `crates/bevy_shape/src/bounding/raycast2d.rs:79`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-120 Ray casts in 3D

The Hearth 3D ray cast shall store a ray, a maximum distance and the reciprocal direction, return the distance to the first hit with a box or sphere, 0 for an origin inside, or none for a miss, and sweep a box or sphere along the ray to return the collision distance.

#### Scenario: Acceptance

- **GIVEN** the ray from (0, 0, 0) along z with maximum 10 and the box from (-1, -1, 4) to (1, 1, 6)
- **WHEN** aabb_intersection_at is evaluated
- **THEN** the result is 4, and with maximum 3 it is none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the maximum distance
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-120 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/raycast3d.rs:14`, `crates/bevy_shape/src/bounding/raycast3d.rs:29`, `crates/bevy_shape/src/bounding/raycast3d.rs:40`, `crates/bevy_shape/src/bounding/raycast3d.rs:45`, `crates/bevy_shape/src/bounding/raycast3d.rs:50`, `crates/bevy_shape/src/bounding/raycast3d.rs:76`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
