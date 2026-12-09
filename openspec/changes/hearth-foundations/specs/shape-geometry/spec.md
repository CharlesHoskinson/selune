# Hearth rays, half spaces, frusta and shape sampling (bevy_shape)

## ADDED Requirements

### Requirement: HFD-107 Rays and plane intersection

The Hearth 2D and 3D rays shall store an origin and a unit direction, return the origin plus the direction times a distance as the point at that distance, and return the distance and point where they meet a plane given by a point and a normal of either sign, returning none for an absolute normal dot direction or a computed distance of at most the f32 epsilon.

#### Scenario: Acceptance

- **GIVEN** the 3D ray from (0, 0, 0) toward (0, 0, 1) and the plane through (0, 0, 5) with normal (0, 0, 1)
- **WHEN** intersect_plane and plane_intersection_point are evaluated, and repeated for the ray toward (0, 0, -1)
- **THEN** the results are 5 and (0, 0, 5), and the reversed ray gives none for both

#### Scenario: Bevy reference values

- **GIVEN** the 2D ray from the origin along the y axis
- **WHEN** intersect_plane is evaluated for the plane through (0, 1) with normal (0, 1), (0, -1) and (1, 1), the plane through (0, -1) with normal (0, 1), and the plane through (1, 0) with normal (1, f32 epsilon)
- **THEN** the first three give 1, and the plane behind the origin and the nearly parallel plane give none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a negative distance for a plane behind the origin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-107 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/ray.rs:21`, `crates/bevy_shape/src/ray.rs:31`, `crates/bevy_shape/src/ray.rs:37`, `crates/bevy_shape/src/ray.rs:45`, `crates/bevy_shape/src/ray.rs:60`, `crates/bevy_shape/src/ray.rs:78`, `crates/bevy_shape/src/ray.rs:88`, `crates/bevy_shape/src/ray.rs:94`, `crates/bevy_shape/src/ray.rs:102`, `crates/bevy_shape/src/ray.rs:117`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-108 Half spaces

The Hearth half space shall store a normal and signed distance scaled together by the reciprocal length of the given normal (NaN normal components for a zero normal), contain the points p with normal dot p plus distance greater than 0, and compute the point where the bounding planes of three half spaces meet, returning none for an absolute determinant of their normals below the f32 epsilon.

#### Scenario: Acceptance

- **GIVEN** the half spaces x greater than -1, y greater than -2 and z greater than -3, given as normal and distance (1, 0, 0, 1), (0, 1, 0, 2) and (0, 0, 1, 3)
- **WHEN** intersection_point is evaluated
- **THEN** the result is (-1, -2, -3)

#### Scenario: Normalization and degenerate planes

- **GIVEN** the half space built from (0, 0, 2, 4), and the planes (0, 0, -1, 3), (0, 1, 0, -2) and (0, 1, 0, -3)
- **WHEN** normal, d and intersection_point are read
- **THEN** the normal is (0, 0, 1) and d is 2, and the intersection of the two parallel planes with the third is none, and the half space built from (0, 0, 0, infinity) has NaN normal components

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the negated point
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-108 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/half_space.rs:43`, `crates/bevy_shape/src/half_space.rs:53`, `crates/bevy_shape/src/half_space.rs:61`, `crates/bevy_shape/src/half_space.rs:68`, `crates/bevy_shape/src/half_space.rs:75`, `crates/bevy_shape/src/half_space.rs:81`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-109 View frustum from projection

The Hearth view frustum shall derive left, right, top, bottom and near half spaces from clip-from-world rows as row3 plus or minus row0, row3 plus or minus row1 and row3 plus row2, keep near at index 4 and far at index 5, take far from row2 or from a custom far distance along the view backward vector, and return its eight corners near then far from top left clockwise, none for three planes without a single meeting point, and NaN far corners for an inactive far plane.

#### Scenario: Acceptance

- **GIVEN** the identity clip-from-world matrix
- **WHEN** from_clip_from_world and corners are evaluated
- **THEN** half space 4 is (0, 0, 1, 1), half space 5 is (0, 0, 1, 0), and the corners are (-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 0), (1, -1, 0), (1, 1, 0) and (-1, 1, 0)

#### Scenario: Custom far plane

- **GIVEN** the identity matrix, view translation (0, 0, 0), view backward (0, 0, 1) and far distance 10
- **WHEN** from_clip_from_world_custom_far is evaluated
- **THEN** half space 5 is (0, 0, 1, 10) and half spaces 0 to 4 match from_clip_from_world

#### Scenario: Bevy reference values

- **GIVEN** the cuboid, pyramid, no far plane and invalid frusta of the Bevy view frustum tests
- **WHEN** corners is evaluated
- **THEN** the cuboid gives (-5, 0, 3), (4, 0, 3), (4, 0, -2), (-5, 0, -2), (-5, 6, 3), (4, 6, 3), (4, 6, -2) and (-5, 6, -2) within 2e-7, the pyramid gives four near corners at (0, -1, 0), the frustum whose far half space is built from (0, 0, 0, infinity) gives finite near corners and NaN far corners, and the frustum whose left and top half spaces coincide gives none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps the near and far plane indices
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-109 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/view_frustum.rs:26`, `crates/bevy_shape/src/view_frustum.rs:33`, `crates/bevy_shape/src/view_frustum.rs:35`, `crates/bevy_shape/src/view_frustum.rs:39`, `crates/bevy_shape/src/view_frustum.rs:43`, `crates/bevy_shape/src/view_frustum.rs:52`, `crates/bevy_shape/src/view_frustum.rs:73`, `crates/bevy_shape/src/view_frustum.rs:92`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-110 Shape sampling

Where random sampling is enabled, the Hearth shape sampler shall draw points uniformly from the interior or the boundary of the circle, circular sector, annulus, rhombus, rectangle, 2D capsule, sphere, cuboid, cylinder, 3D capsule, 2D and 3D triangles, tetrahedron and extrusion, provide interior and boundary distributions wrapping a shape, return the origin for the boundary of a zero size rectangle, cuboid or cylinder and for a zero size capsule, return the first vertex for the boundary of a zero area tetrahedron or of a triangle whose vertices coincide, sample an annulus with equal radii on its single circle and an extrusion of zero depth at depth 0 instead of aborting, and provide a mesh sampler that picks a triangle with probability proportional to its area and samples its interior, returning an error for triangle areas that cannot form a distribution, such as an empty list or zero total area.

#### Scenario: Acceptance

- **GIVEN** a seeded random source, the circle of radius 1 and the annulus with both radii 1
- **WHEN** one thousand interior and boundary samples are drawn and a mesh sampler is built from one triangle with three equal vertices
- **THEN** every interior sample has length at most 1, every boundary sample has length 1 within 1e-5, and the zero area mesh sampler returns an error, and every interior sample of the annulus has length 1 within 1e-5

#### Scenario: Uniform spread

- **GIVEN** a seeded random source, the circle of radius 8 and the circle of radius 1
- **WHEN** 5000 interior samples are counted in the eight 4 by 4 boxes of the Bevy circle interior test and 5000 boundary samples in the eight wedges of the Bevy circle boundary test
- **THEN** every box and every wedge receives a share within statistical tolerance of the others, as in the Bevy tests, without requiring the Bevy ChaCha8 hit counts

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that samples the circle interior with density higher at the center
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-110 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/sampling/mesh_sampling.rs:30`, `crates/bevy_shape/src/sampling/mesh_sampling.rs:36`, `crates/bevy_shape/src/sampling/mesh_sampling.rs:49`, `crates/bevy_shape/src/sampling/shape_sampling.rs:54`, `crates/bevy_shape/src/sampling/shape_sampling.rs:105`, `crates/bevy_shape/src/sampling/shape_sampling.rs:128`, `crates/bevy_shape/src/sampling/shape_sampling.rs:139`, `crates/bevy_shape/src/sampling/shape_sampling.rs:144`, `crates/bevy_shape/src/sampling/shape_sampling.rs:161`, `crates/bevy_shape/src/sampling/shape_sampling.rs:170`.

Deviation from Bevy v0.20.1: an annulus with equal radii and an extrusion of zero depth are sampled instead of panicking, because Bevy draws from the empty half-open ranges inner squared to outer squared and minus to plus half depth, which rand 0.10 random_range rejects with an assertion (src/rng.rs:164), and draws a NaN inner probability for zero radii, citing crates/bevy_shape/src/sampling/shape_sampling.rs:238, crates/bevy_shape/src/sampling/shape_sampling.rs:248 and crates/bevy_shape/src/sampling/shape_sampling.rs:610.

Bridge ops: none (host-free behaviour, native and wasm-gc).
