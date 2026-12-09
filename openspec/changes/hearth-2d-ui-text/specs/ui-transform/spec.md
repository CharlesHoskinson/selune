# Hearth UI node transforms

## ADDED Requirements

### Requirement: HUI-153 Val2 resolution and arithmetic

The Hearth UI transform shall make Val2 default and ZERO equal Px 0 on both axes, resolve x against the base width and y against the base height with Auto as 0, and return IncompatibleUnits from try_add or try_sub on a failing axis.

#### Scenario: Acceptance

- **GIVEN** base size 200 by 100 at scale 1
- **WHEN** Val2 percent 50 50 is resolved and Val2 px 1 1 plus Val2 percent 1 1 is tried
- **THEN** the resolution is 100 50 and the addition is IncompatibleUnits

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that resolves y against the base width
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-153 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_transform.rs:23`, `crates/bevy_ui/src/ui_transform.rs:35`, `crates/bevy_ui/src/ui_transform.rs:64`, `crates/bevy_ui/src/ui_transform.rs:94`, `crates/bevy_ui/src/ui_transform.rs:113`, `crates/bevy_ui/src/ui_transform.rs:121`, `crates/bevy_ui/src/geometry.rs:495`, `crates/bevy_ui/src/geometry.rs:342`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-154 UiTransform identity and constructors

The Hearth UI transform shall make UiTransform default to IDENTITY with zero translation, scale 1 and identity rotation, with each from constructor replacing only its named field and an inserted UiTransform bringing a UiGlobalTransform.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** UiTransform from_xy of Px 5 and Px 6 is built and inserted on an entity
- **THEN** it has translation Px 5 Px 6, scale 1 and identity rotation, and the entity has an identity UiGlobalTransform

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the scale to 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-154 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_transform.rs:143`, `crates/bevy_ui/src/ui_transform.rs:154`, `crates/bevy_ui/src/ui_transform.rs:161`, `crates/bevy_ui/src/ui_transform.rs:185`, `crates/bevy_ui/src/ui_transform.rs:210`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-155 UiTransform affine computation

When the affine of a UiTransform is computed, the Hearth UI transform shall return the rotation matrix times the diagonal scale matrix with the translation resolved against the base size.

#### Scenario: Acceptance

- **GIVEN** a UiTransform with rotation of a quarter turn, scale 2 1 and translation Percent 50 Px 0 on base size 100 by 100
- **WHEN** compute_affine is called
- **THEN** the matrix maps 1 0 to 0 2 and the translation is 50 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that applies the scale after the translation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-155 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_transform.rs:194`, `crates/bevy_ui/src/ui_transform.rs:202`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-156 UiGlobalTransform operations

The Hearth UI transform shall make UiGlobalTransform default to the identity affine, return no inverse for a zero-determinant matrix, and map points, compose and decompose into scale, angle and translation as the wrapped affine does.

#### Scenario: Acceptance

- **GIVEN** UiGlobalTransform from_scale 0 1 and from_xy 3 4
- **WHEN** try_inverse is called on the first and the second maps point 1 1
- **THEN** the first gives no inverse and the point maps to 4 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns an inverse for a singular matrix
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-156 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_transform.rs:227`, `crates/bevy_ui/src/ui_transform.rs:229`, `crates/bevy_ui/src/ui_transform.rs:239`, `crates/bevy_ui/src/ui_transform.rs:245`, `crates/bevy_ui/src/ui_transform.rs:270`, `crates/bevy_ui/src/ui_transform.rs:299`, `crates/bevy_ui/src/ui_transform.rs:326`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
