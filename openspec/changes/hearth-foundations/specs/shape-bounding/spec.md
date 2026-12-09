# Hearth bounding volumes and ray casts (bevy_shape)

## ADDED Requirements

### Requirement: HFD-111 Bounding volume operations

The Hearth bounding volumes shall report center, half size and visible area (the area of a 2D box or half the surface area of a 3D box, inverted extents counting as zero, pi r squared for a circle and 2 pi r squared for a sphere), test inclusive containment, merge into the smallest enclosing volume of the same kind, grow, shrink and scale around the center (debug-asserting valid sizes), translate, and rotate around the origin, a rotated box becoming the box bounding the rotated box and a circle or sphere only moving its center, and transform by rotating then translating.

#### Scenario: Acceptance

- **GIVEN** the 2D box from (-1, -1) to (1, 1)
- **WHEN** it is rotated by 45 degrees and merged with the box from (0, 0) to (3, 3)
- **THEN** the rotated box has half size 1.4142135 and the merged box spans (-1.4142135, -1.4142135) to (3, 3)

#### Scenario: Rotation about the origin

- **GIVEN** the 2D box from (1, -0.5) to (3, 0.5) and the 3D box from (-1, -1, -1) to (1, 1, 1)
- **WHEN** the 2D box is rotated by 90 degrees and visible_area of the 3D box is read
- **THEN** the rotated box has center (0, 2) and half size (0.5, 1) within 1e-6, and the visible area is 12

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that rotates the corners without recomputing the bounds
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-111 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/mod.rs:13`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:126`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:132`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:140`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:148`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:159`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:170`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:215`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:242`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:559`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:564`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:570`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:614`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:155`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:268`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:601`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:666`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-112 Volume intersection tests

The Hearth bounding volumes shall report intersection between two boxes, two circles or two spheres, and a box with a circle or sphere in either order, counting touching boundaries as intersecting.

#### Scenario: Acceptance

- **GIVEN** the boxes from (0, 0) to (1, 1) and from (1, 1) to (2, 2) and the circle at (3, 3) with radius 0.5
- **WHEN** the intersection tests are evaluated
- **THEN** the two boxes intersect and the box and the circle do not

#### Scenario: Spheres

- **GIVEN** the sphere at (0, 0, 0) with radius 1
- **WHEN** it is tested against the spheres of radius 1 at (1.1, 1.1, 1.1) and at (1.2, 1.2, 1.2)
- **THEN** the first intersects and the second does not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that treats touching boxes as separate
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-112 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/mod.rs:104`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:251`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:260`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:622`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:631`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:277`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:284`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:674`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:683`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-113 Axis aligned box 2D

The Hearth 2D axis-aligned box shall build from a center and half size (debug-asserting a non-negative half size) or from a non-empty point cloud by rotating the points, taking their component-wise min and max and adding the isometry translation, return its bounding circle at its center with half the diagonal as radius and the closest point by clamping to the box, and satisfy the bounding volume operations.

#### Scenario: Acceptance

- **GIVEN** the points (1, 1), (-2, 0) and (0, 3)
- **WHEN** from_point_cloud with the identity is built and closest_point for (5, 5) is read
- **THEN** the box spans (-2, 0) to (1, 3) and the closest point is (1, 3)

#### Scenario: Isometry

- **GIVEN** the points (1, 0) and (0, 2) and the isometry with rotation 90 degrees and translation (10, 0)
- **WHEN** from_point_cloud is built
- **THEN** the box spans (8, 0) to (10, 1) within 1e-6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the box center as the closest point
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-113 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/bounded2d/mod.rs:27`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:57`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:72`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:94`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:104`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:110`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-114 Bounding circle

The Hearth bounding circle shall build from a center and radius (debug-asserting a non-negative radius) or from a non-empty point cloud as the circle centered on the mean of the points with the distance to the farthest point as radius and the center moved by the isometry, report radius, return its bounding box and the closest point (inside points unchanged), and satisfy the bounding volume operations.

#### Scenario: Acceptance

- **GIVEN** the points (1, 0) and (-1, 0)
- **WHEN** from_point_cloud with the identity is built
- **THEN** the circle has center (0, 0) and radius 1

#### Scenario: Mean center

- **GIVEN** the points (0, 0), (0, 0) and (3, 0)
- **WHEN** from_point_cloud with the identity is built
- **THEN** the circle has center (1, 0) and radius 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the first point as the center
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-114 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/bounded2d/mod.rs:16`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:488`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:501`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:520`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:526`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:538`, `crates/bevy_shape/src/bounding/bounded2d/mod.rs:543`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-115 Axis aligned box 3D

The Hearth 3D axis-aligned box shall build from a center and half size, from a min and max corner (with debug-only assertions on a negative half size or inverted corners) or from a non-empty point cloud by rotating the points, taking their component-wise min and max and adding the isometry translation, return its bounding sphere at its center with half the diagonal as radius and the closest point by clamping to the box, and satisfy the bounding volume operations.

#### Scenario: Acceptance

- **GIVEN** the corners (0, 0, 0) and (2, 2, 2)
- **WHEN** from_min_max is built and the bounding sphere is read
- **THEN** the sphere has center (1, 1, 1) and radius 1.7320508

#### Scenario: Closest point

- **GIVEN** the box from (-1, -1, -1) to (1, 1, 1)
- **WHEN** closest_point for (10, 0, 0), (-10, -10, -10) and (0.25, 0.1, 0.3) is read
- **THEN** the results are (1, 0, 0), (-1, -1, -1) and (0.25, 0.1, 0.3)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the half size length as the diameter
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-115 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/bounded3d/mod.rs:36`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:65`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:76`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:89`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:114`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:124`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:139`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-116 Bounding sphere

The Hearth bounding sphere shall build from a center and radius (debug-asserting a non-negative radius) or from a non-empty point cloud as the sphere centered on the mean of the points with the distance to the farthest point as radius and the center moved by the isometry, report radius, return its bounding box, return as closest point a point inside or on the sphere unchanged and otherwise the center plus the radius times the normalized offset of the point from the center, and satisfy the bounding volume operations.

#### Scenario: Acceptance

- **GIVEN** the bounding sphere at (0, 0, 0) with radius 2
- **WHEN** closest_point for (5, 0, 0) and the bounding box are read
- **THEN** the results are (2, 0, 0) and the box from (-2, -2, -2) to (2, 2, 2)

#### Scenario: Off-center sphere

- **GIVEN** the bounding sphere at (1, 0, 0) with radius 1
- **WHEN** closest_point for (0, 3, 0) is read
- **THEN** the result is (0.6837722, 0.9486833, 0) within 1e-6, the point on the sphere surface toward (0, 3, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that divides the point itself, not its offset from the center, by the distance (the Bevy v0.20.1 behaviour)
- **WHEN** the off-center sphere scenario runs against it
- **THEN** the requirement check for HFD-116 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/bounded3d/mod.rs:23`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:515`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:528`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:550`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:556`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:568`, `crates/bevy_shape/src/bounding/bounded3d/mod.rs:585`.

Deviation from Bevy v0.20.1: for a point outside the sphere, closest_point divides the point itself instead of its offset from the center by the distance, so for an off-center sphere the result is not on the surface its doc comment promises; Hearth normalizes the offset (council ruling Q5a), citing `crates/bevy_shape/src/bounding/bounded3d/mod.rs:579`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-117 Primitive bounds in 2D

The Hearth 2D primitives shall each return an axis-aligned box and a bounding circle under an isometry as Bevy computes them for circle, arc, circular sector and segment, ellipse, annulus, rhombus, plane, line, segment, polyline, triangle, rectangle, polygon, convex polygon, regular polygon, capsule and ring, where an infinite plane or line uses a bounding circle of radius f32::MAX / 2 at the isometry translation and a half extent of zero on an axis that its rotated normal equals exactly in either sign (plane) or on which its rotated direction has an exactly zero component (line) and f32::MAX / 2 on the other axes, and where the polyline, polygon and convex polygon bounds exist only with the alloc feature.

#### Scenario: Acceptance

- **GIVEN** the rectangle of half size (1, 0.5) under a 45 degree rotation and translation (2, 1)
- **WHEN** aabb_2d and the bounding circle with translation only are computed
- **THEN** the box spans (2, 1) minus and plus (1.0606601, 1.0606601) and the circle has center (2, 1) and radius 1.118034

#### Scenario: Infinite plane

- **GIVEN** the 2D plane with normal (1, 0) under translation (2, 1)
- **WHEN** aabb_2d and the bounding circle are computed
- **THEN** the box spans (2, -f32::MAX / 2) to (2, f32::MAX / 2) and the circle has radius f32::MAX / 2

#### Scenario: Rotated plane uses an exact axis test

- **GIVEN** the 2D plane with normal (1, 0) under the rotation Rot2 degrees(90) and translation (2, 1)
- **WHEN** aabb_2d is computed
- **THEN** the rotated normal (cos, sin) of the f32 angle is not exactly (0, 1) since its cosine is about -4.371139e-8, and the box spans (-f32::MAX / 2, -f32::MAX / 2) to (f32::MAX / 2, f32::MAX / 2)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the rotation for rectangles
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-117 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:17`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:63`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:95`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:134`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:144`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:182`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:194`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:218`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:241`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:263`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:278`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:288`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:302`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:333`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:355`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:366`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:376`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:400`, `crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs:427`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-118 Primitive bounds in 3D

The Hearth 3D primitives and supported 2D extrusions shall each return an axis-aligned box and a bounding sphere under an isometry as Bevy computes them for sphere, infinite plane, line, segment, polyline, cuboid, cylinder, capsule, cone, conical frustum, torus, triangle and the extrusions of circle, ellipse, line, segment, polyline, triangle, rectangle, polygon, regular polygon, capsule and ring (the polyline and polygon variants only with the alloc feature), an infinite plane or line using the sphere radius f32::MAX / 2 and a half extent of zero (for an extruded line, the rotated half depth) on an axis that its rotated normal equals exactly in either sign (plane) or on which its rotated direction has an exactly zero component (line) and f32::MAX / 2 on the other axes, and the triangle bounding sphere center being rotated and then translated by the isometry.

#### Scenario: Acceptance

- **GIVEN** the cylinder of radius 1 and height 2 at the identity
- **WHEN** aabb_3d is computed
- **THEN** the box spans (-1, -1, -1) to (1, 1, 1)

#### Scenario: Extrusion and infinite plane

- **GIVEN** the extrusion of the circle of radius 0.5 by depth 2 and the infinite plane with normal (1, 0, 0), both under translation (2, 1, 0)
- **WHEN** aabb_3d and bounding_sphere are computed
- **THEN** the extrusion box has center (2, 1, 0) and half size (0.5, 0.5, 1) with sphere radius 1.118034, and the plane box spans (2, -f32::MAX / 2, -f32::MAX / 2) to (2, f32::MAX / 2, f32::MAX / 2)

#### Scenario: Rotated triangle

- **GIVEN** the obtuse triangle (0, 0, 0), (2, 0, 0), (1, 0.5, 0) under a rotation of 90 degrees about z
- **WHEN** bounding_sphere is computed
- **THEN** the sphere has center (0, 1, 0) within 1e-6 and radius 1, where Bevy v0.20.1 returns the unrotated center (1, 0, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the full height as the half height
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-118 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/bounded3d/primitive_impls.rs:14`, `crates/bevy_shape/src/bounding/bounded3d/primitive_impls.rs:26`, `crates/bevy_shape/src/bounding/bounded3d/primitive_impls.rs:51`, `crates/bevy_shape/src/bounding/bounded3d/primitive_impls.rs:73`, `crates/bevy_shape/src/bounding/bounded3d/primitive_impls.rs:86`, `crates/bevy_shape/src/bounding/bounded3d/primitive_impls.rs:96`, `crates/bevy_shape/src/bounding/bounded3d/primitive_impls.rs:119`, `crates/bevy_shape/src/bounding/bounded3d/primitive_impls.rs:145`, `crates/bevy_shape/src/bounding/bounded3d/primitive_impls.rs:170`, `crates/bevy_shape/src/bounding/bounded3d/primitive_impls.rs:211`, `crates/bevy_shape/src/bounding/bounded3d/primitive_impls.rs:297`, `crates/bevy_shape/src/bounding/bounded3d/primitive_impls.rs:320`, `crates/bevy_shape/src/bounding/bounded3d/extrusion.rs:176`, `crates/bevy_shape/src/bounding/bounded3d/extrusion.rs:193`, `crates/bevy_shape/src/bounding/bounded3d/extrusion.rs:195`, `crates/bevy_shape/src/bounding/bounded3d/extrusion.rs:230`.

Deviation from Bevy v0.20.1: Triangle3d bounding_sphere adds the isometry translation to the unrotated largest-side midpoint or circumcenter and ignores the rotation, contradicting the Bounded3d doc that the sphere is for the shape translated and rotated by the isometry; Hearth rotates the center before translating it (Bevy tests use only the identity), citing `crates/bevy_shape/src/bounding/bounded3d/primitive_impls.rs:352`, `crates/bevy_shape/src/bounding/bounded3d/primitive_impls.rs:358` and `crates/bevy_shape/src/bounding/bounded3d/mod.rs:39`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-119 Ray casts in 2D

The Hearth 2D ray cast shall store a ray, a maximum distance and the reciprocal direction, return the entry distance into a box or circle clamped to 0 for an origin inside, ignoring a NaN slab distance from a zero direction component so that a ray along a box edge hits, or none for a shape that is missed, behind the origin or entered beyond the maximum, and sweep a box or circle given relative to the ray origin by casting against the Minkowski sum to return the collision distance.

#### Scenario: Acceptance

- **GIVEN** the ray from (0, 0) along x with maximum 10 and the circle at (5, 0) with radius 1
- **WHEN** circle_intersection_at is evaluated
- **THEN** the result is 4, and a circle at (5, 5) gives none

#### Scenario: Sweep

- **GIVEN** the bounding circle cast of the circle at (0, 0) with radius 1 from (0, 0) along x with maximum 10
- **WHEN** circle_collision_at for the circle at (5, 0) with radius 1 is evaluated
- **THEN** the result is 3

#### Scenario: Ray along a box edge

- **GIVEN** the ray from (0, 0) along x with maximum 10 and the box from (2, 0) to (4, 1)
- **WHEN** aabb_intersection_at is evaluated
- **THEN** the result is 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the exit distance instead of the entry distance
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-119 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/raycast2d.rs:25`, `crates/bevy_shape/src/bounding/raycast2d.rs:30`, `crates/bevy_shape/src/bounding/raycast2d.rs:39`, `crates/bevy_shape/src/bounding/raycast2d.rs:44`, `crates/bevy_shape/src/bounding/raycast2d.rs:79`, `crates/bevy_shape/src/bounding/raycast2d.rs:123`, `crates/bevy_shape/src/bounding/raycast2d.rs:128`, `crates/bevy_shape/src/bounding/raycast2d.rs:136`, `crates/bevy_shape/src/bounding/raycast2d.rs:161`, `crates/bevy_shape/src/bounding/raycast2d.rs:166`, `crates/bevy_shape/src/bounding/raycast2d.rs:174`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-120 Ray casts in 3D

The Hearth 3D ray cast shall store a ray origin, direction, maximum distance and the reciprocal direction, return the entry distance into a box or sphere clamped to 0 for an origin inside, or none for a shape that is missed, behind the origin or entered beyond the maximum, and sweep a box or sphere given relative to the ray origin by casting against the Minkowski sum to return the collision distance.

#### Scenario: Acceptance

- **GIVEN** the ray from (0, 0, 0) along z with maximum 10 and the box from (-1, -1, 4) to (1, 1, 6)
- **WHEN** aabb_intersection_at is evaluated
- **THEN** the result is 4, and with maximum 3 it is none

#### Scenario: Sweep

- **GIVEN** the AABB cast of the box from (-1, -1, -1) to (1, 1, 1) from (0, 0, 0) along z with maximum 10
- **WHEN** aabb_collision_at for the box from (-1, -1, 4) to (1, 1, 6) is evaluated
- **THEN** the result is 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the maximum distance
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-120 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/bounding/raycast3d.rs:14`, `crates/bevy_shape/src/bounding/raycast3d.rs:29`, `crates/bevy_shape/src/bounding/raycast3d.rs:40`, `crates/bevy_shape/src/bounding/raycast3d.rs:45`, `crates/bevy_shape/src/bounding/raycast3d.rs:50`, `crates/bevy_shape/src/bounding/raycast3d.rs:76`, `crates/bevy_shape/src/bounding/raycast3d.rs:122`, `crates/bevy_shape/src/bounding/raycast3d.rs:135`, `crates/bevy_shape/src/bounding/raycast3d.rs:140`, `crates/bevy_shape/src/bounding/raycast3d.rs:167`, `crates/bevy_shape/src/bounding/raycast3d.rs:180`, `crates/bevy_shape/src/bounding/raycast3d.rs:185`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
