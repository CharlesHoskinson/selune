# Hearth transform components (bevy_transform)

## ADDED Requirements

### Requirement: HFD-121 Transform construction

The Hearth transform component shall hold a translation, a rotation quaternion and a scale whose default and identity value is zero translation, identity rotation and unit scale, build from xyz, a translation, a rotation or a scale with the other parts left at the identity, build from an isometry with unit scale, build from a 4 by 4 affine matrix by decomposing it into scale, rotation and translation, and replace one part with the with_translation, with_rotation and with_scale builders.

#### Scenario: Acceptance

- **GIVEN** no transform
- **WHEN** Transform from_xyz(1, 2, 3) with_scale(2, 2, 2) is built
- **THEN** the translation is (1, 2, 3), the rotation is the identity and the scale is (2, 2, 2)

#### Scenario: Matrix decomposition

- **GIVEN** the 4 by 4 matrix built from scale (2, 2, 2), rotation 90 degrees about z and translation (1, 2, 3)
- **WHEN** Transform from_matrix is applied to it
- **THEN** the scale is (2, 2, 2), the rotation is 90 degrees about z and the translation is (1, 2, 3) within 1e-5

#### Scenario: Isometry

- **GIVEN** an isometry with translation (1, 0, 0) and rotation 90 degrees about y
- **WHEN** Transform from_isometry is applied to it
- **THEN** the translation is (1, 0, 0), the rotation is 90 degrees about y and the scale is (1, 1, 1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the scale to zero
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-121 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/components/transform.rs:86`, `crates/bevy_transform/src/components/transform.rs:109`, `crates/bevy_transform/src/components/transform.rs:119`, `crates/bevy_transform/src/components/transform.rs:126`, `crates/bevy_transform/src/components/transform.rs:139`, `crates/bevy_transform/src/components/transform.rs:149`, `crates/bevy_transform/src/components/transform.rs:159`, `crates/bevy_transform/src/components/transform.rs:170`, `crates/bevy_transform/src/components/transform.rs:242`, `crates/bevy_transform/src/components/transform.rs:250`, `crates/bevy_transform/src/components/transform.rs:258`, `crates/bevy_transform/src/components/transform.rs:651`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-122 Transform local axes

The Hearth transform component shall report its local x, y and z axes as the rotation applied to the unit x, y and z axes, with right equal to local x, up equal to local y, back equal to local z, and left, down and forward their negations.

#### Scenario: Acceptance

- **GIVEN** the transform rotated by 90 degrees about y
- **WHEN** forward and right are read
- **THEN** forward is (-1, 0, 0) and right is (0, 0, -1) within 1e-6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns local z for forward
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-122 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/components/transform.rs:279`, `crates/bevy_transform/src/components/transform.rs:286`, `crates/bevy_transform/src/components/transform.rs:292`, `crates/bevy_transform/src/components/transform.rs:298`, `crates/bevy_transform/src/components/transform.rs:305`, `crates/bevy_transform/src/components/transform.rs:311`, `crates/bevy_transform/src/components/transform.rs:317`, `crates/bevy_transform/src/components/transform.rs:324`, `crates/bevy_transform/src/components/transform.rs:330`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-123 Transform rotation operations

The Hearth transform component shall rotate in parent axes by premultiplying its rotation by a quaternion and in local axes by postmultiplying it, rotate around a given axis or the x, y or z axis by an angle in radians in parent or local axes, translate around a point by rotating its offset from that point, and rotate around a point by translating around it and then rotating, and, in debug builds only, panic for a given axis whose squared length is NaN or differs from 1 by more than 2e-2 and, with the std feature, print a warning to standard error for an axis whose squared length differs from 1 by more than 2e-4 but at most 2e-2.

#### Scenario: Acceptance

- **GIVEN** the transform at (1, 0, 0)
- **WHEN** rotate_around the origin by 90 degrees about z is applied
- **THEN** the translation is (0, 1, 0) and the rotation is 90 degrees about z within 1e-6

#### Scenario: Parent versus local order

- **GIVEN** the transform with rotation 90 degrees about x
- **WHEN** rotate_z(90 degrees) is applied to one copy and rotate_local_z(90 degrees) to another
- **THEN** the first rotation equals the z rotation times the x rotation, the second equals the x rotation times the z rotation, and the two differ

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the translation unchanged in rotate_around
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-123 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/components/transform.rs:344`, `crates/bevy_transform/src/components/transform.rs:359`, `crates/bevy_transform/src/components/transform.rs:373`, `crates/bevy_transform/src/components/transform.rs:381`, `crates/bevy_transform/src/components/transform.rs:389`, `crates/bevy_transform/src/components/transform.rs:397`, `crates/bevy_transform/src/components/transform.rs:410`, `crates/bevy_transform/src/components/transform.rs:422`, `crates/bevy_transform/src/components/transform.rs:428`, `crates/bevy_transform/src/components/transform.rs:434`, `crates/bevy_transform/src/components/transform.rs:442`, `crates/bevy_transform/src/components/transform.rs:450`, `crates/bevy_transform/src/components/transform.rs:16`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-124 Transform look and align

The Hearth transform component shall point forward along a direction, or from its translation toward a target, with up nearest a given up, and align a local main axis onto a main direction and a secondary axis toward a secondary direction, replacing a zero or non-finite direction by negative z, up by y, main input by x and secondary input by y, and using any right orthonormal to up for a direction parallel to up and only the shortest-arc main rotation for parallel secondary vectors.

#### Scenario: Acceptance

- **GIVEN** the transform at the origin
- **WHEN** looking_at the target (0, 0, -5) with up y is applied, and then look_to direction (1, 0, 0) with up (1, 0, 0)
- **THEN** forward is (0, 0, -1) in the first case and (1, 0, 0) in the second with a finite orthonormal rotation

#### Scenario: Zero direction

- **GIVEN** the transform at (1, 2, 3)
- **WHEN** look_at the target (1, 2, 3) with up y is applied
- **THEN** forward is (0, 0, -1) and up is (0, 1, 0)

#### Scenario: Align

- **GIVEN** the identity transform
- **WHEN** align(x, y, (1, 1, 0), z) is applied
- **THEN** the rotation maps x to (0, 1, 0) and (1, 1, 0) to (0, 1, 1) within 1e-5, and align(x, z, x, y) gives the shortest-arc rotation from x to z

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a NaN rotation when the direction is parallel to up
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-124 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/components/transform.rs:187`, `crates/bevy_transform/src/components/transform.rs:201`, `crates/bevy_transform/src/components/transform.rs:223`, `crates/bevy_transform/src/components/transform.rs:463`, `crates/bevy_transform/src/components/transform.rs:475`, `crates/bevy_transform/src/components/transform.rs:529`.

Known Bevy quirk: the looking_at, looking_to and look_at docs name Z as the fallback for a zero direction or a target at the translation, but all call look_to, which falls back to negative z (as its own doc says), so forward becomes negative z; Hearth copies the code, `crates/bevy_transform/src/components/transform.rs:182`, `crates/bevy_transform/src/components/transform.rs:196`, `crates/bevy_transform/src/components/transform.rs:459`, `crates/bevy_transform/src/components/transform.rs:476`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-125 Transform matrices and point mapping

The Hearth transform component shall give its 4 by 4 matrix and affine form, compose with another transform as this transform applied to the other translation, the rotation product and the componentwise scale product, map a point by scale then rotation then translation and a vector by scale then rotation, give an isometry dropping scale, report whether all parts are finite, and offer one point mapping for transforms, global transforms, matrices, affines and isometries.

#### Scenario: Acceptance

- **GIVEN** the transform with translation (1, 0, 0), rotation 90 degrees about z and scale 2
- **WHEN** transform_point is applied to (1, 0, 0)
- **THEN** the result is (1, 2, 0) within 1e-6

#### Scenario: Vector mapping

- **GIVEN** the transform from_xyz(1, 2, 3) with scale 2 and rotation pi about y
- **WHEN** transform_vector is applied to (1, 2, 3)
- **THEN** the result is (-2, 4, -6) within 1e-5

#### Scenario: Finiteness

- **GIVEN** the identity transform with translation x set to NaN
- **WHEN** is_finite is read
- **THEN** it is false, and it is true for the identity transform

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies the translation before the scale
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-125 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/traits.rs:6`, `crates/bevy_transform/src/components/transform.rs:266`, `crates/bevy_transform/src/components/transform.rs:273`, `crates/bevy_transform/src/components/transform.rs:571`, `crates/bevy_transform/src/components/transform.rs:594`, `crates/bevy_transform/src/components/transform.rs:627`, `crates/bevy_transform/src/components/transform.rs:638`, `crates/bevy_transform/src/components/transform.rs:646`, `crates/bevy_transform/src/components/transform.rs:665`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-126 Global transform queries

The Hearth global transform component shall hold an affine defaulting to the identity, build from xyz, translation, rotation, scale, isometry, a transform or a 4 by 4 matrix, give its matrix and affine, decompose into scale, rotation and translation, report translation, rotation, unit local axes and a scale whose x sign is the determinant sign, bound a radius by the linear part applied to extents, map points and vectors, and compose with a global or local transform by affine product.

#### Scenario: Acceptance

- **GIVEN** the global transform with scale (2, 3, 4)
- **WHEN** scale and to_scale_rotation_translation are read
- **THEN** the scale is (2, 3, 4) within 1e-6 and the rotation is the identity

#### Scenario: Signed scale

- **GIVEN** for every scale with components drawn from -42.42, 0 and 42.42, the global transform from_scale of it
- **WHEN** scale and to_scale_rotation_translation are read
- **THEN** scale equals the decomposed scale, and from_scale(-2, 3, 4) reports scale (-2, 3, 4)

#### Scenario: Point and vector

- **GIVEN** the global transform from_xyz(1, 2, 3)
- **WHEN** transform_point and transform_vector are applied to (1, 2, 3)
- **THEN** the point maps to (2, 4, 6) and the vector stays (1, 2, 3)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the scale with the x and z components swapped
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-126 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/components/global_transform.rs:60`, `crates/bevy_transform/src/components/global_transform.rs:80`, `crates/bevy_transform/src/components/global_transform.rs:84`, `crates/bevy_transform/src/components/global_transform.rs:90`, `crates/bevy_transform/src/components/global_transform.rs:96`, `crates/bevy_transform/src/components/global_transform.rs:102`, `crates/bevy_transform/src/components/global_transform.rs:108`, `crates/bevy_transform/src/components/global_transform.rs:114`, `crates/bevy_transform/src/components/global_transform.rs:120`, `crates/bevy_transform/src/components/global_transform.rs:147`, `crates/bevy_transform/src/components/global_transform.rs:200`, `crates/bevy_transform/src/components/global_transform.rs:210`, `crates/bevy_transform/src/components/global_transform.rs:229`, `crates/bevy_transform/src/components/global_transform.rs:240`, `crates/bevy_transform/src/components/global_transform.rs:252`, `crates/bevy_transform/src/components/global_transform.rs:290`, `crates/bevy_transform/src/components/global_transform.rs:308`, `crates/bevy_transform/src/components/global_transform.rs:315`, `crates/bevy_transform/src/components/global_transform.rs:326`, `crates/bevy_transform/src/components/global_transform.rs:332`, `crates/bevy_transform/src/components/global_transform.rs:338`, `crates/bevy_transform/src/components/global_transform.rs:347`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-127 Reparenting a global transform

The Hearth global transform component shall convert itself to a local transform by decomposing its affine into scale, rotation and translation, and compute the local transform it would have under a given parent global transform by decomposing the parent affine inverse times its own affine, so that for non-degenerate, shear-free inputs the parent composed with that local transform reproduces it.

#### Scenario: Acceptance

- **GIVEN** a child at world position (5, 0, 0) and a parent global transform at (2, 0, 0)
- **WHEN** reparented_to and compute_transform are evaluated
- **THEN** the local translation is (3, 0, 0) and composing it with the parent gives (5, 0, 0)

#### Scenario: Rotated and scaled parent

- **GIVEN** a global transform t1 with translation (1034, 34, -1324.34), xyz euler rotation (0.8, 1.9, 2.1) and scale 10.9, and a parent t2 with translation (28, -54.493, 324.34), xyz euler rotation (0, 3.1, 0.1) and scale 0.9
- **WHEN** t2 is composed with t1 reparented_to t2
- **THEN** the affine equals t1 within 0.01

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the world transform unchanged
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-127 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/components/global_transform.rs:129`, `crates/bevy_transform/src/components/global_transform.rs:185`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
