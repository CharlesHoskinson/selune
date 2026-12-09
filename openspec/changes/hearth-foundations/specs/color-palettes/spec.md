# Hearth color palettes (bevy_color)

## ADDED Requirements

### Requirement: HFD-052 Basic palette constants

The Hearth color library shall provide the 16 named opaque sRGB constants of the basic CSS1 palette (AQUA, BLACK, BLUE, FUCHSIA, GRAY, GREEN, LIME, MAROON, NAVY, OLIVE, PURPLE, RED, SILVER, TEAL, WHITE, YELLOW) with the same names and the same f32 channel values as Bevy, so that each packs to the 8-bit web color of its name.

#### Scenario: Acceptance

- **GIVEN** the basic palette
- **WHEN** every constant is compared with the Bevy table and converted to 8-bit channels
- **THEN** all 16 constants have exactly the Bevy f32 channels with alpha 1.0, and GRAY is (0.5019608, 0.5019608, 0.5019608) packing to (128, 128, 128, 255), SILVER packs to (192, 192, 192, 255) and LIME to (0, 255, 0, 255)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps the red and blue channels of MAROON
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-052 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/palettes/basic.rs:9`, `crates/bevy_color/src/palettes/basic.rs:11`, `crates/bevy_color/src/palettes/basic.rs:13`, `crates/bevy_color/src/palettes/basic.rs:15`, `crates/bevy_color/src/palettes/basic.rs:17`, `crates/bevy_color/src/palettes/basic.rs:19`, `crates/bevy_color/src/palettes/basic.rs:33`, `crates/bevy_color/src/palettes/basic.rs:39`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-053 CSS palette constants

The Hearth color library shall provide the 132 named opaque sRGB constants defined by the CSS4 extended palette with the same names and the same f32 channel values as Bevy (three-decimal fractions such as ALICE_BLUE 0.941, 0.973, 1.0), and re-export the basic palette constants that the CSS palette does not define itself.

#### Scenario: Acceptance

- **GIVEN** the CSS palette
- **WHEN** every constant is compared channel by channel with the Bevy table
- **THEN** all 132 constants have exactly the Bevy f32 channels with alpha 1.0, ALICE_BLUE is (0.941, 0.973, 1.0, 1.0), and the CSS palette also exposes the basic constants such as GRAY with the basic values

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps the red and blue channels of ALICE_BLUE
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-053 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/palettes/css.rs:7`, `crates/bevy_color/src/palettes/css.rs:10`, `crates/bevy_color/src/palettes/css.rs:12`, `crates/bevy_color/src/palettes/css.rs:14`, `crates/bevy_color/src/palettes/css.rs:16`, `crates/bevy_color/src/palettes/css.rs:18`, `crates/bevy_color/src/palettes/css.rs:20`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-054 Tailwind palette constants

The Hearth color library shall provide the 242 named opaque sRGB constants of the Tailwind 3.4.1 palette (22 hue families with shades 50 and 100 to 900 and 950) with the same names and the same f32 channel values as Bevy.

#### Scenario: Acceptance

- **GIVEN** the Tailwind palette
- **WHEN** every constant is compared channel by channel with the Bevy table and converted to 8-bit channels
- **THEN** all 242 constants have exactly the Bevy f32 channels with alpha 1.0, and AMBER_50 is (1.0, 0.9843137, 0.92156863) packing to (255, 251, 235, 255)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps the red and blue channels of AMBER_50
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-054 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/palettes/tailwind.rs:31`, `crates/bevy_color/src/palettes/tailwind.rs:33`, `crates/bevy_color/src/palettes/tailwind.rs:35`, `crates/bevy_color/src/palettes/tailwind.rs:37`, `crates/bevy_color/src/palettes/tailwind.rs:39`, `crates/bevy_color/src/palettes/tailwind.rs:41`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
