# Hearth color operations (bevy_color)

## ADDED Requirements

### Requirement: HFD-045 Luminance adjustment

The Hearth color types shall report luminance (0.2126 R + 0.7152 G + 0.0722 B in linear RGB, else the lightness or Y component), set a target luminance unclamped (linear RGB scales R, G, B by target over current; sRGB does so in linear RGB after decoding the target with the sRGB curve), and darken or lighten by an absolute amount: RGB clamps the target luminance to 0 to 1 and mixes toward black or white in linear RGB, other spaces floor lightness at 0 and cap it at 1.

#### Scenario: Acceptance

- **GIVEN** linear RGB (0.5, 0.5, 0.5), linear RGB (0.4, 0.5, 0.6, 1) and sRGB (0.4, 0.5, 0.6, 1), and Hsla with lightness 0.95
- **WHEN** with_luminance(2.0) is applied to the gray, darker(0.1) twice is compared with darker(0.2) and lighter(0.1) twice with lighter(0.2) on both colors, and lighter(0.5) is applied to the Hsla
- **THEN** with_luminance gives (2.0, 2.0, 2.0) within 1e-4 with luminance 2.0, each pair of darker or lighter results has squared distance below 1e-4, and the Hsla lightness is 1.0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that clamps with_luminance at 1.0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-045 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/color_ops.rs:6`, `crates/bevy_color/src/linear_rgba.rs:147`, `crates/bevy_color/src/linear_rgba.rs:175`, `crates/bevy_color/src/srgba.rs:236`, `crates/bevy_color/src/hsla.rs:186`, `crates/bevy_color/src/oklaba.rs:132`, `crates/bevy_color/src/xyza.rs:113`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-046 Mix and gray

The Hearth color types shall mix two colors of one space as self times (1 - factor) plus other times factor for every component including alpha, with hue components interpolated along the shortest arc and wrapped into 0 to 360, and build a gray of lightness l as the space's black mixed with its white by l.

#### Scenario: Acceptance

- **GIVEN** Hsla colors with hues 10, 20 and 350 at saturation 0.5, lightness 0.5 and alpha 1
- **WHEN** hue 10 is mixed with 350 at 0.25, 0.5 and 0.75, hue 20 is mixed with 10 at 0.25, and Srgba gray(0.5), gray(0.0) and gray(1.0) are built
- **THEN** the mixed hues are 5, 0 and 355 and 17.5 within 0.001, Srgba gray(0.5) is (0.5, 0.5, 0.5, 1), gray(0.0) equals BLACK and gray(1.0) equals WHITE

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that mixes hue across the long arc
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-046 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/color_ops.rs:34`, `crates/bevy_color/src/color_ops.rs:47`, `crates/bevy_color/src/color_ops.rs:54`, `crates/bevy_color/src/color_ops.rs:163`, `crates/bevy_color/src/hsla.rs:114`, `crates/bevy_color/src/srgba.rs:264`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-047 Alpha hue and saturation access

The Hearth color types shall read, replace and set alpha, report full transparency for alpha at most 0 and full opacity for alpha at least 1, read, replace and set hue in the hue-based spaces with rotate_hue returning the hue plus the degrees under Euclidean remainder 360 (a result in 0 to 360 excluding 360), and read, replace and set saturation in the spaces that have it, with the Color enum going through Hsla or Okhsva for spaces without a native saturation.

#### Scenario: Acceptance

- **GIVEN** Hsla (180, 1, 0.5) and Hsla with hue 350
- **WHEN** rotate_hue is applied with 90, -90, 180, -180, 0, 360 and -360 to the first, and with 20 to the second
- **THEN** the hues are 270, 90, 0, 0, 180, 180 and 180, and 10

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the rotated hue at 370
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-047 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/color_ops.rs:60`, `crates/bevy_color/src/color_ops.rs:71`, `crates/bevy_color/src/color_ops.rs:96`, `crates/bevy_color/src/color_ops.rs:107`, `crates/bevy_color/src/color_ops.rs:117`, `crates/bevy_color/src/hsla.rs:149`, `crates/bevy_color/src/color.rs:1080`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-048 Component arrays and packed bytes

The Hearth color types shall convert to and from arrays and vectors of four or three float components in field order, with alpha 1.0 for colors built from three components, and convert sRGB and linear RGB to 8-bit channels by clamping each component to 0 to 1, multiplying by 255 and rounding half away from zero, and from 8-bit channels by dividing by 255.

#### Scenario: Acceptance

- **GIVEN** sRGB (1, 0.5, 0, 1) and linear RGB (0, 100, -100)
- **WHEN** to_f32_array and to_u8_array are called on the first, to_u8_array_no_alpha on the second, and from_u8_array_no_alpha([255, 255, 0]) is called
- **THEN** the results are [1, 0.5, 0, 1], [255, 128, 0, 255], [0, 255, 0], and (1, 1, 0, 1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that truncates 127.5 to 127
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-048 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/color_ops.rs:129`, `crates/bevy_color/src/color_ops.rs:149`, `crates/bevy_color/src/srgba.rs:309`, `crates/bevy_color/src/srgba.rs:363`, `crates/bevy_color/src/linear_rgba.rs:314`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-049 Euclidean color distance

The Hearth color types shall compute, for sRGB, linear RGB, Oklab, Oklch and Color, the squared distance as the sum of squared differences of the three color components ignoring alpha and the distance as its square root, with Color converting the other color into its own space for sRGB, linear RGB, Oklab and Oklch and converting both colors to Oklch for the other spaces.

#### Scenario: Acceptance

- **GIVEN** sRGB black (0, 0, 0, 1), sRGB white (1, 1, 1, 0) and sRGB red (1, 0, 0, 1)
- **WHEN** distance_squared and distance are computed from black to white and from black to red
- **THEN** the results are 3.0 and 1.7320508 for white and 1.0 and 1.0 for red

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that includes the alpha channel in the distance
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-049 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/color_difference.rs:7`, `crates/bevy_color/src/srgba.rs:294`, `crates/bevy_color/src/linear_rgba.rs:250`, `crates/bevy_color/src/oklaba.rs:161`, `crates/bevy_color/src/oklcha.rs:194`, `crates/bevy_color/src/color.rs:1150`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-050 Color ranges and curves

The Hearth color library shall sample a color range at a factor clamped to 0 to 1 by mixing start and end, and build a color curve from at least two colors (a not-enough-samples error for fewer) over the domain 0 to n minus 1 that gives color i at t equal to i, mixes neighbouring colors by the fractional position between them, returns none for t outside the domain, and clamps t to the domain in clamped sampling.

#### Scenario: Acceptance

- **GIVEN** the range basic RED to basic BLUE and the curve over basic RED, LIME and BLUE
- **WHEN** the range is sampled at -0.5, 0.5 and 1.5, the curve is built from RED alone, and the curve is sampled at 1.5 and 2.1 and sampled with clamping at 5
- **THEN** the range gives RED, (0.5, 0, 0.5, 1) and BLUE, the single-color curve is an error, the curve domain is 0 to 2, sample(1.5) is (0, 0.5, 0.5, 1), sample(2.1) is none and the clamped sample is BLUE

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that extrapolates the range beyond the end color
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-050 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/color_gradient.rs:12`, `crates/bevy_color/src/color_gradient.rs:43`, `crates/bevy_color/src/color_gradient.rs:64`, `crates/bevy_color/src/color_range.rs:10`, `crates/bevy_color/src/color_range.rs:17`, `crates/bevy_curve/src/cores.rs:161`, `crates/bevy_curve/src/cores.rs:239`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
