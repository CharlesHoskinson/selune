# Hearth UI gradient descriptions

## ADDED Requirements

### Requirement: HUI-146 Color stop defaults

The Hearth UI gradients shall give each color stop from new, auto, px, percent, colour conversion or default a hint of 0.5, with auto, colour conversion and default stops at an Auto point, a white default colour and with_hint replacing only the hint.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** ColorStop px of red and 10, and ColorStop default, are built
- **THEN** the first has point Px 10 and hint 0.5 and the second is white at Auto with hint 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the hint to 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-146 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/gradients.rs:30`, `crates/bevy_ui/src/gradients.rs:40`, `crates/bevy_ui/src/gradients.rs:49`, `crates/bevy_ui/src/gradients.rs:58`, `crates/bevy_ui/src/gradients.rs:67`, `crates/bevy_ui/src/gradients.rs:83`, `crates/bevy_ui/src/gradients.rs:93`, `crates/bevy_ui/src/gradients.rs:103`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-147 Angular color stop defaults

The Hearth UI gradients shall give each angular color stop a hint of 0.5, the given angle from new and no angle from auto, colour conversion and default, with a white default colour.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** AngularColorStop new of red and 1.0 and the default are built
- **THEN** they have angle 1.0 and no angle, both with hint 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that gives auto stops an angle of 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-147 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/gradients.rs:121`, `crates/bevy_ui/src/gradients.rs:160`, `crates/bevy_ui/src/gradients.rs:170`, `crates/bevy_ui/src/gradients.rs:179`, `crates/bevy_ui/src/gradients.rs:215`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-148 Linear gradient directions

The Hearth UI gradients shall set linear direction constants from TO_TOP at 0 radians rising by one eighth turn per step clockwise to TO_TOP_LEFT at seven eighths of a turn, build each named-direction gradient with its constant, and convert the degrees constructor input to radians.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** TO_RIGHT is read and LinearGradient degrees of 180 is built
- **THEN** TO_RIGHT is pi over 2 and the gradient angle is pi

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores the degrees constructor angle in degrees
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-148 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/gradients.rs:235`, `crates/bevy_ui/src/gradients.rs:247`, `crates/bevy_ui/src/gradients.rs:249`, `crates/bevy_ui/src/gradients.rs:261`, `crates/bevy_ui/src/gradients.rs:264`, `crates/bevy_ui/src/gradients.rs:345`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-149 Radial and conic defaults

The Hearth UI gradients shall default a radial gradient to the CENTER position, ClosestCorner shape and no stops, and build a conic gradient with start angle 0 at the given position, with with_start and with_position replacing only those fields.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** a default radial gradient and ConicGradient new at CENTER with with_start 1.0 are built
- **THEN** the radial gradient is CENTER and ClosestCorner and the conic gradient has start 1.0 at CENTER

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the radial shape to FarthestCorner
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-149 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/gradients.rs:369`, `crates/bevy_ui/src/gradients.rs:382`, `crates/bevy_ui/src/gradients.rs:397`, `crates/bevy_ui/src/gradients.rs:418`, `crates/bevy_ui/src/gradients.rs:431`, `crates/bevy_ui/src/gradients.rs:441`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-150 Gradient queries and wrappers

The Hearth UI gradients shall report a gradient empty exactly for no stops, return its colour as the single colour only for exactly one stop, return its interpolation colour space, and wrap one gradient as a one-element background or border gradient list.

#### Scenario: Acceptance

- **GIVEN** linear gradients with zero, one red and two stops
- **WHEN** is_empty and get_single are called
- **THEN** the results are true and none, false and red, and false and none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the first colour for two stops
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-150 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/gradients.rs:465`, `crates/bevy_ui/src/gradients.rs:482`, `crates/bevy_ui/src/gradients.rs:491`, `crates/bevy_ui/src/gradients.rs:509`, `crates/bevy_ui/src/gradients.rs:544`, `crates/bevy_ui/src/gradients.rs:560`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-151 Radial shape resolution

When a radial gradient shape is resolved for a centre offset within a node size, the Hearth UI gradients shall return the nearest or farthest edge distances per axis for the corner shapes, the least or greatest of them on both axes for the side shapes, the Circle radius resolved against the node width on both axes and the Ellipse radii resolved against the node width and height, with Auto as 0.

#### Scenario: Acceptance

- **GIVEN** a node 100 by 50 and centre offset 10 0
- **WHEN** each shape is resolved
- **THEN** ClosestSide is 25 25, FarthestSide is 60 60, ClosestCorner is 40 25 and FarthestCorner is 60 25

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps closest and farthest corner distances
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-151 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/gradients.rs:591`, `crates/bevy_ui/src/gradients.rs:595`, `crates/bevy_ui/src/gradients.rs:609`, `crates/bevy_ui/src/gradients.rs:630`, `crates/bevy_ui/src/gradients.rs:641`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-152 Gradient interpolation colour space

When a gradient is set to an interpolation colour space, the Hearth UI gradients shall replace only its colour space, with Oklaba as the default and the in_oklaba, in_oklch, in_oklch_long, in_okhsla, in_okhsla_long, in_srgb and in_linear_rgb helpers selecting Oklaba, Oklcha, OklchaLong, Okhsla, OkhslaLong, Srgba and LinearRgba.

#### Scenario: Acceptance

- **GIVEN** a default linear gradient
- **WHEN** in_oklch is applied
- **THEN** its colour space changes from Oklaba to Oklcha and its stops are unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the colour space to Srgba
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-152 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/gradients.rs:353`, `crates/bevy_ui/src/gradients.rs:670`, `crates/bevy_ui/src/gradients.rs:697`, `crates/bevy_ui/src/gradients.rs:737`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
