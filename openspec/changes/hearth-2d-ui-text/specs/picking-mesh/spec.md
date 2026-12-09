# Hearth mesh ray casting and mesh picking backend (bevy_picking mesh_picking)

## ADDED Requirements

### Requirement: HUI-433 Ray triangle intersection with culling

The Hearth mesh ray cast shall compute ray to triangle hits by the Moller Trumbore method, rejecting a triangle whose determinant is below the f32 epsilon under backface culling and a triangle whose absolute determinant is below the f32 epsilon under backface inclusion.

#### Scenario: Acceptance

- **GIVEN** a ray from the origin along X and the triangle 1, -1, 2 then 1, 2, -1 then 1, -1, -1
- **WHEN** it is cast with backfaces included, and the reversed triangle is cast with backfaces culled
- **THEN** the first hit has distance 1 within f32 epsilon and the culled cast returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports hits on back faces while culling
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-433 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:30`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:234`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:250`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:256`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:341`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:349`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-434 Nearest mesh hit and its attributes

The Hearth mesh ray cast shall return the nearest triangle hit at a nonnegative distance over indexed or non-indexed triangle lists, with the world point, world distance, triangle index, world triangle, barycentric coordinates, a normal interpolated from complete vertex normals or else the face normal, and a UV interpolated from the UV coordinates of the three hit vertices or no UV for a UV list that lacks any of them.

Deviation from Bevy v0.20.1: Bevy indexes the UV list directly at `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:203` and `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:209`, so a UV list shorter than the hit vertices panics, while positions and normals use checked lookups at `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:170` and `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:176`; Hearth returns the hit without a UV and keeps running (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** positions 1, -1, 2 then 1, 2, -1 then 1, -1, -1 with identity transform and backface culling
- **WHEN** a ray from the origin along X is cast with no indices, with indices 0, 1, 2, with vertex normals -1, 0, 0, with an empty vertex normal list, and with a UV list of one entry
- **THEN** all five casts return a hit with triangle index 0 and distance 1, and the cast with one UV entry returns no UV

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that terminates on a UV list shorter than the hit vertices, as Bevy does
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-434 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:11`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:81`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:157`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:191`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:218`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:357`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:379`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:401`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:424`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:447`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:469`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-435 Malformed index lists yield no hit

If an index list length is not a multiple of 3 or an index is outside the position list, then the Hearth mesh ray cast shall not report a hit for that mesh or for the triangle holding the bad index respectively.

#### Scenario: Acceptance

- **GIVEN** the three test positions and a ray from the origin along X
- **WHEN** it is cast with indices 0 and with indices 0, 1, 3
- **THEN** both casts return none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reads past the end of the position list
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-435 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:103`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:119`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:491`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:513`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-436 Ray box entry distance

The Hearth mesh ray cast shall test a ray against a model space axis aligned box under a model to world transform and return the entry distance clamped to at least 0, or none for a ray that misses the box.

#### Scenario: Acceptance

- **GIVEN** a box from -1, -1, -1 to 1, 1, 1 under identity
- **WHEN** rays along X from -5, 0, 0, from 0, 0, 0 and from -5, 3, 0 are tested
- **THEN** the results are 4, 0 and none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a negative distance for a ray starting inside the box
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-436 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:289`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:318`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:321`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-437 Mesh ray cast filtering and early exit

The Hearth mesh ray cast shall consider only entities that hold a 3D mesh, 2D mesh or simplified mesh together with a bounding box, a global transform and visibility components, pass the visibility mode and the filter, and have a bounding box the ray hits, return their hits sorted by ascending distance, and drop every hit farther than the nearest hit on an entity that passes the early exit test, with defaults of visible in view, accept all and always exit.

#### Scenario: Acceptance

- **GIVEN** three visible meshes along a ray at distances 1, 2 and 3
- **WHEN** the ray is cast with the default settings, then with never early exit
- **THEN** the default cast returns only the hit at distance 1 and the never early exit cast returns distances 1, 2 and 3 in order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns hits behind a blocking hit
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-437 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/mesh_picking/ray_cast/mod.rs:117`, `crates/bevy_picking/src/mesh_picking/ray_cast/mod.rs:82`, `crates/bevy_picking/src/mesh_picking/ray_cast/mod.rs:214`, `crates/bevy_picking/src/mesh_picking/ray_cast/mod.rs:232`, `crates/bevy_picking/src/mesh_picking/ray_cast/mod.rs:260`, `crates/bevy_picking/src/mesh_picking/ray_cast/mod.rs:278`, `crates/bevy_picking/src/mesh_picking/ray_cast/mod.rs:300`, `crates/bevy_picking/src/mesh_picking/ray_cast/mod.rs:312`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-438 Mesh source and backface selection

The Hearth mesh ray cast shall cast against the simplified mesh of an entity that holds one and otherwise its 3D or 2D mesh, include backfaces for 2D meshes and for entities with the ray cast backfaces marker, cull backfaces of other meshes, and report no hit for meshes that are not triangle lists.

#### Scenario: Acceptance

- **GIVEN** a 3D mesh whose only triangle faces away from the ray, the same with the backfaces marker, and a 2D mesh with the same triangle
- **WHEN** the ray is cast
- **THEN** only the marked 3D mesh and the 2D mesh report hits

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that culls backfaces of 2D meshes
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-438 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/mesh_picking/ray_cast/mod.rs:97`, `crates/bevy_picking/src/mesh_picking/ray_cast/mod.rs:108`, `crates/bevy_picking/src/mesh_picking/ray_cast/mod.rs:115`, `crates/bevy_picking/src/mesh_picking/ray_cast/mod.rs:175`, `crates/bevy_picking/src/mesh_picking/ray_cast/mod.rs:270`, `crates/bevy_picking/src/mesh_picking/ray_cast/mod.rs:288`, `crates/bevy_picking/src/mesh_picking/ray_cast/intersections.rs:46`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-439 Mesh picking backend hits

When the mesh picking backend runs, the Hearth mesh ray cast shall write for each ray map entry with nonempty hits one pointer hits message with order equal to the camera order and depth equal to hit distance, skip unmarked cameras and targets under the require markers setting, skip targets with no shared render layer or not hoverable, and block only at targets whose pickable blocks lower.

#### Scenario: Acceptance

- **GIVEN** default mesh picking settings, a camera with order 2, and meshes A at distance 1 with no pickable and B at distance 2 on render layer 1 only
- **WHEN** the backend runs for one mouse ray
- **THEN** settings read require markers false and visible in view, and one message holds only A with depth 1 and order 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips cameras without the marker while markers are not required
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-439 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/mesh_picking/mod.rs:35`, `crates/bevy_picking/src/mesh_picking/mod.rs:40`, `crates/bevy_picking/src/mesh_picking/mod.rs:56`, `crates/bevy_picking/src/mesh_picking/mod.rs:67`, `crates/bevy_picking/src/mesh_picking/mod.rs:77`, `crates/bevy_picking/src/mesh_picking/mod.rs:99`, `crates/bevy_picking/src/mesh_picking/mod.rs:111`, `crates/bevy_picking/src/mesh_picking/mod.rs:130`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
