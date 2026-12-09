# Hearth color spaces and conversions (bevy_color)

## ADDED Requirements

### Requirement: HFD-026 Color enum constructors and constants

The Hearth color enum shall hold one value in any of the thirteen supported color spaces, provide a constructor for each space with and without alpha, sRGB constructors from float arrays, 8-bit channels and packed 32-bit integers, conversions to linear RGB and sRGB, and the WHITE, BLACK and NONE constants.

#### Scenario: Acceptance

- **GIVEN** no color
- **WHEN** Color srgb_u8(255, 0, 0), Color hsl(0, 1, 0.5) and Color NONE are built and converted to sRGB
- **THEN** the first two equal sRGB (1, 0, 0, 1) within 1e-5 and NONE has alpha 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that builds srgb_u8 without dividing by 255
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-026 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/color.rs:57`, `crates/bevy_color/src/color.rs:90`, `crates/bevy_color/src/color.rs:95`, `crates/bevy_color/src/color.rs:107`, `crates/bevy_color/src/color.rs:123`, `crates/bevy_color/src/color.rs:136`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-027 Color operations act in the stored space

When mix, luminance, hue, saturation or alpha operations are applied to a color enum value, the Hearth color enum shall convert the other operand into the space of the stored value, apply the operation in that space and keep the stored space.

#### Scenario: Acceptance

- **GIVEN** a color enum holding Hsla red and a second color holding sRGB blue
- **WHEN** mix at 0.5 is applied
- **THEN** the result is still an Hsla value with hue 300 by the shortest arc

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the result in the space of the second operand
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-027 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/interpolate.rs:10`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-028 Srgba components and conversions

The Hearth Srgba color shall store gamma-encoded sRGB with red, green, blue and alpha, construct with new and with the alpha 1 shorthand, replace single components with with_red, with_green and with_blue, and convert to and from sRGB and linear RGB so that every reference test color round-trips within 1e-3 per component.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 0, 0)
- **WHEN** it is converted to Srgba and back
- **THEN** the Srgba value has red, green 0, blue 0 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps two components in the Srgba conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-028 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/srgba.rs:30`, `crates/bevy_color/src/srgba.rs:51`, `crates/bevy_color/src/srgba.rs:55`, `crates/bevy_color/src/srgba.rs:58`, `crates/bevy_color/src/srgba.rs:61`, `crates/bevy_color/src/srgba.rs:64`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-029 LinearRgba components and conversions

The Hearth LinearRgba color shall store linear RGB with red, green, blue and alpha, construct with new and with the alpha 1 shorthand, replace single components with with_red, with_green and with_blue, and convert to and from sRGB and linear RGB so that every reference test color round-trips within 1e-3 per component.

#### Scenario: Acceptance

- **GIVEN** the sRGB color linear rgb(1, 0, 0)
- **WHEN** it is converted to LinearRgba and back
- **THEN** the LinearRgba value has sRGB red (1, 0, 0) within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps two components in the LinearRgba conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-029 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/linear_rgba.rs:29`, `crates/bevy_color/src/linear_rgba.rs:106`, `crates/bevy_color/src/linear_rgba.rs:122`, `crates/bevy_color/src/linear_rgba.rs:132`, `crates/bevy_color/src/linear_rgba.rs:137`, `crates/bevy_color/src/linear_rgba.rs:142`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-030 Hsla components and conversions

The Hearth Hsla color shall store hue in degrees, saturation, lightness and alpha, construct with new and with the alpha 1 shorthand, replace single components with with_saturation and with_lightness, and convert to and from sRGB and linear RGB so that every reference test color round-trips within 1e-3 per component.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 0, 0)
- **WHEN** it is converted to Hsla and back
- **THEN** the Hsla value has hue 0, saturation 1, lightness 0.5 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps two components in the Hsla conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-030 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/hsla.rs:26`, `crates/bevy_color/src/hsla.rs:48`, `crates/bevy_color/src/hsla.rs:64`, `crates/bevy_color/src/hsla.rs:69`, `crates/bevy_color/src/hsla.rs:74`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-031 Hsva components and conversions

The Hearth Hsva color shall store hue in degrees, saturation, value and alpha, construct with new and with the alpha 1 shorthand, replace single components with with_saturation and with_value, and convert to and from sRGB and linear RGB so that every reference test color round-trips within 1e-3 per component.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 0, 0)
- **WHEN** it is converted to Hsva and back
- **THEN** the Hsva value has hue 0, saturation 1, value 1 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps two components in the Hsva conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-031 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/hsva.rs:26`, `crates/bevy_color/src/hsva.rs:48`, `crates/bevy_color/src/hsva.rs:64`, `crates/bevy_color/src/hsva.rs:69`, `crates/bevy_color/src/hsva.rs:74`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-032 Hwba components and conversions

The Hearth Hwba color shall store hue in degrees, whiteness, blackness and alpha, construct with new and with the alpha 1 shorthand, replace single components with with_whiteness and with_blackness, and convert to and from sRGB and linear RGB so that every reference test color round-trips within 1e-3 per component.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 0, 0)
- **WHEN** it is converted to Hwba and back
- **THEN** the Hwba value has hue 0, whiteness 0, blackness 0 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps two components in the Hwba conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-032 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/hwba.rs:29`, `crates/bevy_color/src/hwba.rs:51`, `crates/bevy_color/src/hwba.rs:67`, `crates/bevy_color/src/hwba.rs:72`, `crates/bevy_color/src/hwba.rs:77`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-033 Laba components and conversions

The Hearth Laba color shall store CIE Lab lightness, a, b and alpha with the CIE epsilon and kappa constants, construct with new and with the alpha 1 shorthand, replace single components with with_lightness, and convert to and from sRGB and linear RGB so that every reference test color round-trips within 1e-3 per component.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 1, 1)
- **WHEN** it is converted to Laba and back
- **THEN** the Laba value has lightness 1, a 0, b 0 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps two components in the Laba conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-033 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/laba.rs:25`, `crates/bevy_color/src/laba.rs:49`, `crates/bevy_color/src/laba.rs:65`, `crates/bevy_color/src/laba.rs:75`, `crates/bevy_color/src/laba.rs:82`, `crates/bevy_color/src/laba.rs:87`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-034 Lcha components and conversions

The Hearth Lcha color shall store CIE LCh lightness, chroma, hue in degrees and alpha, construct with new and with the alpha 1 shorthand, replace single components with with_chroma and with_lightness, and convert to and from sRGB and linear RGB so that every reference test color round-trips within 1e-3 per component.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 1, 1)
- **WHEN** it is converted to Lcha and back
- **THEN** the Lcha value has lightness 1, chroma 0 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps two components in the Lcha conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-034 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/lcha.rs:25`, `crates/bevy_color/src/lcha.rs:47`, `crates/bevy_color/src/lcha.rs:63`, `crates/bevy_color/src/lcha.rs:73`, `crates/bevy_color/src/lcha.rs:78`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-035 Oklaba components and conversions

The Hearth Oklaba color shall store Oklab lightness, a, b and alpha, construct with new and with the alpha 1 shorthand, replace single components with with_lightness, with_a and with_b, and convert to and from sRGB and linear RGB so that every reference test color round-trips within 1e-3 per component.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 1, 1)
- **WHEN** it is converted to Oklaba and back
- **THEN** the Oklaba value has lightness 1, a 0, b 0 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps two components in the Oklaba conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-035 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/oklaba.rs:26`, `crates/bevy_color/src/oklaba.rs:50`, `crates/bevy_color/src/oklaba.rs:66`, `crates/bevy_color/src/oklaba.rs:76`, `crates/bevy_color/src/oklaba.rs:81`, `crates/bevy_color/src/oklaba.rs:86`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-036 Oklcha components and conversions

The Hearth Oklcha color shall store Oklch lightness, chroma, hue in degrees and alpha, construct with new and with the alpha 1 shorthand, replace single components with with_lightness and with_chroma, and convert to and from sRGB and linear RGB so that every reference test color round-trips within 1e-3 per component.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 1, 1)
- **WHEN** it is converted to Oklcha and back
- **THEN** the Oklcha value has lightness 1, chroma 0 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps two components in the Oklcha conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-036 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/oklcha.rs:25`, `crates/bevy_color/src/oklcha.rs:47`, `crates/bevy_color/src/oklcha.rs:63`, `crates/bevy_color/src/oklcha.rs:68`, `crates/bevy_color/src/oklcha.rs:73`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-037 Okhsla components and conversions

The Hearth Okhsla color shall store Okhsl hue, saturation, lightness and alpha, construct with new and with the alpha 1 shorthand, replace single components with with_saturation and with_lightness, and convert to and from sRGB and linear RGB so that every reference test color round-trips within 1e-3 per component.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 1, 1)
- **WHEN** it is converted to Okhsla and back
- **THEN** the Okhsla value has saturation 0, lightness 1 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps two components in the Okhsla conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-037 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/okhsla.rs:31`, `crates/bevy_color/src/okhsla.rs:55`, `crates/bevy_color/src/okhsla.rs:71`, `crates/bevy_color/src/okhsla.rs:76`, `crates/bevy_color/src/okhsla.rs:81`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-038 Okhsva components and conversions

The Hearth Okhsva color shall store Okhsv hue, saturation, value and alpha, construct with new and with the alpha 1 shorthand, replace single components with with_saturation and with_value, and convert to and from sRGB and linear RGB so that every reference test color round-trips within 1e-3 per component.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 1, 1)
- **WHEN** it is converted to Okhsva and back
- **THEN** the Okhsva value has saturation 0, value 1 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps two components in the Okhsva conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-038 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/okhsva.rs:31`, `crates/bevy_color/src/okhsva.rs:53`, `crates/bevy_color/src/okhsva.rs:69`, `crates/bevy_color/src/okhsva.rs:74`, `crates/bevy_color/src/okhsva.rs:79`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-039 Okhwba components and conversions

The Hearth Okhwba color shall store Okhwb hue, whiteness, blackness and alpha, construct with new and with the alpha 1 shorthand, replace single components with with_whiteness and with_blackness, and convert to and from sRGB and linear RGB so that every reference test color round-trips within 1e-3 per component.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 1, 1)
- **WHEN** it is converted to Okhwba and back
- **THEN** the Okhwba value has whiteness 1, blackness 0 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps two components in the Okhwba conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-039 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/okhwba.rs:26`, `crates/bevy_color/src/okhwba.rs:48`, `crates/bevy_color/src/okhwba.rs:64`, `crates/bevy_color/src/okhwba.rs:69`, `crates/bevy_color/src/okhwba.rs:74`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-040 Xyza components and conversions

The Hearth Xyza color shall store CIE XYZ x, y, z and alpha under the D65 white point, construct with new and with the alpha 1 shorthand, replace single components with with_x, with_y and with_z, and convert to and from sRGB and linear RGB so that every reference test color round-trips within 1e-3 per component.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 1, 1)
- **WHEN** it is converted to Xyza and back
- **THEN** the Xyza value has x 0.95047, y 1.0, z 1.08883 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps two components in the Xyza conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-040 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/xyza.rs:27`, `crates/bevy_color/src/xyza.rs:51`, `crates/bevy_color/src/xyza.rs:62`, `crates/bevy_color/src/xyza.rs:72`, `crates/bevy_color/src/xyza.rs:77`, `crates/bevy_color/src/xyza.rs:82`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-041 Hex and byte sRGB encodings

The Hearth sRGB color shall parse hex strings of 3, 4, 6 or 8 digits with an optional leading hash, return a length error for any other length and a parse error for non-hex digits, format to upper-case hex without alpha for alpha 255 and with alpha otherwise, and build from 8-bit channels divided by 255.

#### Scenario: Acceptance

- **GIVEN** the strings "#f80", "ff8800cc", "#ff" and "yyy"
- **WHEN** hex parses each and to_hex formats the second result
- **THEN** the first gives (1, 0.53333336, 0, 1), the second formats as "#FF8800CC", the third gives the length error and the fourth the parse error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts a five digit hex string
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-041 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/srgba.rs:129`, `crates/bevy_color/src/srgba.rs:167`, `crates/bevy_color/src/srgba.rs:184`, `crates/bevy_color/src/srgba.rs:200`, `crates/bevy_color/src/srgba.rs:434`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-042 Srgb transfer function

The Hearth sRGB color shall map gamma-encoded values to linear with value over 12.92 at or below 0.04045 and ((value plus 0.055) over 1.055) to the power 2.4 above it, apply the exact inverse, and pass values at or below 0 through unchanged.

#### Scenario: Acceptance

- **GIVEN** the encoded values 0.5, 0.04 and -0.2
- **WHEN** gamma_function is applied
- **THEN** the results are 0.21404114, 0.0030959751 and -0.2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses a pure power 2.2 curve
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-042 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/srgba.rs:205`, `crates/bevy_color/src/srgba.rs:217`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-043 Linear RGB packing and constants

The Hearth linear RGB color shall pack its channels into a 32-bit integer with red in the least significant byte and alpha in the most significant byte after scaling to 8 bits, and provide the BLACK, WHITE, NONE, RED, GREEN, BLUE and NAN constants.

#### Scenario: Acceptance

- **GIVEN** the linear color (1, 0, 0, 1)
- **WHEN** as_u32 is called
- **THEN** the result is 0xFF0000FF

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that packs alpha into the least significant byte
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-043 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/linear_rgba.rs:46`, `crates/bevy_color/src/linear_rgba.rs:54`, `crates/bevy_color/src/linear_rgba.rs:62`, `crates/bevy_color/src/linear_rgba.rs:70`, `crates/bevy_color/src/linear_rgba.rs:78`, `crates/bevy_color/src/linear_rgba.rs:86`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-044 Dispersed hue sequence

The Hearth hue-based colors shall offer sequential_dispersed, which maps an index to a hue equal to the index times 2654435769 wrapping in 32 bits, scaled by 360 over the largest 32-bit value, so consecutive indices give well separated hues.

#### Scenario: Acceptance

- **GIVEN** the indices 0 and 1
- **WHEN** Hsla sequential_dispersed is called
- **THEN** index 0 has hue 0 and index 1 has hue 222.49225 within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that multiplies the index by 360 without the golden ratio constant
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-044 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/hsla.rs:95`, `crates/bevy_color/src/lcha.rs:99`, `crates/bevy_color/src/okhsla.rs:102`, `crates/bevy_color/src/oklcha.rs:94`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
