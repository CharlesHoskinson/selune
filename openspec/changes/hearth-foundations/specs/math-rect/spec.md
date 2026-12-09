# Hearth axis-aligned rectangles (bevy_math)

## ADDED Requirements

### Requirement: HFD-020 Rect geometry operations

The Hearth Rect type shall store a 32-bit float min and max corner with EMPTY as min at plus infinity and max at minus infinity, build itself from two corners in any order, from a center and size or half size (panicking on any negative or NaN size or half size component), report as empty any rect whose min is greater than or equal to max on either axis, report width, height, size, half size, center and area, test point containment inclusive of both edges, clamp a point into the rect, translate it by an offset, compute union, union with a point, intersection and inflation by a signed amount (intersection and inflation collapse min onto max where it would exceed max), normalize it relative to another rect by subtracting that rect min and dividing by its size, and convert to IRect and URect with truncating saturating float to integer casts.

#### Scenario: Acceptance

- **GIVEN** the corners (4, 2) and (0, 0) in that order, a second rect from (2, 1) to (6, 5), and a third rect from (5, 5) to (6, 6)
- **WHEN** size, center, area, contains, union, intersect, inflate, translate, clamp_point and normalize are computed
- **THEN** the first rect is (0, 0) to (4, 2) with size (4, 2), center (2, 1) and area 8, it contains (4, 2) and (0, 0) but not (4.1, 2), the union with the second is (0, 0) to (6, 5), the intersection with the second is (2, 1) to (4, 2), the intersection with the third has min (4, 2) and max (4, 2) and is empty, inflate(1) gives (-1, -1) to (5, 3), inflate(-3) collapses to min (1, -1) and max (1, -1), translate by (2, -5) gives (2, -5) to (6, -3), clamp_point(-1, 5) gives (0, 2), and the second rect normalized to the first gives (0.5, 0.5) to (1.5, 2.5)

#### Scenario: Center construction and empty constant

- **GIVEN** a center (3, -5) with size (8, 11), a size (-1, 2), and the EMPTY rect
- **WHEN** from_center_size is called for each size and EMPTY is unioned with (0, 0) to (4, 2)
- **THEN** the first rect is (-1, -10.5) to (7, 0.5), the negative size panics, EMPTY is empty, and the union is (0, 0) to (4, 2)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that excludes the max edge from contains
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-020 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/rects/rect.rs:41`, `crates/bevy_math/src/rects/rect.rs:77`, `crates/bevy_math/src/rects/rect.rs:99`, `crates/bevy_math/src/rects/rect.rs:119`, `crates/bevy_math/src/rects/rect.rs:140`, `crates/bevy_math/src/rects/rect.rs:211`, `crates/bevy_math/src/rects/rect.rs:230`, `crates/bevy_math/src/rects/rect.rs:249`, `crates/bevy_math/src/rects/rect.rs:267`, `crates/bevy_math/src/rects/rect.rs:286`, `crates/bevy_math/src/rects/rect.rs:313`, `crates/bevy_math/src/rects/rect.rs:342`, `crates/bevy_math/src/rects/rect.rs:378`, `crates/bevy_math/src/rects/rect.rs:409`, `crates/bevy_math/src/rects/rect.rs:432`, `crates/bevy_math/src/rects/rect.rs:438`, `crates/bevy_math/src/rects/rect.rs:444`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-021 IRect geometry operations

The Hearth IRect type shall store a signed 32-bit integer min and max corner with EMPTY as min at the largest and max at the smallest integer, build itself from two corners in any order, from a center and size (halving the size with integer division truncating toward zero, panicking in debug builds on any negative size and in every build on a size of -2 or less, whose half is negative, so a size of -1 gives a zero-size rect in release builds) or from a center and half size (panicking on a negative half size), report as empty any rect whose min is greater than or equal to max on either axis, report width, height, size, half size as size divided by 2 and center as (min plus max) divided by 2 with integer division truncating toward zero, test point containment inclusive of both edges, compute union, union with a point, intersection and inflation by a signed amount (intersection and inflation collapse min onto max where it would exceed max), and convert to Rect and URect with Rust as-cast semantics, with 32-bit arithmetic that panics on overflow in debug builds and wraps in release builds (so the width of EMPTY panics in debug builds and is 1 in release builds).

#### Scenario: Acceptance

- **GIVEN** a center (3, -5) with size (8, 12), the rect (-2, -2) to (2, 2), a second rect from (1, 1) to (3, 3), and the rect (-3, -3) to (0, 0)
- **WHEN** the corners, size, half size, center, contains, union, intersect and inflate are computed
- **THEN** the first rect is (-1, -11) to (7, 1) with size (8, 12), half size (4, 6) and center (3, -5), it contains (7, 0) and (-1, -10) but not (50, -5), the union of (-2, -2) to (2, 2) with the second rect is (-2, -2) to (3, 3), their intersection is (1, 1) to (2, 2), inflate(2) of (-2, -2) to (2, 2) gives (-4, -4) to (4, 4), and the center of (-3, -3) to (0, 0) is (-1, -1)

#### Scenario: Disjoint intersection and odd sizes

- **GIVEN** the rect (-4, -4) to (4, 4) and the rect (-8, -2) to (-6, 2), and a center (0, 0) with size (5, 5)
- **WHEN** they are intersected and from_center_size is called
- **THEN** the intersection is empty with width 0, and the odd size gives (-2, -2) to (2, 2)

#### Scenario: Negative sizes and overflow

- **GIVEN** a center (0, 0) with size (-3, -3), and IRect EMPTY
- **WHEN** from_center_size is called and the width of EMPTY is read
- **THEN** the call panics because the half size -1 is negative, and in a release build the width of EMPTY is 1 (wrapped) while in a debug build reading it panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that excludes the max edge from contains
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-021 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/rects/irect.rs:41`, `crates/bevy_math/src/rects/irect.rs:77`, `crates/bevy_math/src/rects/irect.rs:103`, `crates/bevy_math/src/rects/irect.rs:124`, `crates/bevy_math/src/rects/irect.rs:145`, `crates/bevy_math/src/rects/irect.rs:205`, `crates/bevy_math/src/rects/irect.rs:223`, `crates/bevy_math/src/rects/irect.rs:239`, `crates/bevy_math/src/rects/irect.rs:258`, `crates/bevy_math/src/rects/irect.rs:280`, `crates/bevy_math/src/rects/irect.rs:304`, `crates/bevy_math/src/rects/irect.rs:336`, `crates/bevy_math/src/rects/irect.rs:349`, `crates/bevy_math/src/rects/irect.rs:355`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-022 URect geometry operations

The Hearth URect type shall store an unsigned 32-bit integer min and max corner with EMPTY as min at the largest and max at zero, build itself from two corners in any order, from a center and size (halving the size with integer division and panicking on a center below half the size on either axis) or from a center and half size (panicking on a center below the half size on either axis), report as empty any rect whose min is greater than or equal to max on either axis, report width, height, size, half size as size divided by 2 and center as (min plus max) divided by 2 with integer division, test point containment inclusive of both edges, compute union, union with a point, intersection, and inflation by a signed amount that saturates each coordinate at 0 and at the largest unsigned value (intersection and inflation collapse min onto max where it would exceed max), and convert to Rect and IRect with Rust as-cast semantics, with 32-bit arithmetic outside inflate that panics on overflow in debug builds and wraps in release builds (so the width of EMPTY panics in debug builds and is 1 in release builds).

#### Scenario: Acceptance

- **GIVEN** a center (10, 16) with size (8, 12), the rect (2, 2) to (6, 6) with a second rect (0, 0) to (3, 3), the rect (2, 2) to (10, 10) with a second rect (8, 8) to (12, 12), and the rects (3, 3) to (9, 9) and (1, 1) to (5, 5)
- **WHEN** the corners, size, half size, center, contains, union, intersect and inflate are computed
- **THEN** the first rect is (6, 10) to (14, 22) with size (8, 12), half size (4, 6) and center (10, 16), it contains (14, 22) and (6, 22) but not (50, 5), the first union is (0, 0) to (6, 6), the intersection is (8, 8) to (10, 10), inflate(2) of (3, 3) to (9, 9) gives (1, 1) to (11, 11), inflate(3) of (1, 1) to (5, 5) saturates to (0, 0) to (8, 8), and inflate(-4) of (3, 3) to (9, 9) collapses to min (5, 5) and max (5, 5)

#### Scenario: Center below half size

- **GIVEN** a center (1, 10) with size (4, 4)
- **WHEN** from_center_size is called
- **THEN** the call panics because the center x 1 is below the half size 2

#### Scenario: Empty width overflow

- **GIVEN** URect EMPTY
- **WHEN** its width is read
- **THEN** in a release build the width is 1 (0 minus the largest unsigned value, wrapped) and in a debug build reading it panics

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that excludes the max edge from contains
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-022 fails

Source: Bevy v0.20.1 `crates/bevy_math/src/rects/urect.rs:41`, `crates/bevy_math/src/rects/urect.rs:77`, `crates/bevy_math/src/rects/urect.rs:103`, `crates/bevy_math/src/rects/urect.rs:124`, `crates/bevy_math/src/rects/urect.rs:142`, `crates/bevy_math/src/rects/urect.rs:202`, `crates/bevy_math/src/rects/urect.rs:220`, `crates/bevy_math/src/rects/urect.rs:236`, `crates/bevy_math/src/rects/urect.rs:255`, `crates/bevy_math/src/rects/urect.rs:277`, `crates/bevy_math/src/rects/urect.rs:301`, `crates/bevy_math/src/rects/urect.rs:333`, `crates/bevy_math/src/rects/urect.rs:352`, `crates/bevy_math/src/rects/urect.rs:358`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
