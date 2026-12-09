# Hearth rays, half spaces, frusta and shape sampling (bevy_shape)

## ADDED Requirements

### Requirement: HFD-107 Rays and plane intersection

The Hearth 2D and 3D rays shall store an origin and direction, return the point at a distance, and return the distance and point where they meet a plane, or none for a ray parallel to the plane or a plane behind the origin.

#### Scenario: Acceptance

- **GIVEN** the 3D ray from (0, 0, 0) toward (0, 0, 1) and the plane through (0, 0, 5) with normal (0, 0, 1)
- **WHEN** intersect_plane and plane_intersection_point are evaluated
- **THEN** the results are 5 and (0, 0, 5), and the reversed ray gives none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a negative distance for a plane behind the origin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-107 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/ray.rs:21`, `crates/bevy_shape/src/ray.rs:31`, `crates/bevy_shape/src/ray.rs:37`, `crates/bevy_shape/src/ray.rs:45`, `crates/bevy_shape/src/ray.rs:60`, `crates/bevy_shape/src/ray.rs:78`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-108 Half spaces

The Hearth half space shall store a unit normal and signed distance, contain the points p with normal dot p plus distance greater than 0, and compute the intersection point of three half space planes or none for planes that do not meet in one point.

#### Scenario: Acceptance

- **GIVEN** the half spaces x greater than -1, y greater than -2 and z greater than -3
- **WHEN** intersection_point is evaluated
- **THEN** the result is (-1, -2, -3)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the negated point
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-108 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/half_space.rs:43`, `crates/bevy_shape/src/half_space.rs:53`, `crates/bevy_shape/src/half_space.rs:61`, `crates/bevy_shape/src/half_space.rs:68`, `crates/bevy_shape/src/half_space.rs:75`, `crates/bevy_shape/src/half_space.rs:81`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-109 View frustum from projection

The Hearth view frustum shall derive six half spaces from a clip-from-world matrix with the near plane at index 4 and the far plane at index 5, optionally replace the far plane with a custom distance, and return its eight corners in near then far, top left clockwise order, or none for planes that do not meet or a NaN corner.

#### Scenario: Acceptance

- **GIVEN** the orthographic projection of the cube from -1 to 1
- **WHEN** from_clip_from_world and corners are evaluated
- **THEN** the eight corners are the cube corners in the stated order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps the near and far plane indices
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-109 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/view_frustum.rs:26`, `crates/bevy_shape/src/view_frustum.rs:33`, `crates/bevy_shape/src/view_frustum.rs:35`, `crates/bevy_shape/src/view_frustum.rs:43`, `crates/bevy_shape/src/view_frustum.rs:52`, `crates/bevy_shape/src/view_frustum.rs:73`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-110 Shape sampling

Where random sampling is enabled, the Hearth shape sampler shall draw points uniformly from the interior or the boundary of each supported 2D and 3D primitive centered on the origin, provide interior and boundary distributions, and return an error for a mesh sampler built from triangles with zero total area.

#### Scenario: Acceptance

- **GIVEN** a seeded random source and the unit circle
- **WHEN** one thousand interior and boundary samples are drawn
- **THEN** every interior sample has length at most 1, every boundary sample has length 1 within 1e-5, and the zero-area mesh sampler returns an error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that samples the circle interior with density higher at the center
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-110 fails

Source: Bevy v0.20.1 `crates/bevy_shape/src/sampling/mesh_sampling.rs:30`, `crates/bevy_shape/src/sampling/mesh_sampling.rs:49`, `crates/bevy_shape/src/sampling/shape_sampling.rs:54`, `crates/bevy_shape/src/sampling/shape_sampling.rs:139`, `crates/bevy_shape/src/sampling/shape_sampling.rs:144`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
