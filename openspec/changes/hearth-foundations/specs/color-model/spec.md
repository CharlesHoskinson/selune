# Hearth color spaces and conversions (bevy_color)

## ADDED Requirements

### Requirement: HFD-026 Color enum constructors and constants

The Hearth color enum shall hold one value in any of thirteen spaces (Srgba, LinearRgba, Hsla, Hsva, Hwba, Laba, Lcha, Oklaba, Oklcha, Xyza, Okhsla, Okhsva, Okhwba), store constructor components unconverted with alpha 1 for the alpha-less forms, build sRGB from float arrays, 8-bit channels over 255 and packed 0xRRGGBB or 0xRRGGBBAA integers, convert to linear RGB and sRGB, and define WHITE, BLACK and NONE (alpha 0) as linear RGB values.

#### Scenario: Acceptance

- **GIVEN** no color
- **WHEN** Color srgb_u8(255, 0, 0), Color hsl(0, 1, 0.5) and Color NONE are built and converted to sRGB
- **THEN** the first two equal sRGB (1, 0, 0, 1) within 1e-5, the second is still held as an Hsla value (0, 1, 0.5, 1) before conversion, and NONE converts to (0, 0, 0, 0)

#### Scenario: Packed integers

- **GIVEN** the integers 0xff8000 and 0xff000080
- **WHEN** Color srgb_u32 is applied to the first and Color srgba_u32 to the second
- **THEN** the first holds sRGB (1, 0.5019608, 0, 1) and the second holds sRGB (1, 0, 0, 0.5019608), each within 1e-6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that builds srgb_u8 without dividing by 255
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-026 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/color.rs:57`, `crates/bevy_color/src/color.rs:90`, `crates/bevy_color/src/color.rs:95`, `crates/bevy_color/src/color.rs:107`, `crates/bevy_color/src/color.rs:123`, `crates/bevy_color/src/color.rs:136`, `crates/bevy_color/src/color.rs:153`, `crates/bevy_color/src/color.rs:169`, `crates/bevy_color/src/color.rs:189`, `crates/bevy_color/src/color.rs:208`, `crates/bevy_color/src/color.rs:258`, `crates/bevy_color/src/color.rs:609`, `crates/bevy_color/src/color.rs:615`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-027 Color operations act in the stored space

The Hearth color model shall keep the receiver space for color enum mix, luminance, hue and saturation operations, converting the mix operand into the stored space and routing hue and luminance through Oklcha and saturation through Hsla (Okhsva for Okhwba) for spaces lacking that component, interpolate color enum values stably by mixing for two values of the same space and return the mismatched units error for values of different spaces, and interpolate Srgba, LinearRgba, Xyza, Laba, Oklaba and Okhsla values stably by componentwise linear interpolation of all four channels (Okhsla hue included, without wrapping).

#### Scenario: Acceptance

- **GIVEN** a color enum holding Hsla red (0, 1, 0.5, 1) and a second color holding sRGB blue
- **WHEN** mix at 0.5 is applied
- **THEN** the result is still an Hsla value with hue 300 (shortest arc from 0 to 240), saturation 1, lightness 0.5 and alpha 1 within 1e-3

#### Scenario: Stable interpolation

- **GIVEN** the BLACK and WHITE constants of Srgba, LinearRgba, Laba, Xyza and Oklaba
- **WHEN** interpolate_stable is applied from BLACK to WHITE at 0.5
- **THEN** Srgba and LinearRgba give (0.5, 0.5, 0.5, 1), Laba gives (0.5, 0, 0, 1), and Xyza and Oklaba give their gray(0.5) values

#### Scenario: Enum and Okhsla stable interpolation

- **GIVEN** the color enum values srgb(0, 0, 0) and WHITE (a linear RGB value), and the Okhsla values (350, 0, 0.5, 1) and (10, 0, 0.5, 1)
- **WHEN** try_interpolate_stable is applied to the enum pair at 0.5 and interpolate_stable to the Okhsla pair at 0.5
- **THEN** the enum pair returns the mismatched units error and the Okhsla result has hue 180 (not 0), saturation 0, lightness 0.5 and alpha 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the mix result in the space of the second operand
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-027 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/color.rs:948`, `crates/bevy_color/src/color.rs:1034`, `crates/bevy_color/src/color.rs:1080`, `crates/bevy_color/src/color.rs:1126`, `crates/bevy_color/src/lib.rs:290`, `crates/bevy_color/src/interpolate.rs:10`, `crates/bevy_color/src/color.rs:1170`, `crates/bevy_color/src/okhsla.rs:44`.

Known Bevy quirk: Okhsla takes the componentwise stable interpolation, so its hue is lerped linearly without the shortest-arc wrap that its mix uses, `crates/bevy_color/src/okhsla.rs:44`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-028 Srgba components and conversions

The Hearth Srgba color shall store gamma-encoded sRGB red, green, blue and alpha, construct with new and with rgb at alpha 1, replace single channels with with_red, with_green and with_blue, provide the BLACK, WHITE, RED, GREEN and BLUE constants at alpha 1 and NONE as black with alpha 0, and convert to and from linear RGB by applying the sRGB transfer functions to red, green and blue while copying alpha.

#### Scenario: Acceptance

- **GIVEN** the Srgba value new(0, 0.5, 1, 1) and the constant RED
- **WHEN** the first is converted to linear RGB and back, and RED with_green(0.5) is built
- **THEN** the linear value is (0, 0.2140, 1, 1) within 1e-4 with red and alpha exact, the round trip returns (0, 0.5, 1, 1) within 1e-4, and RED with_green(0.5) is (1, 0.5, 0, 1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps the green and blue channels in the Srgba to linear conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-028 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/srgba.rs:30`, `crates/bevy_color/src/srgba.rs:51`, `crates/bevy_color/src/srgba.rs:55`, `crates/bevy_color/src/srgba.rs:58`, `crates/bevy_color/src/srgba.rs:61`, `crates/bevy_color/src/srgba.rs:64`, `crates/bevy_color/src/srgba.rs:67`, `crates/bevy_color/src/srgba.rs:77`, `crates/bevy_color/src/srgba.rs:93`, `crates/bevy_color/src/srgba.rs:103`, `crates/bevy_color/src/srgba.rs:108`, `crates/bevy_color/src/srgba.rs:113`, `crates/bevy_color/src/srgba.rs:382`, `crates/bevy_color/src/srgba.rs:394`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-029 LinearRgba components and conversions

The Hearth LinearRgba color shall store linear red, green, blue and alpha, construct with new and with rgb at alpha 1, replace single channels with with_red, with_green and with_blue, and convert to and from sRGB by applying the sRGB transfer functions to red, green and blue while copying alpha.

#### Scenario: Acceptance

- **GIVEN** the LinearRgba value rgb(1, 0, 0)
- **WHEN** with_green(0.5) is applied and the result is converted to Srgba and back
- **THEN** the LinearRgba value is (1, 0.5, 0, 1), the Srgba value is (1, 0.7353570, 0, 1) within 1e-5, and the round trip returns (1, 0.5, 0, 1) within 1e-5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps two channels in the LinearRgba to sRGB conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-029 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/linear_rgba.rs:29`, `crates/bevy_color/src/linear_rgba.rs:106`, `crates/bevy_color/src/linear_rgba.rs:122`, `crates/bevy_color/src/linear_rgba.rs:132`, `crates/bevy_color/src/linear_rgba.rs:137`, `crates/bevy_color/src/linear_rgba.rs:142`, `crates/bevy_color/src/srgba.rs:382`, `crates/bevy_color/src/srgba.rs:394`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-030 Hsla components and conversions

The Hearth Hsla color shall store hue in degrees, saturation, lightness and alpha, construct with new and hsl (alpha 1), replace components with with_saturation and with_lightness, and convert to and from sRGB and linear RGB through Hsva, giving saturation 0 for a derived lightness of exactly 0 or 1 and Hsva saturation 0 for a derived value of exactly 0, within the tolerances of the reference-color scenario.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 0, 0)
- **WHEN** it is converted to Hsla and back
- **THEN** the Hsla value has hue 0, saturation 1, lightness 0.5 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Reference colors

- **GIVEN** each Bevy reference test color and the Hsla value (0.5, 0.5, 0.5, 1)
- **WHEN** the reference Hsla is converted to sRGB, the reference sRGB to Hsla, and the Hsla value round-trips through sRGB and linear RGB
- **THEN** the sRGB result is within distance 1e-6, the Hsla components are within 1e-3 except saturation for the white-minus-epsilon color, whose result saturation is 1 within 1e-3, and both round trips match within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps saturation and lightness in the Hsla conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-030 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/hsla.rs:26`, `crates/bevy_color/src/hsla.rs:48`, `crates/bevy_color/src/hsla.rs:64`, `crates/bevy_color/src/hsla.rs:69`, `crates/bevy_color/src/hsla.rs:74`, `crates/bevy_color/src/hsla.rs:265`, `crates/bevy_color/src/hsla.rs:286`, `crates/bevy_color/src/hsla.rs:321`, `crates/bevy_color/src/hsla.rs:327`, `crates/bevy_color/src/hsla.rs:333`, `crates/bevy_color/src/hsla.rs:339`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-031 Hsva components and conversions

The Hearth Hsva color shall store hue in degrees, saturation, value and alpha, construct with new and hsv (alpha 1), replace components with with_saturation and with_value, and convert to and from sRGB and linear RGB through Hwba (whiteness (1 - saturation) times value, blackness 1 - value, and back with saturation 0 for a value of exactly 0) within the tolerances of the reference-color scenario.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 0, 0)
- **WHEN** it is converted to Hsva and back
- **THEN** the Hsva value has hue 0, saturation 1, value 1 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Reference colors

- **GIVEN** each Bevy reference test color and the Hsva value (180, 0.5, 0.5, 1)
- **WHEN** the reference Hsva is converted to sRGB, the reference sRGB to Hsva, and the Hsva value round-trips through sRGB
- **THEN** the sRGB result is within distance 1e-5 and the Hsva components and the round trip are within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps hue and saturation in the Hsva conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-031 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/hsva.rs:26`, `crates/bevy_color/src/hsva.rs:48`, `crates/bevy_color/src/hsva.rs:64`, `crates/bevy_color/src/hsva.rs:69`, `crates/bevy_color/src/hsva.rs:74`, `crates/bevy_color/src/hsva.rs:157`, `crates/bevy_color/src/hsva.rs:174`, `crates/bevy_color/src/hsva.rs:251`, `crates/bevy_color/src/hsva.rs:257`, `crates/bevy_color/src/hsva.rs:263`, `crates/bevy_color/src/hsva.rs:269`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-032 Hwba components and conversions

The Hearth Hwba color shall store hue in degrees, whiteness, blackness and alpha, construct with new and hwb (alpha 1), replace components with with_whiteness and with_blackness, convert from sRGB with whiteness as the smallest of 1 and the channels, blackness as 1 minus the largest of 0 and the channels and hue 0 for grays, and convert back by the HWB sector formula on the truncated remainder of hue by 360 divided by 60, where a negative sector index saturates to sector 0, within the tolerances of the reference-color scenario.

#### Scenario: Acceptance

- **GIVEN** the sRGB colors srgb(1, 0, 0) and srgb(0.5, 0.5, 0.5)
- **WHEN** each is converted to Hwba and back
- **THEN** red gives hue 0, whiteness 0, blackness 0, gray gives hue 0, whiteness 0.5, blackness 0.5, all within 1e-3, and both round trips return the input within 1e-3

#### Scenario: Negative hue

- **GIVEN** the Hwba values (-30, 0, 0, 1) and (330, 0, 0, 1)
- **WHEN** each is converted to sRGB
- **THEN** the first gives (1, 0.5, 0, 1) through sector 0 and the second gives (1, 0, 0.5, 1), each within 1e-6

#### Scenario: Reference colors

- **GIVEN** each Bevy reference test color and the Hwba value (0, 0.5, 0.5, 1)
- **WHEN** the reference Hwba is converted to sRGB, the reference sRGB to Hwba, and the Hwba value round-trips through sRGB
- **THEN** the sRGB result is within distance 1e-5 and the Hwba components and the round trip are within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that takes whiteness from the largest channel instead of the smallest in the sRGB to Hwba conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-032 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/hwba.rs:29`, `crates/bevy_color/src/hwba.rs:51`, `crates/bevy_color/src/hwba.rs:67`, `crates/bevy_color/src/hwba.rs:72`, `crates/bevy_color/src/hwba.rs:77`, `crates/bevy_color/src/hwba.rs:194`, `crates/bevy_color/src/hwba.rs:232`, `crates/bevy_color/src/hwba.rs:271`, `crates/bevy_color/src/hwba.rs:277`.

Known Bevy quirk: the Hwba to sRGB conversion takes hue by truncated remainder and casts the floored sector to u8 with saturation, so a negative hue is drawn in sector 0 instead of wrapping (the documented hue range is 0 to 360), `crates/bevy_color/src/hwba.rs:245`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-033 Laba components and conversions

The Hearth Laba color shall store CIE Lab lightness, a and b scaled by 1/100 and alpha, construct with new and lab (alpha 1), replace lightness with with_lightness, define CIE_EPSILON as 216/24389 and CIE_KAPPA as 24389/27, and convert to and from sRGB and linear RGB through Xyza against the D65 white point within the tolerances of the reference-color scenario.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 1, 1)
- **WHEN** it is converted to Laba and back
- **THEN** the Laba value has lightness 1, a 0, b 0 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Reference colors

- **GIVEN** each Bevy reference test color
- **WHEN** the reference Laba is converted to sRGB and linear RGB and the reference sRGB and linear RGB are converted to Laba
- **THEN** the RGB results are within distance 1e-4, lightness and alpha are within 1e-3, a is within 0.1 for lightness above 0.01, and b is within 1.7 for lightness and a above 0.01

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps lightness and a in the Laba conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-033 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/laba.rs:25`, `crates/bevy_color/src/laba.rs:49`, `crates/bevy_color/src/laba.rs:65`, `crates/bevy_color/src/laba.rs:75`, `crates/bevy_color/src/laba.rs:82`, `crates/bevy_color/src/laba.rs:87`, `crates/bevy_color/src/laba.rs:214`, `crates/bevy_color/src/laba.rs:262`, `crates/bevy_color/src/laba.rs:293`, `crates/bevy_color/src/laba.rs:299`, `crates/bevy_color/src/laba.rs:305`, `crates/bevy_color/src/laba.rs:311`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-034 Lcha components and conversions

The Hearth Lcha color shall store CIE LCh lightness, chroma, hue in degrees and alpha, construct with new and lch (alpha 1), replace components with with_chroma and with_lightness, convert from Laba with chroma as the unclamped hypotenuse of a and b and hue as atan2(b, a) in degrees shifted into 0 to 360, and convert back by chroma times cos and sin of hue, within the tolerances of the reference-color scenario.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 1, 1)
- **WHEN** it is converted to Lcha and back
- **THEN** the Lcha value has lightness 1, chroma 0 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Wide gamut chroma

- **GIVEN** the Laba value (0.8, 1.5, -1.2, 1)
- **WHEN** it is converted to Lcha and back to Laba
- **THEN** the Lcha chroma exceeds 1.9 and the round trip returns lightness, a and b within 1e-4

#### Scenario: Reference colors

- **GIVEN** each Bevy reference test color
- **WHEN** the reference Lcha is converted to sRGB and linear RGB and the reference sRGB and linear RGB are converted to Lcha
- **THEN** the RGB results are within distance 1e-4, lightness and alpha are within 1e-3, chroma is within 0.1 for lightness above 0.01, and hue is within 1.7 degrees for lightness and chroma above 0.01

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps lightness and chroma in the Lcha conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-034 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/lcha.rs:25`, `crates/bevy_color/src/lcha.rs:47`, `crates/bevy_color/src/lcha.rs:63`, `crates/bevy_color/src/lcha.rs:73`, `crates/bevy_color/src/lcha.rs:78`, `crates/bevy_color/src/lcha.rs:253`, `crates/bevy_color/src/lcha.rs:272`, `crates/bevy_color/src/lcha.rs:292`, `crates/bevy_color/src/lcha.rs:298`, `crates/bevy_color/src/lcha.rs:304`, `crates/bevy_color/src/lcha.rs:310`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-035 Oklaba components and conversions

The Hearth Oklaba color shall store Oklab lightness, a, b and alpha, construct with new and lab (alpha 1), replace components with with_lightness, with_a and with_b, and convert to and from linear RGB with the Oklab matrices and cube roots, and through linear RGB to and from sRGB, within the tolerances of the reference-color scenario.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 1, 1)
- **WHEN** it is converted to Oklaba and back
- **THEN** the Oklaba value has lightness 1, a 0, b 0 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Reference colors

- **GIVEN** each Bevy reference test color and the Oklaba value (0.5, 0.5, 0.5, 1)
- **WHEN** the reference Oklaba is converted to sRGB, the reference sRGB to Oklaba, and the Oklaba value round-trips through sRGB and linear RGB
- **THEN** the sRGB and Oklaba results are each within distance 1e-4 and the round trips are within 1e-3 per component

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps lightness and a in the Oklaba conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-035 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/oklaba.rs:26`, `crates/bevy_color/src/oklaba.rs:50`, `crates/bevy_color/src/oklaba.rs:66`, `crates/bevy_color/src/oklaba.rs:76`, `crates/bevy_color/src/oklaba.rs:81`, `crates/bevy_color/src/oklaba.rs:86`, `crates/bevy_color/src/oklaba.rs:236`, `crates/bevy_color/src/oklaba.rs:259`, `crates/bevy_color/src/oklaba.rs:341`, `crates/bevy_color/src/oklaba.rs:347`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-036 Oklcha components and conversions

The Hearth Oklcha color shall store Oklch lightness, chroma, hue in degrees and alpha, construct with new and lch (alpha 1), replace components with with_lightness and with_chroma, and convert to and from sRGB and linear RGB through Oklaba within the tolerances of the reference-color scenario.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 1, 1)
- **WHEN** it is converted to Oklcha and back
- **THEN** the Oklcha value has lightness 1, chroma 0 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Reference colors

- **GIVEN** each Bevy reference test color, the Oklcha value (0.5, 0.5, 180, 1) and the Oklcha value (0.5, 0.5, 0.5, 1)
- **WHEN** the reference Oklcha is converted to sRGB, the reference sRGB to Oklcha, the first value round-trips through sRGB and the second through linear RGB
- **THEN** the sRGB and Oklcha results are each within distance 1e-4 and the round trips are within 1e-3 per component

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps lightness and chroma in the Oklcha conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-036 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/oklcha.rs:25`, `crates/bevy_color/src/oklcha.rs:47`, `crates/bevy_color/src/oklcha.rs:63`, `crates/bevy_color/src/oklcha.rs:68`, `crates/bevy_color/src/oklcha.rs:73`, `crates/bevy_color/src/oklcha.rs:257`, `crates/bevy_color/src/oklcha.rs:275`, `crates/bevy_color/src/oklcha.rs:355`, `crates/bevy_color/src/oklcha.rs:361`, `crates/bevy_color/src/oklcha.rs:367`, `crates/bevy_color/src/oklcha.rs:373`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-037 Okhsla components and conversions

The Hearth Okhsla color shall store Okhsl hue in degrees, saturation, lightness and alpha, construct with new and hsl (alpha 1), replace components with with_saturation and with_lightness, and convert to and from Oklaba by the Okhsl transform, giving hue, saturation and lightness (0, 0, 1) for Oklab lightness at least 1, (0, 0, 0) for Oklab lightness at most 0 and (0, 0, toe of the lightness) for zero chroma, and giving the Oklab value of linear white for Okhsl lightness at least 1 and of linear black for Okhsl lightness at most 0, and through Oklaba to and from sRGB and linear RGB, within the tolerances of the reference-color scenario.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 1, 1) and the Oklaba value (0.5, 0, 0, 1)
- **WHEN** each is converted to Okhsla and back
- **THEN** white gives saturation 0, lightness 1, the Oklaba value gives hue 0, saturation 0, lightness 0.42114055, all within 1e-3, and both round trips return the input within 1e-3

#### Scenario: Reference colors

- **GIVEN** the Oklaba values (0, 0.5, 0.5, 1), (1, 0.5, 0.5, 1) and (0.5, 0, 0, 1), each Bevy reference test color, and the Okhsla value (180, 0.5, 0.5, 1)
- **WHEN** the Oklaba values are converted to Okhsla and back, the reference colors are converted both ways, and the Okhsla value round-trips through sRGB and linear RGB
- **THEN** the Oklaba values give (0, 0, 0), (0, 0, 1) and (0, 0, 0.42114055) as hue, saturation and lightness, each returning to Oklaba with its lightness and a and b 0, the reference sRGB results are within distance 1e-3, and all component checks are within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps saturation and lightness in the Okhsla conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-037 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/okhsla.rs:31`, `crates/bevy_color/src/okhsla.rs:55`, `crates/bevy_color/src/okhsla.rs:71`, `crates/bevy_color/src/okhsla.rs:76`, `crates/bevy_color/src/okhsla.rs:81`, `crates/bevy_color/src/okhsla.rs:284`, `crates/bevy_color/src/okhsla.rs:290`, `crates/bevy_color/src/okcolor_convert.rs:296`, `crates/bevy_color/src/okcolor_convert.rs:370`, `crates/bevy_color/src/okhsla.rs:298`, `crates/bevy_color/src/okhsla.rs:304`, `crates/bevy_color/src/okhsla.rs:358`, `crates/bevy_color/src/okhsla.rs:364`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-038 Okhsva components and conversions

The Hearth Okhsva color shall store Okhsv hue in degrees, saturation, value and alpha, construct with new and hsv (alpha 1), replace components with with_saturation and with_value, and convert to and from Oklaba by the Okhsv transform, giving hue, saturation and value (0, 0, 1) for Oklab lightness at least 1, (0, 0, 0) for Oklab lightness at most 0 and (0, 0, toe of the lightness) for zero chroma, and giving the Oklab value of linear black for Okhsv value at most 0 with no shortcut for value at least 1, and through Oklaba to and from sRGB and linear RGB, within the tolerances of the reference-color scenario.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 1, 1) and the Oklaba value (0.5, 0, 0, 1)
- **WHEN** each is converted to Okhsva and back
- **THEN** white gives saturation 0, value 1, the Oklaba value gives hue 0, saturation 0, value 0.42114055, all within 1e-3, and both round trips return the input within 1e-3

#### Scenario: Reference colors

- **GIVEN** the Oklaba values (0, 0.5, 0.5, 1), (1, 0.5, 0.5, 1) and (0.5, 0, 0, 1), each Bevy reference test color, the Okhsva value (180, 0.5, 0.5, 1) and the Okhsva value (0.5, 0.5, 0.5, 1)
- **WHEN** the Oklaba values are converted to Okhsva and back, the reference colors are converted both ways, and the first Okhsva value round-trips through sRGB and the second through linear RGB
- **THEN** the Oklaba values give (0, 0, 0), (0, 0, 1) and (0, 0, 0.42114055) as hue, saturation and value, each returning to Oklaba with its lightness and a and b 0, the reference sRGB results are within distance 1e-3, and all component checks are within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps saturation and value in the Okhsva conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-038 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/okhsva.rs:31`, `crates/bevy_color/src/okhsva.rs:53`, `crates/bevy_color/src/okhsva.rs:69`, `crates/bevy_color/src/okhsva.rs:74`, `crates/bevy_color/src/okhsva.rs:79`, `crates/bevy_color/src/okhsva.rs:216`, `crates/bevy_color/src/okhsva.rs:222`, `crates/bevy_color/src/okcolor_convert.rs:419`, `crates/bevy_color/src/okcolor_convert.rs:498`, `crates/bevy_color/src/okhsva.rs:230`, `crates/bevy_color/src/okhsva.rs:236`, `crates/bevy_color/src/okhsva.rs:242`, `crates/bevy_color/src/okhsva.rs:248`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-039 Okhwba components and conversions

The Hearth Okhwba color shall store Okhwb hue in degrees, whiteness, blackness and alpha, construct with new and hwb (alpha 1), replace components with with_whiteness and with_blackness, and convert to and from Okhsva (whiteness (1 - saturation) times value, blackness 1 - value, and back with saturation 0 for a value of exactly 0), and through it to and from Oklaba, sRGB and linear RGB, within the tolerances of the Okhsva-edge and reference-color scenarios.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 1, 1) and the Okhsva value (90, 0, 0.4, 1)
- **WHEN** each is converted to Okhwba and back
- **THEN** white gives whiteness 1, blackness 0, the Okhsva value gives hue 90, whiteness 0.4, blackness 0.6, all within 1e-3, and both round trips return the input within 1e-3

#### Scenario: Okhsva edges

- **GIVEN** the Okhsva values (90, 0, 0.4, 1), (270, 1, 1, 1), (0, 0, 1, 1) and (0, 0.8, 0, 1)
- **WHEN** each is converted to Okhwba and back
- **THEN** the hue, whiteness and blackness are (90, 0.4, 0.6), (270, 0, 0), (0, 1, 0) and (0, 0, 1) within 1e-3, and each returns to its Okhsva value within 1e-3 except that the last returns saturation 0

#### Scenario: Reference colors

- **GIVEN** the Oklaba values (0, 0.5, 0.5, 1), (1, 0.5, 0.5, 1) and (0.5, 0, 0, 1), each Bevy reference test color, and the Okhwba value (180, 0.5, 0.5, 1)
- **WHEN** the Oklaba values are converted to Okhwba and back, the reference colors are converted both ways, and the Okhwba value round-trips through sRGB and linear RGB
- **THEN** the Oklaba values give hue, whiteness and blackness (0, 0, 1), (0, 1, 0) and (0, 0.42114055, 0.57885945), each returning to Oklaba with its lightness and a and b 0, the reference sRGB results are within distance 1e-3, and all component checks are within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps whiteness and blackness in the Okhwba conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-039 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/okhwba.rs:26`, `crates/bevy_color/src/okhwba.rs:48`, `crates/bevy_color/src/okhwba.rs:64`, `crates/bevy_color/src/okhwba.rs:69`, `crates/bevy_color/src/okhwba.rs:74`, `crates/bevy_color/src/okhwba.rs:191`, `crates/bevy_color/src/okhwba.rs:208`, `crates/bevy_color/src/okhwba.rs:231`, `crates/bevy_color/src/okhwba.rs:237`, `crates/bevy_color/src/okhwba.rs:243`, `crates/bevy_color/src/okhwba.rs:249`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-040 Xyza components and conversions

The Hearth Xyza color shall store CIE XYZ x, y, z and alpha, construct with new and xyz (alpha 1), replace components with with_x, with_y and with_z, define D65_WHITE as (0.95047, 1.0, 1.08883), and convert to and from linear RGB with the sRGB D65 matrices, and through linear RGB to and from sRGB, within the tolerances of the reference-color scenario.

#### Scenario: Acceptance

- **GIVEN** the sRGB color srgb(1, 1, 1)
- **WHEN** it is converted to Xyza and back
- **THEN** the Xyza value has x 0.95047, y 1.0, z 1.08883 within 1e-3 and the round trip returns the input within 1e-3

#### Scenario: Reference colors

- **GIVEN** each Bevy reference test color and the Xyza value (0.5, 0.5, 0.5, 1)
- **WHEN** the reference Xyza is converted to sRGB, the reference sRGB to Xyza, and the Xyza value round-trips through sRGB
- **THEN** the sRGB result is within distance 1e-5 and the Xyza components and the round trip are within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps x and z in the Xyza conversion
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-040 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/xyza.rs:27`, `crates/bevy_color/src/xyza.rs:51`, `crates/bevy_color/src/xyza.rs:62`, `crates/bevy_color/src/xyza.rs:72`, `crates/bevy_color/src/xyza.rs:77`, `crates/bevy_color/src/xyza.rs:82`, `crates/bevy_color/src/xyza.rs:87`, `crates/bevy_color/src/xyza.rs:213`, `crates/bevy_color/src/xyza.rs:237`, `crates/bevy_color/src/srgba.rs:408`, `crates/bevy_color/src/srgba.rs:414`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-041 Hex and byte sRGB encodings

The Hearth Srgba color shall parse hex strings by stripping at most one leading hash and choosing the RGB, RGBA, RRGGBB or RRGGBBAA layout by remaining byte length 3, 4, 6 or 8 (short digits repeated), returning Length for other lengths and Parse on an unsigned base-16 parse failure (a leading plus is accepted), where the alloc feature is enabled (on by default in Bevy), format to_hex as upper-case #RRGGBB for alpha byte 255 and #RRGGBBAA otherwise from clamped rounded bytes, and build rgb_u8 and rgba_u8 colors by dividing by 255.

#### Scenario: Acceptance

- **GIVEN** the strings "#f80", "ff8800cc", "#ff", "yyy", "##fff", "1234" and "+ff"
- **WHEN** hex parses each and to_hex formats the second result
- **THEN** "#f80" gives (1, 0.53333336, 0, 1), "ff8800cc" formats as "#FF8800CC", "#ff" gives the Length error, "yyy" and "##fff" give the Parse error, "1234" equals rgba_u8(17, 34, 51, 68), and "+ff" takes the three-byte branch and gives (0, 1, 1, 1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts a five digit hex string or strips every leading hash
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-041 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/srgba.rs:129`, `crates/bevy_color/src/srgba.rs:167`, `crates/bevy_color/src/srgba.rs:184`, `crates/bevy_color/src/srgba.rs:200`, `crates/bevy_color/src/srgba.rs:366`, `crates/bevy_color/src/srgba.rs:374`, `crates/bevy_color/src/srgba.rs:434`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-042 Srgb transfer function

The Hearth Srgba color shall return values at or below 0 unchanged and otherwise decode a gamma-encoded channel to linear as value over 12.92 up to 0.04045 and ((value plus 0.055) over 1.055) to the power 2.4 above it, and encode a linear channel as value times 12.92 up to 0.0031308 and 1.055 times value to the power 1 over 2.4 minus 0.055 above it, with powf delegated to the bevy_math ops layer and no bit-exact guarantee.

#### Scenario: Acceptance

- **GIVEN** the encoded values 0.5, 0.04 and -0.2 and the linear values 0.5, 0.003 and -0.2
- **WHEN** gamma_function is applied to the first three and gamma_function_inverse to the last three
- **THEN** the results are 0.2140412, 0.0030959751 and -0.2, then 0.7353570, 0.03876 and -0.2, each within 1e-6

#### Scenario: Linear round trip

- **GIVEN** the Srgba value (0, 0.5, 1, 1)
- **WHEN** it is converted to LinearRgba and back
- **THEN** the linear value has red exactly 0, green 0.2140 and blue 1 within 1e-4 and alpha exactly 1, and the round trip returns red exactly 0, green 0.5 and blue 1 within 1e-4 and alpha exactly 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses a pure power 2.2 curve
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-042 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/srgba.rs:205`, `crates/bevy_color/src/srgba.rs:217`, `crates/bevy_color/src/srgba.rs:382`, `crates/bevy_color/src/srgba.rs:394`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-043 Linear RGB packing and constants

The Hearth LinearRgba color shall convert to 8-bit arrays with and without alpha by clamping each channel to 0 to 1, multiplying by 255 and rounding half away from zero (a NaN channel gives 0), convert from 8-bit arrays by dividing by 255, pack with as_u32 into a 32-bit integer whose least significant byte is red and most significant byte is alpha, and provide the BLACK, WHITE, RED, GREEN and BLUE constants at alpha 1, NONE as black with alpha 0 and NAN with NaN in all four channels.

#### Scenario: Acceptance

- **GIVEN** the linear colors (1, 0, 0, 1) and rgb(0, 100, -100) and the byte array [255, 0, 0, 255]
- **WHEN** as_u32 is called on the first, to_u8_array_no_alpha on the second and from_u8_array on the array
- **THEN** the results are 0xFF0000FF, [0, 255, 0] and (1, 0, 0, 1)

#### Scenario: NaN packing

- **GIVEN** the NAN constant
- **WHEN** as_u32 and to_u8_array are called on it
- **THEN** the results are 0 and [0, 0, 0, 0]

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that packs alpha into the least significant byte
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-043 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/linear_rgba.rs:46`, `crates/bevy_color/src/linear_rgba.rs:54`, `crates/bevy_color/src/linear_rgba.rs:62`, `crates/bevy_color/src/linear_rgba.rs:70`, `crates/bevy_color/src/linear_rgba.rs:78`, `crates/bevy_color/src/linear_rgba.rs:86`, `crates/bevy_color/src/linear_rgba.rs:98`, `crates/bevy_color/src/linear_rgba.rs:163`, `crates/bevy_color/src/linear_rgba.rs:315`, `crates/bevy_color/src/linear_rgba.rs:320`, `crates/bevy_color/src/linear_rgba.rs:324`, `crates/bevy_color/src/linear_rgba.rs:328`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-044 Dispersed hue sequence

The Hearth hue-based colors shall offer sequential_dispersed on Hsla, Lcha, Okhsla and Oklcha, computing hue as the 32-bit wrapping product of the index and 2654435769, converted to a 32-bit float and multiplied by 360 over the largest 32-bit unsigned value, and returning Hsla hsl(hue, 1, 0.5), Lcha lch(0.75, 0.35, hue), Okhsla hsl(hue, 1, 0.5) or Oklcha lch(0.75, 0.1, hue) at alpha 1.

#### Scenario: Acceptance

- **GIVEN** the indices 0 to 4
- **WHEN** Hsla sequential_dispersed is called for each and Lcha sequential_dispersed for index 1
- **THEN** the Hsla hues are 0, 222.49225, 84.984474, 307.4767 and 169.96895 within 1e-3 with saturation 1 and lightness 0.5, and the Lcha value is (0.75, 0.35, 222.49225, 1) within 1e-3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that multiplies the index by 360 without the golden ratio constant
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-044 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/hsla.rs:95`, `crates/bevy_color/src/hsla.rs:103`, `crates/bevy_color/src/lcha.rs:99`, `crates/bevy_color/src/okhsla.rs:102`, `crates/bevy_color/src/oklcha.rs:94`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
