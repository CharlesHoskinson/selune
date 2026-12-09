# Hearth directions, compass, isometries and 2D rotations (bevy_math)

## ADDED Requirements

### Requirement: HFD-007 Compass quadrant indices and opposites

The Hearth compass quadrant shall number North, East, South and West as 0 to 3 clockwise, return none for any other index, map each quadrant to its opposite and to the matching unit direction, and treat a candidate point as in its direction exactly for a positive dot product of the vector from the origin with that direction.

#### Scenario: Acceptance

- **GIVEN** the quadrant indices 0 to 4 and the origin (0, 0)
- **WHEN** from_index, opposite and is_in_direction with points (0, 10) and (10, 0) are evaluated for North
- **THEN** indices 0 to 3 give North, East, South, West, index 4 gives none, North opposite is South, and only (0, 10) is in the North direction

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that numbers the quadrants counter-clockwise
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-007 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/compass.rs:32`, `crates/bevy_math/src/compass.rs:47`, `crates/bevy_math/src/compass.rs:60`, `crates/bevy_math/src/compass.rs:72`, `crates/bevy_math/src/compass.rs:109`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-008 Compass octant indices and opposites

The Hearth compass octant shall number North, NorthEast, East, SouthEast, South, SouthWest, West and NorthWest as 0 to 7 clockwise, return none for any other index, map each octant to its opposite and to the matching unit direction, and apply the same positive dot product direction test as the quadrant.

#### Scenario: Acceptance

- **GIVEN** the octant indices 0 to 8
- **WHEN** from_index, to_index and opposite are evaluated
- **THEN** indices round-trip for 0 to 7, index 8 gives none, and NorthEast opposite is SouthWest

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that maps NorthEast opposite to NorthWest
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-008 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/compass.rs:139`, `crates/bevy_math/src/compass.rs:162`, `crates/bevy_math/src/compass.rs:179`, `crates/bevy_math/src/compass.rs:195`, `crates/bevy_math/src/compass.rs:236`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-009 Direction to compass conversion

When a 2D direction is converted to a compass quadrant or octant, the Hearth compass shall pick the sector whose angular range in degrees contains the direction angle, with quadrant boundaries at minus 135, minus 45, 45 and 135 degrees and octant boundaries every 45 degrees offset by 22.5 degrees.

#### Scenario: Acceptance

- **GIVEN** directions at 0, 44, 46, 100 and 180 degrees
- **WHEN** each is converted to a quadrant and an octant
- **THEN** the quadrants are East, East, North, North and West, and the octants are East, NorthEast, NorthEast, North and West

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses a boundary of 40 degrees between East and North
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-009 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/compass.rs:326`, `crates/bevy_math/src/compass.rs:352`, `crates/bevy_math/src/compass.rs:370`, `crates/bevy_math/src/compass.rs:388`, `crates/bevy_math/src/compass.rs:406`, `crates/bevy_math/src/compass.rs:424`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-010 Direction construction and validation

The Hearth direction types shall return the normalized vector and, for the and-length constructors, its original length for a finite nonzero input vector, and return the matching invalid direction error for a vector whose length is zero, infinite or NaN.

#### Scenario: Acceptance

- **GIVEN** the 2D vectors (3, 4), (0, 0) and (inf, 0)
- **WHEN** Dir2 new_and_length is called for each
- **THEN** the first gives (0.6, 0.8) with length 5, the second the zero error and the third the infinite error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a direction of NaN for a zero vector
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-010 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/direction.rs:20`, `crates/bevy_math/src/direction.rs:34`, `crates/bevy_math/src/direction.rs:93`, `crates/bevy_math/src/direction.rs:149`, `crates/bevy_math/src/direction.rs:173`, `crates/bevy_math/src/direction.rs:186`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-011 Unchecked direction constructors

The Hearth direction types shall offer unchecked constructors that wrap the given vector without normalizing it, with a debug-build check that the vector is normalized, and accessors that return the wrapped vector unchanged.

#### Scenario: Acceptance

- **GIVEN** the normalized vector (0, 1, 0)
- **WHEN** Dir3 new_unchecked is called and as_vec3 is read
- **THEN** the vector (0, 1, 0) is returned unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that renormalizes the vector in new_unchecked
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-011 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/direction.rs:158`, `crates/bevy_math/src/direction.rs:195`, `crates/bevy_math/src/direction.rs:206`, `crates/bevy_math/src/direction.rs:573`, `crates/bevy_math/src/direction.rs:610`, `crates/bevy_math/src/direction.rs:615`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-012 Direction constants

The Hearth direction types shall provide the unit axis constants and their negations for each dimension, the AXES list, the 2D compass constants, CARDINALS, DIAGONALS and ALL_NEIGHBORS lists, and the 3D CARDINALS, ALL_VERTICES, ALL_EDGES and ALL_NEIGHBORS lists of unit vectors to the cube faces, vertices and edges.

#### Scenario: Acceptance

- **GIVEN** the constant lists
- **WHEN** Dir2 NORTH_EAST, the length of Dir3 ALL_NEIGHBORS and Dir3 ALL_VERTICES first entry are read
- **THEN** NORTH_EAST is (0.70710677, 0.70710677), ALL_NEIGHBORS has 26 unit entries and every vertex entry has length 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the diagonal constants unnormalized
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-012 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/direction.rs:97`, `crates/bevy_math/src/direction.rs:99`, `crates/bevy_math/src/direction.rs:101`, `crates/bevy_math/src/direction.rs:103`, `crates/bevy_math/src/direction.rs:105`, `crates/bevy_math/src/direction.rs:107`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-013 Direction interpolation and rotation

The Hearth direction types shall spherically interpolate between two directions by the shortest arc for a parameter s, return the rotation between two 2D directions and to and from the x and y axes, and return the counterclockwise perpendicular of a 2D direction.

#### Scenario: Acceptance

- **GIVEN** the 2D directions X and Y and the 3D directions X and Z
- **WHEN** slerp is evaluated at s 0.5 and perpendicular of X is read
- **THEN** the 2D result is (0.70710677, 0.70710677), the 3D result is (0.70710677, 0, 0.70710677) and the perpendicular of X is Y

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that interpolates linearly without renormalizing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-013 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/direction.rs:236`, `crates/bevy_math/src/direction.rs:243`, `crates/bevy_math/src/direction.rs:250`, `crates/bevy_math/src/direction.rs:256`, `crates/bevy_math/src/direction.rs:262`, `crates/bevy_math/src/direction.rs:269`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-014 Fast direction renormalization

When fast_renormalize is called on a direction that has drifted from unit length by repeated operations, the Hearth direction types shall return a direction whose length is within 1e-5 of 1 using the first order approximation of the inverse square root.

#### Scenario: Acceptance

- **GIVEN** a 2D direction rotated by a small angle 10 000 times without renormalization
- **WHEN** fast_renormalize is applied
- **THEN** the result has length within 1e-5 of 1 and keeps its angle

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the input unchanged
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-014 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/direction.rs:286`, `crates/bevy_math/src/direction.rs:681`, `crates/bevy_math/src/direction.rs:932`, `crates/bevy_math/src/direction.rs:1144`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-015 Isometry 2D composition

The Hearth 2D isometry shall compose a rotation and translation, provide the identity, inverse, inverse_mul, transform_point and inverse_transform_point operations, and satisfy that multiplying an isometry by its inverse gives the identity within float tolerance.

#### Scenario: Acceptance

- **GIVEN** the isometry with translation (2, 1) and rotation of 90 degrees
- **WHEN** transform_point is applied to (1, 0) and inverse is composed with it
- **THEN** the point becomes (2, 2) and the composition is the identity within 1e-6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies the translation before the rotation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-015 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/isometry.rs:97`, `crates/bevy_math/src/isometry.rs:106`, `crates/bevy_math/src/isometry.rs:113`, `crates/bevy_math/src/isometry.rs:122`, `crates/bevy_math/src/isometry.rs:131`, `crates/bevy_math/src/isometry.rs:140`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-016 Isometry 3D composition

The Hearth 3D isometry shall compose a quaternion rotation and translation, provide the identity, inverse, inverse_mul, transform_point and inverse_transform_point operations, and satisfy that inverse_transform_point undoes transform_point within float tolerance.

#### Scenario: Acceptance

- **GIVEN** the isometry with translation (1, 2, 3) and a 90 degree rotation about z
- **WHEN** transform_point and then inverse_transform_point are applied to (1, 0, 0)
- **THEN** the intermediate point is (1, 3, 3) and the final point is (1, 0, 0) within 1e-6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that inverts the rotation but not the translation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-016 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/isometry.rs:375`, `crates/bevy_math/src/isometry.rs:384`, `crates/bevy_math/src/isometry.rs:391`, `crates/bevy_math/src/isometry.rs:400`, `crates/bevy_math/src/isometry.rs:409`, `crates/bevy_math/src/isometry.rs:418`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-017 Rot2 construction and constants

The Hearth 2D rotation shall construct itself from radians, degrees, a turn fraction or a sine and cosine pair, read back as radians in the range minus pi to pi, degrees and turn fraction, and provide the IDENTITY, PI and FRAC_PI constants.

#### Scenario: Acceptance

- **GIVEN** the angle 270 degrees
- **WHEN** Rot2 degrees(270) is built and as_degrees and as_turn_fraction are read
- **THEN** as_degrees is -90 within 1e-4 and as_turn_fraction is -0.25

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns 270 from as_degrees
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-017 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/rotation2d.rs:52`, `crates/bevy_math/src/rotation2d.rs:78`, `crates/bevy_math/src/rotation2d.rs:82`, `crates/bevy_math/src/rotation2d.rs:89`, `crates/bevy_math/src/rotation2d.rs:93`, `crates/bevy_math/src/rotation2d.rs:100`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-018 Rot2 normalization and queries

The Hearth 2D rotation shall report its length, squared length and reciprocal length, normalize it or return none from try_normalize for a zero, infinite or NaN length, report finite, NaN, normalized and near-identity states, return the signed angle to another rotation and return the inverse rotation.

#### Scenario: Acceptance

- **GIVEN** the unnormalized rotation with sin 0 and cos 2, and the zero rotation
- **WHEN** length, normalize and try_normalize are called
- **THEN** the length is 2, the normalized rotation is the identity and try_normalize of the zero rotation is none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that treats a zero rotation as normalizable
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-018 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/rotation2d.rs:262`, `crates/bevy_math/src/rotation2d.rs:276`, `crates/bevy_math/src/rotation2d.rs:284`, `crates/bevy_math/src/rotation2d.rs:298`, `crates/bevy_math/src/rotation2d.rs:318`, `crates/bevy_math/src/rotation2d.rs:327`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-019 Rot2 interpolation

The Hearth 2D rotation shall interpolate with nlerp by normalized linear blend and with slerp at constant angular speed along the shortest arc for parameters between 0 and 1.

#### Scenario: Acceptance

- **GIVEN** the identity and the rotation of 90 degrees
- **WHEN** slerp at 0.5 and nlerp at 0.5 are evaluated
- **THEN** slerp gives 45 degrees within 1e-5 and nlerp gives 45 degrees within 1e-5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that takes the long arc in slerp
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-019 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/rotation2d.rs:424`, `crates/bevy_math/src/rotation2d.rs:462`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
