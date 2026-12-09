# Hearth color palettes (bevy_color)

## ADDED Requirements

### Requirement: HFD-052 Basic palette constants

The Hearth color library shall provide the 16 named sRGB constants of the basic palette with the same names and the same 8-bit channel values as Bevy.

#### Scenario: Acceptance

- **GIVEN** the basic palette
- **WHEN** every constant is converted to 8-bit channels and compared with the Bevy table
- **THEN** all 16 constants match the Bevy values exactly

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps the red and blue channels of one constant
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-052 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/palettes/basic.rs:9`, `crates/bevy_color/src/palettes/basic.rs:11`, `crates/bevy_color/src/palettes/basic.rs:13`, `crates/bevy_color/src/palettes/basic.rs:15`, `crates/bevy_color/src/palettes/basic.rs:17`, `crates/bevy_color/src/palettes/basic.rs:19`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-053 CSS palette constants

The Hearth color library shall provide the 132 named sRGB constants of the CSS palette with the same names and the same 8-bit channel values as Bevy.

#### Scenario: Acceptance

- **GIVEN** the CSS palette
- **WHEN** every constant is converted to 8-bit channels and compared with the Bevy table
- **THEN** all 132 constants match the Bevy values exactly

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps the red and blue channels of one constant
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-053 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/palettes/css.rs:10`, `crates/bevy_color/src/palettes/css.rs:12`, `crates/bevy_color/src/palettes/css.rs:14`, `crates/bevy_color/src/palettes/css.rs:16`, `crates/bevy_color/src/palettes/css.rs:18`, `crates/bevy_color/src/palettes/css.rs:20`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-054 Tailwind palette constants

The Hearth color library shall provide the 242 named sRGB constants of the Tailwind palette with the same names and the same 8-bit channel values as Bevy.

#### Scenario: Acceptance

- **GIVEN** the Tailwind palette
- **WHEN** every constant is converted to 8-bit channels and compared with the Bevy table
- **THEN** all 242 constants match the Bevy values exactly

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that swaps the red and blue channels of one constant
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-054 fails

Source: Bevy v0.20.1 `crates/bevy_color/src/palettes/tailwind.rs:31`, `crates/bevy_color/src/palettes/tailwind.rs:33`, `crates/bevy_color/src/palettes/tailwind.rs:35`, `crates/bevy_color/src/palettes/tailwind.rs:37`, `crates/bevy_color/src/palettes/tailwind.rs:39`, `crates/bevy_color/src/palettes/tailwind.rs:41`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
