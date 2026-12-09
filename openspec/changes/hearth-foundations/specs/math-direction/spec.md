# Hearth directions, compass, isometries and 2D rotations (bevy_math)

## ADDED Requirements

### Requirement: HFD-007 Compass quadrant indices and opposites

The Hearth compass quadrant shall number North, East, South and West as 0 to 3 clockwise in from_index and to_index, return none from from_index for any other index, map each quadrant to its opposite (also through negation) and to the unit direction NORTH, EAST, SOUTH or WEST, and report a candidate point as in its direction exactly for a strictly positive dot product of the origin-to-candidate vector with that direction.

#### Scenario: Acceptance

- **GIVEN** the quadrant indices 0 to 4 and the origin (0, 0)
- **WHEN** from_index, opposite and is_in_direction with candidate points (0, 10) and (10, 0) are evaluated for North
- **THEN** indices 0 to 3 give North, East, South, West, index 4 gives none, North opposite is South, (0, 10) is in the North direction and (10, 0), whose dot product is 0, is not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that numbers the quadrants counter-clockwise
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-007 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/compass.rs:32`, `crates/bevy_math/src/compass.rs:47`, `crates/bevy_math/src/compass.rs:60`, `crates/bevy_math/src/compass.rs:72`, `crates/bevy_math/src/compass.rs:109`, `crates/bevy_math/src/compass.rs:244`, `crates/bevy_math/src/compass.rs:305`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-008 Compass octant indices and opposites

The Hearth compass octant shall number North, NorthEast, East, SouthEast, South, SouthWest, West and NorthWest as 0 to 7 clockwise in from_index and to_index, return none from from_index for any other index, map each octant to its opposite (also through negation) and to the matching unit direction, and report a candidate point as in its direction exactly for a strictly positive dot product of the origin-to-candidate vector with that direction.

#### Scenario: Acceptance

- **GIVEN** the octant indices 0 to 8
- **WHEN** from_index, to_index and opposite are evaluated and NorthEast is converted to a direction
- **THEN** indices round-trip for 0 to 7, index 8 gives none, NorthEast opposite is SouthWest and NorthEast maps to (0.70710677, 0.70710677)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that maps NorthEast opposite to NorthWest
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-008 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/compass.rs:139`, `crates/bevy_math/src/compass.rs:162`, `crates/bevy_math/src/compass.rs:179`, `crates/bevy_math/src/compass.rs:195`, `crates/bevy_math/src/compass.rs:236`, `crates/bevy_math/src/compass.rs:271`, `crates/bevy_math/src/compass.rs:313`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-009 Direction to compass conversion

When a 2D direction is converted to a compass quadrant or octant, the Hearth compass shall return the first sector in Bevy match order whose closed degree range contains the direction angle (quadrants South -135 to -45, East -45 to 45, North 45 to 135, West 135 to 180 or -180 to -135; octants 45 degree sectors centred on South, SouthEast, East, NorthEast, North, NorthWest, West, SouthWest), so a boundary angle goes to the earlier sector, return West for a NaN angle such as that of Dir2 from_angle of NaN, and keep indices and double opposites round-tripping.

#### Scenario: Acceptance

- **GIVEN** directions at 0, 44, 46, 100 and 180 degrees
- **WHEN** each is converted to a quadrant and an octant
- **THEN** the quadrants are East, East, North, North and West, and the octants are East, NorthEast, NorthEast, North and West

#### Scenario: Index round trip

- **GIVEN** every quadrant index 0 to 3 and every octant index 0 to 7
- **WHEN** from_index, to_index and opposite twice are applied
- **THEN** each index round-trips, the double opposite equals the original, and quadrant index 4 and octant index 8 give none

#### Scenario: NaN angle

- **GIVEN** the direction Dir2 from_angle of NaN
- **WHEN** it is converted to a compass quadrant and a compass octant
- **THEN** both conversions return West without panicking

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses a boundary of 40 degrees between East and North
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-009 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/compass.rs:257`, `crates/bevy_math/src/compass.rs:288`, `crates/bevy_math/src/compass.rs:326`, `crates/bevy_math/src/compass.rs:424`, `crates/bevy_math/src/compass.rs:431`, `crates/bevy_math/src/compass.rs:439`, `crates/bevy_math/src/compass.rs:452`, `crates/bevy_math/src/compass.rs:632`.

Deviation from Bevy v0.20.1: a NaN direction angle returns West instead of reaching unreachable!() and panicking, because Dir2 from_angle builds a NaN direction without validation, which keeps the earlier else West wording, citing `crates/bevy_math/src/compass.rs:265`, `crates/bevy_math/src/compass.rs:300`, `crates/bevy_math/src/direction.rs:201`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-010 Direction construction and validation

When a direction is built from a vector or its components, the Hearth direction types shall return the vector divided by its computed length (plus that length from the and-length constructors) for a finite positive length, and otherwise the error NaN for a NaN length, Infinite for any other non-finite length including an overflowed one and Zero for the rest, with Dir2 from_angle building (cos, sin) of the angle unvalidated.

#### Scenario: Acceptance

- **GIVEN** the 2D vectors (3, 4), (0, 0), (inf, 0), (NaN, 0) and (1e30, 1e30)
- **WHEN** Dir2 new_and_length is called for each
- **THEN** the first gives (0.6, 0.8) with length 5, the second the Zero error, the third the Infinite error, the fourth the NaN error and the fifth, whose squared length overflows, the Infinite error

#### Scenario: Scaled axis

- **GIVEN** the 3D vector (12.5, 0, 0)
- **WHEN** Dir3 new and Dir3 new_and_length are called
- **THEN** new gives Dir3 X and new_and_length gives Dir3 X with length 12.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a direction of NaN for a zero vector
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-010 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/direction.rs:34`, `crates/bevy_math/src/direction.rs:149`, `crates/bevy_math/src/direction.rs:173`, `crates/bevy_math/src/direction.rs:186`, `crates/bevy_math/src/direction.rs:201`, `crates/bevy_math/src/direction.rs:564`, `crates/bevy_math/src/direction.rs:588`, `crates/bevy_math/src/direction.rs:858`, `crates/bevy_math/src/direction.rs:1110`, `crates/bevy_math/src/direction.rs:1123`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-011 Unchecked direction constructors

The Hearth direction types shall offer unchecked constructors that wrap the given vector without normalizing it, with a debug-only check that panics for a squared length more than 2e-2 from 1 or NaN and, where standard output is available (the std feature, on by default in Bevy), warns on stderr for one more than 2e-4 from 1, and accessors that return the wrapped vector unchanged.

#### Scenario: Acceptance

- **GIVEN** the normalized vector (0, 1, 0)
- **WHEN** Dir3 new_unchecked is called and as_vec3 is read
- **THEN** the vector (0, 1, 0) is returned unchanged

#### Scenario: Debug check

- **GIVEN** a debug build and the vector (2, 0)
- **WHEN** Dir2 new_unchecked is called
- **THEN** it panics, while in a release build it returns a direction wrapping (2, 0) unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that renormalizes the vector in new_unchecked
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-011 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/direction.rs:55`, `crates/bevy_math/src/direction.rs:158`, `crates/bevy_math/src/direction.rs:195`, `crates/bevy_math/src/direction.rs:206`, `crates/bevy_math/src/direction.rs:573`, `crates/bevy_math/src/direction.rs:610`, `crates/bevy_math/src/direction.rs:615`, `crates/bevy_math/src/direction.rs:843`, `crates/bevy_math/src/direction.rs:885`, `crates/bevy_math/src/direction.rs:1096`, `crates/bevy_math/src/direction.rs:1137`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-012 Direction constants

The Hearth direction types shall provide the unit axis constants and their negations for Dir2, Dir3, Dir3A and Dir4 with their AXES lists, the Dir2 compass constants with NORTH_EAST and the other diagonals at components plus or minus 1 over sqrt 2, Dir2 CARDINALS (X, NEG_X, Y, NEG_Y), DIAGONALS (4) and ALL_NEIGHBORS (8), and Dir3 CARDINALS (6), ALL_VERTICES (8, components plus or minus 1 over sqrt 3), ALL_EDGES (12) and ALL_NEIGHBORS (26: cardinals, then edges, then vertices).

#### Scenario: Acceptance

- **GIVEN** the constant lists
- **WHEN** Dir2 NORTH_EAST, Dir2 CARDINALS and the Dir3 ALL_NEIGHBORS, ALL_EDGES and ALL_VERTICES lists are read
- **THEN** NORTH_EAST is (0.70710677, 0.70710677), CARDINALS is X, NEG_X, Y, NEG_Y, the Dir3 lists have 26, 12 and 8 entries and every entry has length within 1e-6 of 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the diagonal constants unnormalized
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-012 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/direction.rs:97`, `crates/bevy_math/src/direction.rs:107`, `crates/bevy_math/src/direction.rs:118`, `crates/bevy_math/src/direction.rs:127`, `crates/bevy_math/src/direction.rs:134`, `crates/bevy_math/src/direction.rs:427`, `crates/bevy_math/src/direction.rs:441`, `crates/bevy_math/src/direction.rs:484`, `crates/bevy_math/src/direction.rs:499`, `crates/bevy_math/src/direction.rs:828`, `crates/bevy_math/src/direction.rs:1081`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-013 Direction interpolation and rotation

The Hearth direction types shall slerp a Dir2 by rotating it by s times its signed angle to the target and a Dir3 or Dir3A by the identity-to-shortest-arc quaternion slerped by s, without clamping s, return the Rot2 between two 2D directions and to and from the x and y axes, and return the counterclockwise perpendicular (minus y, x) of a 2D direction.

#### Scenario: Acceptance

- **GIVEN** the 2D directions X and Y and the 3D directions X and Z
- **WHEN** slerp is evaluated at s 0.5 and perpendicular of X is read
- **THEN** the 2D result is (0.70710677, 0.70710677), the 3D result is (0.70710677, 0, 0.70710677) and the perpendicular of X is Y

#### Scenario: Rotations

- **GIVEN** the 2D directions EAST, NORTH, NORTH_EAST, SOUTH and NORTH_WEST
- **WHEN** EAST rotation_to NORTH_EAST, NORTH rotation_from NORTH_EAST, SOUTH rotation_to_x, SOUTH rotation_to_y and NORTH_WEST rotation_from_x are read
- **THEN** they equal Rot2 FRAC_PI_4, FRAC_PI_4, FRAC_PI_2, PI and degrees 135 within float tolerance

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that interpolates linearly without renormalizing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-013 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/direction.rs:236`, `crates/bevy_math/src/direction.rs:243`, `crates/bevy_math/src/direction.rs:250`, `crates/bevy_math/src/direction.rs:256`, `crates/bevy_math/src/direction.rs:262`, `crates/bevy_math/src/direction.rs:269`, `crates/bevy_math/src/direction.rs:278`, `crates/bevy_math/src/direction.rs:294`, `crates/bevy_math/src/direction.rs:649`, `crates/bevy_math/src/direction.rs:919`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-014 Fast direction renormalization

When fast_renormalize is called, the Hearth direction types shall scale the direction by 0.5 times (3 minus its squared length), the first order approximation of the inverse square root, without validating the result, so a unit direction comes back unchanged within 1e-6 and a slightly denormalized one comes back closer to unit length.

#### Scenario: Acceptance

- **GIVEN** Dir2 X and a Rot2 whose sine and cosine of 1 radian are both scaled by 1 plus 1e-5
- **WHEN** the rotation is applied 50 times to one copy alone and to a second copy followed each time by fast_renormalize
- **THEN** the first copy is not normalized (squared length off by more than 2e-4), the second copy is normalized, and fast_renormalize of Dir2 X equals Dir2 X within 1e-6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the input unchanged
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-014 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/direction.rs:286`, `crates/bevy_math/src/direction.rs:681`, `crates/bevy_math/src/direction.rs:932`, `crates/bevy_math/src/direction.rs:1144`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-015 Isometry 2D composition

The Hearth 2D isometry shall hold a Rot2 and a translation, compose left times right as the product of the rotations with translation the left rotation applied to the right translation plus the left translation, map a point p to rotation times p plus translation and back by the inverse rotation times p minus translation, and provide IDENTITY, inverse and inverse_mul (inverse of self times rhs).

#### Scenario: Acceptance

- **GIVEN** the isometry with translation (2, 1) and rotation of 90 degrees
- **WHEN** transform_point is applied to (1, 0) and the isometry is composed with its inverse
- **THEN** the point becomes (2, 2) and the composition is the identity within 1e-6

#### Scenario: Composition

- **GIVEN** the isometries with translation (1, 0) and (0, 1), each rotated by 90 degrees
- **WHEN** the first is multiplied by the second
- **THEN** the result has translation (0, 0) and rotation PI within 1e-6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies the translation before the rotation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-015 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/isometry.rs:106`, `crates/bevy_math/src/isometry.rs:113`, `crates/bevy_math/src/isometry.rs:149`, `crates/bevy_math/src/isometry.rs:162`, `crates/bevy_math/src/isometry.rs:170`, `crates/bevy_math/src/isometry.rs:180`, `crates/bevy_math/src/isometry.rs:213`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-016 Isometry 3D composition

The Hearth 3D isometry shall hold a quaternion rotation and a translation, compose left times right as the product of the rotations with translation the left rotation applied to the right translation plus the left translation, map a point p to rotation times p plus translation and back by the inverse rotation times p minus translation, and provide IDENTITY, inverse and inverse_mul (inverse of self times rhs).

#### Scenario: Acceptance

- **GIVEN** the isometry with translation (1, 2, 3) and a 90 degree rotation about z
- **WHEN** transform_point and then inverse_transform_point are applied to (1, 0, 0)
- **THEN** the intermediate point is (1, 3, 3) and the final point is (1, 0, 0) within 1e-6

#### Scenario: Composition

- **GIVEN** the isometry with translation (1, 0, 0) and a 90 degree rotation about x, and the isometry with translation (0, 1, 0) and no rotation
- **WHEN** the first is multiplied by the second
- **THEN** the result has translation (1, 0, 1) and the 90 degree rotation about x within 1e-6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that inverts the rotation but not the translation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-016 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/isometry.rs:384`, `crates/bevy_math/src/isometry.rs:391`, `crates/bevy_math/src/isometry.rs:427`, `crates/bevy_math/src/isometry.rs:440`, `crates/bevy_math/src/isometry.rs:448`, `crates/bevy_math/src/isometry.rs:458`, `crates/bevy_math/src/isometry.rs:508`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-017 Rot2 construction and constants

The Hearth 2D rotation shall store a cosine and sine, build itself from radians, degrees or a turn fraction via sin and cos or from a sine and cosine pair with a debug-only panic for a pair whose squared length is more than 2e-4 from 1 or NaN (so radians of a NaN or infinite angle also panics in debug builds), read back radians as atan2 of sine and cosine in -pi to pi plus degrees and turn fraction, compose by complex multiplication, rotate vectors, convert to the matrix with columns (cos, sin) and (-sin, cos), and provide IDENTITY, PI and FRAC_PI_2, 3, 4, 6 and 8.

#### Scenario: Acceptance

- **GIVEN** the angle 270 degrees
- **WHEN** Rot2 degrees(270) is built and as_degrees and as_turn_fraction are read
- **THEN** as_degrees is -90 within 1e-4 and as_turn_fraction is -0.25 within 1e-6

#### Scenario: Composition

- **GIVEN** the rotations of 90 and 180 degrees
- **WHEN** they are multiplied and the 90 degree rotation is applied to Vec2 X and converted to a matrix
- **THEN** the product reads -90 degrees within 1e-4, the rotated vector is (0, 1) and the matrix columns are (0, 1) and (-1, 0) within 1e-6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns 270 from as_degrees
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-017 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/rotation2d.rs:78`, `crates/bevy_math/src/rotation2d.rs:147`, `crates/bevy_math/src/rotation2d.rs:179`, `crates/bevy_math/src/rotation2d.rs:210`, `crates/bevy_math/src/rotation2d.rs:222`, `crates/bevy_math/src/rotation2d.rs:233`, `crates/bevy_math/src/rotation2d.rs:239`, `crates/bevy_math/src/rotation2d.rs:245`, `crates/bevy_math/src/rotation2d.rs:476`, `crates/bevy_math/src/rotation2d.rs:484`, `crates/bevy_math/src/rotation2d.rs:502`.

Known Bevy quirk: from_sin_cos documents a panic for sin times sin plus cos times cos other than exactly 1.0 under the glam_assert feature, but the code debug-asserts is_normalized (squared length within 2e-4 of 1) in every debug build; an exact float equality cannot serve as the contract and no Bevy test pins either reading, so Hearth copies the code, `crates/bevy_math/src/rotation2d.rs:220`, `crates/bevy_math/src/rotation2d.rs:224`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-018 Rot2 normalization and queries

The Hearth 2D rotation shall report length, squared length and reciprocal length, normalize by scaling with the reciprocal (panicking in debug builds through the from_sin_cos check for a zero, NaN or infinite length), return none from try_normalize for a reciprocal that is not finite and positive or for a rescaled pair that is not normalized (as for a subnormal squared length), fast_renormalize by scaling with 0.5 times (3 minus squared length), report finite and NaN states, normalized for squared length within 2e-4 of 1, near identity for positive cos with absolute sin below 0.000049692047, angle_to as radians of other times inverse, and inverse by negating sin.

#### Scenario: Acceptance

- **GIVEN** the rotation with sin 10 and cos 5 set through its fields, and the field-built rotations (0, 0), (NaN, 5) and (inf, 5)
- **WHEN** length_squared, length, normalize and try_normalize are called
- **THEN** the squared length is 125, the length is 11.18034 within 1e-5, normalize gives sin 0.89442724 and cos 0.44721362 within 1e-6 and is normalized, and try_normalize gives some for (10, 5) and none for the other three

#### Scenario: Near identity

- **GIVEN** Rot2 radians of 0.1, -0.1, 0.00001, -0.00001 and 0
- **WHEN** is_near_identity is read
- **THEN** it is false for 0.1 and -0.1 and true for the others

#### Scenario: Near-zero rotation

- **GIVEN** the rotation with sin 1e-22 and cos 0 set through its fields
- **WHEN** try_normalize is called
- **THEN** it returns none, without panicking

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that treats a zero rotation as normalizable
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-018 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/rotation2d.rs:262`, `crates/bevy_math/src/rotation2d.rs:276`, `crates/bevy_math/src/rotation2d.rs:284`, `crates/bevy_math/src/rotation2d.rs:298`, `crates/bevy_math/src/rotation2d.rs:318`, `crates/bevy_math/src/rotation2d.rs:327`, `crates/bevy_math/src/rotation2d.rs:339`, `crates/bevy_math/src/rotation2d.rs:345`, `crates/bevy_math/src/rotation2d.rs:353`, `crates/bevy_math/src/rotation2d.rs:362`, `crates/bevy_math/src/rotation2d.rs:370`, `crates/bevy_math/src/rotation2d.rs:379`.

Deviation from Bevy v0.20.1: try_normalize returns none when the rescaled pair is not normalized, as its doc promises none for a rotation very close to zero, while Bevy returns a pair with squared length 1.0194627 for sin 1e-22 in release builds and panics in debug builds, citing `crates/bevy_math/src/rotation2d.rs:288`, `crates/bevy_math/src/rotation2d.rs:301`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-019 Rot2 interpolation

The Hearth 2D rotation shall nlerp by linearly interpolating sine and cosine then try_normalize, falling back to the start rotation for a blend that cannot be normalized, and slerp by multiplying the start by the rotation of s times angle_to the end, which takes the shortest arc and, for exactly opposite rotations, turns in the positive direction for a plus zero sine of end times the inverse of start and in the negative direction for a minus zero sine (atan2 gives pi or minus pi), without clamping s.

#### Scenario: Acceptance

- **GIVEN** the identity and the rotation of 135 degrees
- **WHEN** slerp and nlerp at 1/3 and 0.5 are evaluated
- **THEN** slerp gives 45 and 67.5 degrees and nlerp gives 28.675055 and 67.5 degrees, each within 1e-4

#### Scenario: Opposite rotations

- **GIVEN** the identity and the rotation with sin 0 and cos -1
- **WHEN** slerp and nlerp at 0.5 are evaluated
- **THEN** slerp gives 90 degrees within 1e-4 and nlerp falls back to the identity, 0 degrees

#### Scenario: Opposite rotations turning negative

- **GIVEN** the rotation with sin 1 and cos 0 and the rotation with sin -1 and cos 0
- **WHEN** slerp at 0.5 is evaluated
- **THEN** the result is 0 degrees within 1e-4 (a turn of minus 90 degrees, because angle_to gives minus pi), not 180 degrees

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that takes the long arc in slerp
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-019 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/rotation2d.rs:424`, `crates/bevy_math/src/rotation2d.rs:462`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
