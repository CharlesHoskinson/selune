# Hearth axis-aligned rectangles (bevy_math)

## ADDED Requirements

### Requirement: HFD-020 Rect geometry operations

The Hearth Rect type shall store a 32-bit float min and max corner, build itself from corners in any order, from a center and size or half size, report empty, width, height, size, half size and center, test point containment including the edges, and compute union, union with a point, intersection, inflation, translate, clamp_point, normalize to a unit-square relative rect and area, and conversion to the other rect types.

#### Scenario: Acceptance

- **GIVEN** the corners (0, 0) and (4, 2), and a second rect from (2, 1) to (6, 5)
- **WHEN** size, center, union and intersect are computed
- **THEN** the size is (4, 2), the center is (2, 1), the union is (0, 0) to (6, 5) and the intersection is (2, 1) to (4, 2)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that excludes the max edge from contains
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-020 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/rects/rect.rs:28`, `crates/bevy_math/src/rects/rect.rs:41`, `crates/bevy_math/src/rects/rect.rs:58`, `crates/bevy_math/src/rects/rect.rs:77`, `crates/bevy_math/src/rects/rect.rs:99`, `crates/bevy_math/src/rects/rect.rs:119`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-021 IRect geometry operations

The Hearth IRect type shall store a signed integer min and max corner, build itself from corners in any order, from a center and size or half size, report empty, width, height, size, half size and center, test point containment including the edges, and compute union, union with a point, intersection, inflation, and conversion to the other rect types.

#### Scenario: Acceptance

- **GIVEN** the corners (0, 0) and (4, 2), and a second rect from (2, 1) to (6, 5)
- **WHEN** size, center, union and intersect are computed
- **THEN** the size is (4, 2), the center is (2, 1), the union is (0, 0) to (6, 5) and the intersection is (2, 1) to (4, 2)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that excludes the max edge from contains
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-021 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/rects/irect.rs:28`, `crates/bevy_math/src/rects/irect.rs:41`, `crates/bevy_math/src/rects/irect.rs:58`, `crates/bevy_math/src/rects/irect.rs:77`, `crates/bevy_math/src/rects/irect.rs:103`, `crates/bevy_math/src/rects/irect.rs:124`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-022 URect geometry operations

The Hearth URect type shall store a unsigned integer min and max corner, build itself from corners in any order, from a center and size or half size, report empty, width, height, size, half size and center, test point containment including the edges, and compute union, union with a point, intersection, inflation, and conversion to the other rect types.

#### Scenario: Acceptance

- **GIVEN** the corners (0, 0) and (4, 2), and a second rect from (2, 1) to (6, 5)
- **WHEN** size, center, union and intersect are computed
- **THEN** the size is (4, 2), the center is (2, 1), the union is (0, 0) to (6, 5) and the intersection is (2, 1) to (4, 2)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that excludes the max edge from contains
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-022 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/rects/urect.rs:28`, `crates/bevy_math/src/rects/urect.rs:41`, `crates/bevy_math/src/rects/urect.rs:58`, `crates/bevy_math/src/rects/urect.rs:77`, `crates/bevy_math/src/rects/urect.rs:103`, `crates/bevy_math/src/rects/urect.rs:124`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
