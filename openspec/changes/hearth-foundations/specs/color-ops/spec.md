# Hearth color operations (bevy_color)

## ADDED Requirements

### Requirement: HFD-045 Luminance adjustment

The Hearth color types shall report luminance, set a target luminance without clamping, and make a color darker or lighter by an absolute amount that is distributive, clamped at black and white, with sRGB and linear RGB working on linear luminance by mixing toward black or white.

#### Scenario: Acceptance

- **GIVEN** linear RGB (0.5, 0.5, 0.5)
- **WHEN** darker(0.1) is applied twice and compared with darker(0.2), and with_luminance(2.0) is applied
- **THEN** the two darker results are equal within 1e-5 and with_luminance gives a luminance of 2.0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that clamps with_luminance at 1.0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-045 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/color_ops.rs:6`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-046 Mix and gray

The Hearth color types shall mix two colors of one space by linear interpolation of the components with hue components taken along the shortest arc, and build a gray of lightness l as black mixed with white by l.

#### Scenario: Acceptance

- **GIVEN** the Hsla hues 350 and 10
- **WHEN** mix at 0.5 is applied, and Srgba gray(0.5) is built
- **THEN** the mixed hue is 0 and the gray is (0.5, 0.5, 0.5, 1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that mixes hue across the long arc
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-046 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/color_ops.rs:34`, `crates/bevy_color/src/color_ops.rs:47`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-047 Alpha hue and saturation access

The Hearth color types shall read, replace and set alpha and report full transparency at alpha 0, read and replace hue with rotate_hue adding degrees wrapped into 0 to 360, and read and replace saturation in the spaces that have it.

#### Scenario: Acceptance

- **GIVEN** Hsla with hue 350
- **WHEN** rotate_hue(20) is applied
- **THEN** the hue is 10

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the rotated hue at 370
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-047 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/color_ops.rs:60`, `crates/bevy_color/src/color_ops.rs:96`, `crates/bevy_color/src/color_ops.rs:117`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-048 Component arrays and packed bytes

The Hearth color types shall convert to and from arrays of four or three float components in field order, and convert the RGB types to and from arrays of four or three 8-bit channels with rounding and clamping to 0 to 255.

#### Scenario: Acceptance

- **GIVEN** sRGB (1, 0.5, 0, 1)
- **WHEN** to_f32_array and to_u8_array are called
- **THEN** the results are [1, 0.5, 0, 1] and [255, 128, 0, 255]

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that truncates 127.5 to 127
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-048 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/color_ops.rs:129`, `crates/bevy_color/src/color_ops.rs:149`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-049 Euclidean color distance

The Hearth color types shall compute the Euclidean distance and squared distance between two colors over their color components, ignoring alpha.

#### Scenario: Acceptance

- **GIVEN** sRGB white and black with alphas 1 and 0
- **WHEN** distance is computed
- **THEN** the result is 1.7320508

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that includes the alpha channel in the distance
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-049 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/color_difference.rs:7`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-050 Color ranges and curves

The Hearth color library shall sample a color range at a factor clamped to 0 to 1 by mixing start and end, and build a color curve from at least one color over the domain 0 to n minus 1 that mixes neighbouring colors and clamps samples outside the domain.

#### Scenario: Acceptance

- **GIVEN** the range red to blue and the curve over red, green and blue
- **WHEN** the range is sampled at -0.5 and the curve at 1.5 and 5
- **THEN** the range gives red, the curve gives the mix of green and blue at 0.5 and blue

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that extrapolates the range beyond the end color
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-050 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/color_gradient.rs:12`, `crates/bevy_color/src/color_gradient.rs:43`, `crates/bevy_color/src/color_range.rs:10`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
