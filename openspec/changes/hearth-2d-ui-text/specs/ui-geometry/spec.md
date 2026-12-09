# Hearth UI geometry values: Val, UiRect, UiPosition and CornerRadius

## ADDED Requirements

### Requirement: HUI-097 Val default and constants

The Hearth UI geometry shall make Val default to Auto, Val ZERO equal Px 0 and Val MAX equal Px 3.4028235e38.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** Val default, ZERO and MAX are read
- **THEN** they equal Auto, Px 0 and Px 3.4028235e38, and Val default equals Val DEFAULT

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults Val to Px 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-097 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:168`, `crates/bevy_ui/src/geometry.rs:171`, `crates/bevy_ui/src/geometry.rs:174`, `crates/bevy_ui/src/geometry.rs:383`, `crates/bevy_ui/src/geometry.rs:1770`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-098 Val equality treats zeros alike

When two Val values are compared, the Hearth UI geometry shall report them equal for the same unit with equal numbers and for two non-Auto values that are both 0 in any units, and unequal for all other pairs.

#### Scenario: Acceptance

- **GIVEN** Px 0, Percent 0, Px 1, Percent 1 and Auto
- **WHEN** pairs are compared
- **THEN** Px 0 equals Percent 0, Px 1 differs from Percent 1, Auto equals Auto and Auto differs from Px 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports Px 0 and Percent 0 as unequal
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-098 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:32`, `crates/bevy_ui/src/geometry.rs:138`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-099 Val string parsing

When a string is parsed as a Val, the Hearth UI geometry shall trim it, return Auto for auto in any case, read a leading run of digits, dots, minus and plus signs as the number and the trimmed rest as a unit of px, %, vw, vh, vmin, vmax, em or rem in any case, and return UnitMissing for an empty or all-number string, ValueMissing for a string starting with another character, InvalidValue for a run that is not an f32 and InvalidUnit for any other unit.

#### Scenario: Acceptance

- **GIVEN** the strings AUTO, 3.5 PX, -3%, 3vmin, 3rem, empty, hello world, 3, 3pxx, 3-3px and 1e5px
- **WHEN** each is parsed
- **THEN** the results are Auto, Px 3.5, Percent -3, VMin 3, Rem 3, UnitMissing, ValueMissing, UnitMissing, InvalidUnit, InvalidValue and InvalidUnit

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts 3 without a unit as Px 3
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-099 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:92`, `crates/bevy_ui/src/geometry.rs:99`, `crates/bevy_ui/src/geometry.rs:106`, `crates/bevy_ui/src/geometry.rs:112`, `crates/bevy_ui/src/geometry.rs:116`, `crates/bevy_ui/src/geometry.rs:1713`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-100 Val addition and subtraction by unit

When try_add or try_sub is applied to two Val values, the Hearth UI geometry shall return the same unit holding the sum or difference for matching numeric units and IncompatibleUnits for mixed units or an Auto operand.

#### Scenario: Acceptance

- **GIVEN** Px 1 and Px 2, Percent 3 and Percent 2, Px 1 and Percent 2, Auto and Auto
- **WHEN** try_add and try_sub are applied
- **THEN** Px 1 plus Px 2 is Px 3, Percent 3 minus Percent 2 is Percent 1, Px 1 plus Percent 2 and Auto plus Auto are IncompatibleUnits

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that adds numbers across units
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-100 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:342`, `crates/bevy_ui/src/geometry.rs:368`, `crates/bevy_ui/src/geometry.rs:476`, `crates/bevy_ui/src/geometry.rs:1655`, `crates/bevy_ui/src/geometry.rs:1668`, `crates/bevy_ui/src/geometry.rs:1684`, `crates/bevy_ui/src/geometry.rs:1697`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-101 Val resolution to physical pixels

When a Val is resolved with a scale factor, a base value, a target size, an em size and a rem size, the Hearth UI geometry shall return Px times the scale, Percent of the base, Vw, Vh, VMin and VMax as percent of the target width, height, lesser side and greater side, Em and Rem times their size times the scale, and NonEvaluable for Auto.

#### Scenario: Acceptance

- **GIVEN** base 250, target 1000 by 500, em 10, rem 20
- **WHEN** Percent 80, Em 2 at scale 2, Px 10 at scale 3, Vw 60, VMin 50, VMax 75 and Auto are resolved
- **THEN** the results are 200, 40, 30, 600, 250, 750 and NonEvaluable

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the scale factor for Em
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-101 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:488`, `crates/bevy_ui/src/geometry.rs:1481`, `crates/bevy_ui/src/geometry.rs:1522`, `crates/bevy_ui/src/geometry.rs:1586`, `crates/bevy_ui/src/geometry.rs:1646`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-102 Val scalar arithmetic keeps unit

When a Val is multiplied, divided or negated with a scalar, the Hearth UI geometry shall apply the operation to its number, keep its unit and leave Auto unchanged.

#### Scenario: Acceptance

- **GIVEN** Percent 10, Px 4 and Auto
- **WHEN** Percent 10 times 2, Px 4 divided by 2, negated Px 4 and Auto times 3 are computed
- **THEN** the results are Percent 20, Px 2, Px -4 and Auto

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that turns Auto into Px 0 under multiplication
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-102 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:389`, `crates/bevy_ui/src/geometry.rs:407`, `crates/bevy_ui/src/geometry.rs:423`, `crates/bevy_ui/src/geometry.rs:441`, `crates/bevy_ui/src/geometry.rs:457`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-103 Val constructor functions

When a Val constructor function receives an integer or float number, the Hearth UI geometry shall return the matching Val variant holding that number as f32.

#### Scenario: Acceptance

- **GIVEN** the numbers 3 as i32 and 0.0 as f32
- **WHEN** px, percent, vw, vh, vmin, vmax, em, rem and auto are called
- **THEN** px of 3 is Px 3.0, vmax of 0.0 is VMax 0.0 and auto is Auto

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns Px for the percent function
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-103 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:565`, `crates/bevy_ui/src/geometry.rs:583`, `crates/bevy_ui/src/geometry.rs:587`, `crates/bevy_ui/src/geometry.rs:592`, `crates/bevy_ui/src/geometry.rs:619`, `crates/bevy_ui/src/geometry.rs:639`, `crates/bevy_ui/src/geometry.rs:1813`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-104 UiRect side and axis builders

When a UiRect is built from one Val by a side, horizontal, vertical or axes builder, the Hearth UI geometry shall set each named side to its given Val and each unnamed side to Px 0.

#### Scenario: Acceptance

- **GIVEN** x equal to Px 1 and y equal to Vw 4
- **WHEN** UiRect axes of x and y, horizontal of x, vertical of y and Val left of x are built
- **THEN** axes equals horizontal on left and right and vertical on top and bottom, and Val left of x has right, top and bottom Px 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sets unnamed sides to Auto
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-104 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:210`, `crates/bevy_ui/src/geometry.rs:823`, `crates/bevy_ui/src/geometry.rs:846`, `crates/bevy_ui/src/geometry.rs:868`, `crates/bevy_ui/src/geometry.rs:892`, `crates/bevy_ui/src/geometry.rs:958`, `crates/bevy_ui/src/geometry.rs:1781`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-105 UiRect constants and builders

The Hearth UI geometry shall make UiRect default and ZERO equal Px 0 on all four sides and AUTO equal Auto on all four sides, with all setting every side to one Val, new, px and percent taking left, right, top and bottom in that order and each with-side builder replacing one side.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** UiRect default and UiRect px of 3, 5, 20 and 999 are built
- **THEN** the default equals all Px 0, and the px rect has left Px 3, right Px 5, top Px 20 and bottom Px 999

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults UiRect to Auto sides
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-105 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:693`, `crates/bevy_ui/src/geometry.rs:705`, `crates/bevy_ui/src/geometry.rs:706`, `crates/bevy_ui/src/geometry.rs:707`, `crates/bevy_ui/src/geometry.rs:728`, `crates/bevy_ui/src/geometry.rs:775`, `crates/bevy_ui/src/geometry.rs:799`, `crates/bevy_ui/src/geometry.rs:979`, `crates/bevy_ui/src/geometry.rs:1042`, `crates/bevy_ui/src/geometry.rs:1775`, `crates/bevy_ui/src/geometry.rs:1795`, `crates/bevy_ui/src/geometry.rs:1804`, `crates/bevy_ui/src/geometry.rs:751`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-106 UiPosition anchor constants

The Hearth UI geometry shall define the nine UiPosition anchor constants on the grid of minus 0.5, 0 and 0.5 per axis with TOP_LEFT at minus 0.5 minus 0.5 and BOTTOM_RIGHT at 0.5 0.5, each with Px 0 offsets, and default a UiPosition to CENTER.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** UiPosition default, TOP_LEFT and BOTTOM_LEFT are read
- **THEN** they have anchors 0 0, minus 0.5 minus 0.5 and minus 0.5 0.5 with Px 0 offsets

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that places BOTTOM_LEFT at a y anchor of minus 0.5
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-106 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:1062`, `crates/bevy_ui/src/geometry.rs:1071`, `crates/bevy_ui/src/geometry.rs:1079`, `crates/bevy_ui/src/geometry.rs:1088`, `crates/bevy_ui/src/geometry.rs:1100`, `crates/bevy_ui/src/geometry.rs:1112`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-107 UiPosition builders

When a UiPosition builder sets offsets or an anchor, the Hearth UI geometry shall replace only the named fields, with each named-anchor constructor equal to that anchor constant at the given x and y offsets.

#### Scenario: Acceptance

- **GIVEN** UiPosition TOP_RIGHT
- **WHEN** at_px of 10 and 20 is applied and top_right of Px 10 and Px 20 is built
- **THEN** both have anchor 0.5 minus 0.5 and offsets Px 10 and Px 20

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that resets the anchor to CENTER in at_px
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-107 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:1115`, `crates/bevy_ui/src/geometry.rs:1120`, `crates/bevy_ui/src/geometry.rs:1135`, `crates/bevy_ui/src/geometry.rs:1145`, `crates/bevy_ui/src/geometry.rs:1150`, `crates/bevy_ui/src/geometry.rs:1190`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-108 UiPosition resolution

When a UiPosition is resolved against a node size, the Hearth UI geometry shall return the size times the anchor plus the resolved x and y offsets, negating the offset on each axis whose anchor is positive and treating Auto offsets as 0.

#### Scenario: Acceptance

- **GIVEN** a node 100 by 50 at scale 1
- **WHEN** TOP_LEFT and BOTTOM_RIGHT positions with offsets Px 10 and Px 20 are resolved
- **THEN** the results are minus 40 minus 5 and 40 5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that adds the offset toward the outside for positive anchors
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-108 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:1195`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-109 CornerRadius resolution and clamps

When a CornerRadius is resolved against a node size, the Hearth UI geometry shall return 0 for two Auto axes, for one Auto axis a uniform radius from the other axis resolved against the shorter side and clamped between 0 and half of it, and otherwise each axis resolved against its own side and clamped between 0 and half that side.

#### Scenario: Acceptance

- **GIVEN** a node 100 by 50 at scale 1
- **WHEN** CornerRadius Px 100 with Auto, Px 40 with Px 40, ZERO with Px 20, Px -10 with Px 10 and the default are resolved
- **THEN** the results are 25 25, 40 25, 0 20, 0 10 and 0 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that clamps an elliptical radius to the full side length
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-109 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:1393`, `crates/bevy_ui/src/geometry.rs:1405`, `crates/bevy_ui/src/geometry.rs:1413`, `crates/bevy_ui/src/geometry.rs:1425`, `crates/bevy_ui/src/geometry.rs:1551`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-110 CornerRadius equality across Auto axis

When two CornerRadius values are compared, the Hearth UI geometry shall treat a value with an Auto y axis and one with an Auto x axis as equal exactly for other axes equal under Val equality, and compare every other pair axis by axis with Val equality.

#### Scenario: Acceptance

- **GIVEN** CornerRadius new of px 1 and Auto, new of Auto and px 1, new of px 0 and Auto, new of Auto and percent 0, and new of px 1 and px 1
- **WHEN** pairs are compared
- **THEN** px 1 Auto equals Auto px 1, px 0 Auto equals Auto percent 0, and px 1 Auto differs from px 1 px 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that compares the axes field by field
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-110 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:1463`, `crates/bevy_ui/src/geometry.rs:138`, `crates/bevy_ui/src/geometry.rs:1824`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-111 CornerRadius constants and builders

The Hearth UI geometry shall make CornerRadius default to Auto on both axes, ZERO equal Px 0 on both axes, MAX equal Px 3.4028235e38 with an Auto y axis, MAX_ELLIPTICAL equal Px 3.4028235e38 on both axes, circular set x with an Auto y axis, all set both axes and new set x and y in that order.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** CornerRadius default, MAX and circular of Px 4 are built
- **THEN** they are Auto Auto, Px 3.4028235e38 with Auto, and Px 4 with Auto

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sets the y axis of MAX to Px 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-111 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:1291`, `crates/bevy_ui/src/geometry.rs:1297`, `crates/bevy_ui/src/geometry.rs:1303`, `crates/bevy_ui/src/geometry.rs:1339`, `crates/bevy_ui/src/geometry.rs:1379`, `crates/bevy_ui/src/geometry.rs:1388`, `crates/bevy_ui/src/geometry.rs:1436`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-112 Val to font size conversion

When a Val is converted to a font size, the Hearth UI geometry shall map Auto to Rem 1, Percent p to Rem p divided by 100, Em to Rem of the same number, and Px, Vw, Vh, VMin, VMax and Rem to the same unit and number.

#### Scenario: Acceptance

- **GIVEN** Auto, Percent 150, Em 2 and Px 12
- **WHEN** each is converted to a font size
- **THEN** the results are Rem 1, Rem 1.5, Rem 2 and Px 12

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that maps Percent 150 to Rem 150
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-112 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:520`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-113 Val interpolation by unit

When two Val values are interpolated at a parameter t, the Hearth UI geometry shall return the same unit holding the interpolated number for matching numeric units, Auto for two Auto values and a mismatched-units error for different units.

#### Scenario: Acceptance

- **GIVEN** Px 0 and Px 10, Px 0 and Percent 10
- **WHEN** they are interpolated at t 0.5
- **THEN** the first gives Px 5 and the second a mismatched-units error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that interpolates numbers across units
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-113 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:545`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
