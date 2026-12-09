# Hearth transform components (bevy_transform)

## ADDED Requirements

### Requirement: HFD-121 Transform construction

The Hearth transform component shall hold a translation, a rotation quaternion and a scale defaulting to the identity, build from xyz, a translation, a rotation, a scale, an isometry or a decomposed affine matrix, and replace one part with the with_ builders.

#### Scenario: Acceptance

- **GIVEN** no transform
- **WHEN** Transform from_xyz(1, 2, 3) with_scale(2, 2, 2) is built
- **THEN** the translation is (1, 2, 3), the rotation is the identity and the scale is (2, 2, 2)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the scale to zero
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-121 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/components/transform.rs:86`, `crates/bevy_transform/src/components/transform.rs:109`, `crates/bevy_transform/src/components/transform.rs:119`, `crates/bevy_transform/src/components/transform.rs:126`, `crates/bevy_transform/src/components/transform.rs:139`, `crates/bevy_transform/src/components/transform.rs:149`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-122 Transform local axes

The Hearth transform component shall report its local x, y and z axes as the rotation applied to the unit axes, with right equal to local x, up equal to local y, back equal to local z, and left, down and forward their negations.

#### Scenario: Acceptance

- **GIVEN** the transform rotated by 90 degrees about y
- **WHEN** forward and right are read
- **THEN** forward is (-1, 0, 0) and right is (0, 0, -1) within 1e-6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns local z for forward
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-122 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/components/transform.rs:279`, `crates/bevy_transform/src/components/transform.rs:286`, `crates/bevy_transform/src/components/transform.rs:292`, `crates/bevy_transform/src/components/transform.rs:298`, `crates/bevy_transform/src/components/transform.rs:305`, `crates/bevy_transform/src/components/transform.rs:311`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-123 Transform rotation operations

The Hearth transform component shall rotate by a quaternion in world or local axes, rotate around an arbitrary axis or the x, y and z axes by an angle, and rotate or translate around a world point.

#### Scenario: Acceptance

- **GIVEN** the transform at (1, 0, 0)
- **WHEN** rotate_around the origin by 90 degrees about z is applied
- **THEN** the translation is (0, 1, 0) and the rotation is 90 degrees about z within 1e-6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the translation unchanged in rotate_around
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-123 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/components/transform.rs:344`, `crates/bevy_transform/src/components/transform.rs:359`, `crates/bevy_transform/src/components/transform.rs:373`, `crates/bevy_transform/src/components/transform.rs:381`, `crates/bevy_transform/src/components/transform.rs:389`, `crates/bevy_transform/src/components/transform.rs:397`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-124 Transform look and align

The Hearth transform component shall rotate so that forward points at a target or along a direction with up as close as possible to a given up direction, and align a local main and secondary axis with world directions, substituting the x axis, the y axis or an orthogonal vector for a zero or parallel input as Bevy does.

#### Scenario: Acceptance

- **GIVEN** the transform at the origin
- **WHEN** looking_at the target (0, 0, -5) with up y is applied, and then look_to direction (1, 0, 0) with up (1, 0, 0)
- **THEN** forward is (0, 0, -1) in the first case and (1, 0, 0) in the second with a finite orthonormal rotation

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns a NaN rotation when the direction is parallel to up
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-124 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/components/transform.rs:187`, `crates/bevy_transform/src/components/transform.rs:201`, `crates/bevy_transform/src/components/transform.rs:223`, `crates/bevy_transform/src/components/transform.rs:463`, `crates/bevy_transform/src/components/transform.rs:475`, `crates/bevy_transform/src/components/transform.rs:529`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-125 Transform matrices and point mapping

The Hearth transform component shall produce its 4 by 4 matrix and affine form, compose two transforms, transform a point by scale then rotation then translation and a vector without translation, convert to an isometry dropping scale, and report whether all parts are finite.

#### Scenario: Acceptance

- **GIVEN** the transform with translation (1, 0, 0), rotation 90 degrees about z and scale 2
- **WHEN** transform_point is applied to (1, 0, 0)
- **THEN** the result is (1, 2, 0) within 1e-6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies the translation before the scale
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-125 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/traits.rs:6`, `crates/bevy_transform/src/components/transform.rs:266`, `crates/bevy_transform/src/components/transform.rs:273`, `crates/bevy_transform/src/components/transform.rs:571`, `crates/bevy_transform/src/components/transform.rs:594`, `crates/bevy_transform/src/components/transform.rs:627`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-126 Global transform queries

The Hearth global transform component shall hold an affine transform defaulting to the identity, build from xyz, translation, rotation, scale and isometry, return its matrix, affine and isometry forms, decompose into scale, rotation and translation, report translation, rotation and scale, give an upper bound of the radius for given extents, transform points and vectors, and compose with a local transform.

#### Scenario: Acceptance

- **GIVEN** the global transform with scale (2, 3, 4)
- **WHEN** scale and to_scale_rotation_translation are read
- **THEN** the scale is (2, 3, 4) within 1e-6 and the rotation is the identity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the scale with the x and z components swapped
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-126 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/components/global_transform.rs:60`, `crates/bevy_transform/src/components/global_transform.rs:80`, `crates/bevy_transform/src/components/global_transform.rs:84`, `crates/bevy_transform/src/components/global_transform.rs:90`, `crates/bevy_transform/src/components/global_transform.rs:96`, `crates/bevy_transform/src/components/global_transform.rs:102`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-127 Reparenting a global transform

The Hearth global transform component shall compute the local transform relative to itself, and the local transform that keeps a world placement unchanged under a new parent global transform.

#### Scenario: Acceptance

- **GIVEN** a child at world position (5, 0, 0) and a parent global transform at (2, 0, 0)
- **WHEN** reparented_to and compute_transform are evaluated
- **THEN** the local translation is (3, 0, 0) and composing it with the parent gives (5, 0, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the world transform unchanged
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-127 fails

Source: Bevy v0.20.1 `crates/bevy_transform/src/components/global_transform.rs:129`, `crates/bevy_transform/src/components/global_transform.rs:185`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
