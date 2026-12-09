# Hearth text components, font descriptors and their defaults

## ADDED Requirements

### Requirement: HUI-042 Text bounds constructors and default

The Hearth text layout shall construct text bounds as unbounded on both axes by default, as width and height for new, as width with unbounded height for new horizontal, and as height with unbounded width for new vertical.

#### Scenario: Acceptance

- **GIVEN** no text bounds
- **WHEN** text bounds are built by default, new of 100 and 50, new horizontal of 100 and new vertical of 50
- **THEN** they read none and none, 100 and 50, 100 and none, and none and 50

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that builds new horizontal with a height of 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-042 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/bounds.rs:27`, `crates/bevy_text/src/bounds.rs:33`, `crates/bevy_text/src/bounds.rs:40`, `crates/bevy_text/src/bounds.rs:49`, `crates/bevy_text/src/bounds.rs:58`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-043 Text plugin registers text resources

When the text plugin is built, the Hearth text plugin shall ensure the clipboard plugin is added once, register the font asset type and font loader, initialise the font atlas set, text pipeline, font, layout and scale contexts, text iteration scratch and rem size resources, chain font loading before rerender detection after text font propagation in post update, run apply text edits after font loading in the editable text set in post update, and trim the font source cache in last.

#### Scenario: Acceptance

- **GIVEN** an empty app
- **WHEN** the text plugin is added and the app updates once
- **THEN** the rem size resource reads 20, the font atlas set is empty, the font collection system runs before the rerender detection system and before the apply text edits system in the editable text set, and the source cache trim system is scheduled in last

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits the rem size resource
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-043 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/lib.rs:117`, `crates/bevy_text/src/lib.rs:120`, `crates/bevy_text/src/lib.rs:129`, `crates/bevy_text/src/lib.rs:138`, `crates/bevy_text/src/lib.rs:141`, `crates/bevy_text/src/pipeline.rs:631`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-044 Default font stored at default asset id

Where the default font feature is enabled, the Hearth text plugin shall insert the embedded Fira Mono subset font at the default font asset id.

#### Scenario: Acceptance

- **GIVEN** an app built with the default font feature
- **WHEN** the text plugin is added
- **THEN** the font assets contain a font at the default asset id whose bytes equal the embedded Fira Mono subset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the default font asset id empty
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-044 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/lib.rs:86`, `crates/bevy_text/src/lib.rs:146`, `crates/bevy_text/src/lib.rs:151`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-045 Text font defaults and builders

The Hearth text model shall default a text font to the default font handle, a size of 1 rem, weight 400, width ratio 1.0, normal style, antialiased smoothing and empty feature and variation lists, with each text font builder replacing only its own field.

#### Scenario: Acceptance

- **GIVEN** a default text font
- **WHEN** it is built with font size 32 px and with font weight 700
- **THEN** the font size reads 32 px, the weight reads 700, the width reads 1.0, the style reads normal and the smoothing reads antialiased

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the text font size to 20 px instead of 1 rem
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-045 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:758`, `crates/bevy_text/src/text.rs:709`, `crates/bevy_text/src/text.rs:714`, `crates/bevy_text/src/text.rs:719`, `crates/bevy_text/src/text.rs:725`, `crates/bevy_text/src/text.rs:731`, `crates/bevy_text/src/text.rs:737`, `crates/bevy_text/src/text.rs:743`, `crates/bevy_text/src/text.rs:1043`, `crates/bevy_text/src/text.rs:1532`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-046 Font size evaluation per unit

When a font size is evaluated against a logical viewport size and a rem size, the Hearth text model shall return pixels unchanged, viewport width, height, minimum and maximum units as that viewport extent times the value over 100, and rem units as the rem size times the value.

#### Scenario: Acceptance

- **GIVEN** a viewport of 800 by 600 and a rem size of 20
- **WHEN** font sizes 10 vw, 10 vh, 10 vmin, 10 vmax, 2 rem and 7 px are evaluated, and the font size, rem size and em size defaults are read
- **THEN** the results are 80, 60, 60, 80, 40 and 7, the font size default is 20 px, the rem size default is 20 and the em size default is 20

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that evaluates vmin against the viewport width
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-046 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:800`, `crates/bevy_text/src/text.rs:855`, `crates/bevy_text/src/text.rs:868`, `crates/bevy_text/src/text.rs:877`, `crates/bevy_text/src/text.rs:900`, `crates/bevy_text/src/text.rs:908`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-047 Font weight constants and clamp

When a font weight is clamped, the Hearth text model shall map 0 to 400, map values above 1000 to 1000, and keep the named weights thin 100 through extra black 950 unchanged.

#### Scenario: Acceptance

- **GIVEN** font weights 0, 1200 and 950
- **WHEN** each weight is clamped
- **THEN** the results are 400, 1000 and 950, and the bold constant reads 700

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that clamps 0 to 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-047 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:937`, `crates/bevy_text/src/text.rs:964`, `crates/bevy_text/src/text.rs:967`, `crates/bevy_text/src/text.rs:971`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-048 Font width ratio constants

The Hearth text model shall define font width ratios ultra condensed 0.5, extra condensed 0.625, condensed 0.75, semi condensed 0.875, normal 1.0, semi expanded 1.125, expanded 1.25, extra expanded 1.5 and ultra expanded 2.0, with normal as the default.

#### Scenario: Acceptance

- **GIVEN** the font width constants
- **WHEN** condensed, ultra expanded and the default are read
- **THEN** they read 0.75, 2.0 and 1.0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sets ultra expanded to 1.5
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-048 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:996`, `crates/bevy_text/src/text.rs:1000`, `crates/bevy_text/src/text.rs:1024`, `crates/bevy_text/src/text.rs:1028`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-049 Font feature tags and builder

The Hearth text model shall define the 21 OpenType feature tag constants with their four-byte tags and build a feature list in insertion order, with enable recording the value 1 and set recording the given value.

#### Scenario: Acceptance

- **GIVEN** a font features builder
- **WHEN** standard ligatures is enabled and tabular figures is set to 2 before build
- **THEN** the feature list reads liga with value 1 then tnum with value 2, and the slashed zero constant reads zero

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sorts the feature list by tag
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-049 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:1069`, `crates/bevy_text/src/text.rs:1133`, `crates/bevy_text/src/text.rs:1136`, `crates/bevy_text/src/text.rs:1182`, `crates/bevy_text/src/text.rs:1198`, `crates/bevy_text/src/text.rs:1206`, `crates/bevy_text/src/text.rs:1212`, `crates/bevy_text/src/text.rs:1226`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-050 Font variation tags and builder

The Hearth text model shall define the variation tags wght, wdth, slnt and opsz and build a variation list in insertion order with the given values.

#### Scenario: Acceptance

- **GIVEN** a font variations builder
- **WHEN** weight is set to 650 and optical size to 12 before build
- **THEN** the variation list reads wght 650 then opsz 12

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the second variation
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-050 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:1254`, `crates/bevy_text/src/text.rs:1266`, `crates/bevy_text/src/text.rs:1269`, `crates/bevy_text/src/text.rs:1303`, `crates/bevy_text/src/text.rs:1316`, `crates/bevy_text/src/text.rs:1322`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-051 Line height and letter spacing values

The Hearth text model shall default line height to 1.2 times the font size and letter spacing to 0 px, pass pixel line heights as absolute and relative line heights as font-size relative, and evaluate rem letter spacing as the value times the rem size.

#### Scenario: Acceptance

- **GIVEN** a rem size of 20
- **WHEN** line height default, line height 18 px and letter spacing 0.5 rem are evaluated
- **THEN** the results are font-size relative 1.2, absolute 18 and 10 px

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults line height to 1.0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-051 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:1358`, `crates/bevy_text/src/text.rs:1366`, `crates/bevy_text/src/text.rs:1388`, `crates/bevy_text/src/text.rs:1396`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-052 Text and decoration color defaults

The Hearth text model shall default text color to white, text background color to black, strikethrough color to white and underline color to white, and expose black and white constants for text and background colors.

#### Scenario: Acceptance

- **GIVEN** no colors set
- **WHEN** the default text, background, strikethrough and underline colors are read
- **THEN** they read white, black, white and white

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults text background color to white
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-052 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:1407`, `crates/bevy_text/src/text.rs:1421`, `crates/bevy_text/src/text.rs:1431`, `crates/bevy_text/src/text.rs:1445`, `crates/bevy_text/src/text.rs:1480`, `crates/bevy_text/src/text.rs:1502`, `crates/bevy_text/src/text.rs:1473`, `crates/bevy_text/src/text.rs:1495`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-053 Text layout justify and line break

The Hearth text layout shall default to left justification and word boundary line breaking, with no wrap setting the line break mode to no wrap and keeping the justification.

#### Scenario: Acceptance

- **GIVEN** a text layout built by justify center
- **WHEN** with no wrap is applied
- **THEN** justify reads center and line break reads no wrap; a default layout reads left and word boundary

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that resets justification to left on no wrap
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-053 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:144`, `crates/bevy_text/src/text.rs:149`, `crates/bevy_text/src/text.rs:154`, `crates/bevy_text/src/text.rs:160`, `crates/bevy_text/src/text.rs:165`, `crates/bevy_text/src/text.rs:171`, `crates/bevy_text/src/text.rs:178`, `crates/bevy_text/src/text.rs:237`, `crates/bevy_text/src/text.rs:1457`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-054 Font hinting and smoothing defaults

The Hearth text model shall default font hinting to disabled and font smoothing to antialiased, with font hinting reporting enabled only for the enabled variant.

#### Scenario: Acceptance

- **GIVEN** default font hinting and smoothing
- **WHEN** hinting is enabled checks are made for disabled and enabled
- **THEN** they return false and true, and smoothing reads antialiased

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults hinting to enabled
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-054 fails

Source: Bevy v0.20.1 `crates/bevy_text/src/text.rs:1545`, `crates/bevy_text/src/text.rs:1554`, `crates/bevy_text/src/text.rs:1532`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
