# Hearth feathers theme, design tokens, palette and constants (bevy_feathers)

## ADDED Requirements

### Requirement: HUI-323 Contextual theme color lookup

When a color is looked up by design token and surface level, the Hearth feathers theme shall return the override color of the assigned semantic token at that surface level, and otherwise the base color of that semantic token.

#### Scenario: Acceptance

- **GIVEN** the dark theme, where fill.solid.default has base GRAY_3 and a Highest override GRAY_3 lightened by 0.05, and no Higher override
- **WHEN** the button.bg design token is looked up at Highest and at Higher
- **THEN** the Highest lookup returns GRAY_3 lightened by 0.05 and the Higher lookup returns GRAY_3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the surface level and always returns the base color
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-323 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/theme.rs:146`, `crates/bevy_feathers/src/theme.rs:152`, `crates/bevy_feathers/src/theme.rs:159`, `crates/bevy_feathers/src/theme.rs:185`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-324 Unknown theme token yields fuchsia

If a design token has no semantic assignment, or its semantic token has neither an override at the requested surface level nor a base color, then the Hearth feathers theme shall return the basic fuchsia color and log a warning at most once per process for each of the two cases, not once per token.

#### Scenario: Acceptance

- **GIVEN** an empty default UI theme
- **WHEN** the colors of design tokens feathers.window.bg and then feathers.text.main are looked up
- **THEN** both results equal the basic palette fuchsia color and exactly one missing-token warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns transparent black for a missing token
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-324 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/theme.rs:147`, `crates/bevy_feathers/src/theme.rs:148`, `crates/bevy_feathers/src/theme.rs:162`, `crates/bevy_log/src/once.rs:35`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-325 Context free lookup uses base level

When a color is looked up by design token without a surface level, the Hearth feathers theme shall return the same color as a lookup at the Base surface level.

#### Scenario: Acceptance

- **GIVEN** the dark theme
- **WHEN** button.bg is looked up with no surface level
- **THEN** the result equals the Base lookup, GRAY_3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the Highest override for context free lookups
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-325 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/theme.rs:139`, `crates/bevy_feathers/src/theme.rs:178`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-326 Non contextual theme construction

When a theme is built from a map of design tokens to colors without context, the Hearth feathers theme shall assign each design token to a semantic token with the same text, store the color as that semantic base color, and leave the override map empty.

#### Scenario: Acceptance

- **GIVEN** a map with feathers.text.main to white
- **WHEN** a non contextual theme is built and feathers.text.main is looked up at Floating
- **THEN** the lookup returns white and the semantic overrides map is empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the token to semantic assignment so lookups return fuchsia
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-326 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/theme.rs:117`, `crates/bevy_feathers/src/theme.rs:121`, `crates/bevy_feathers/src/theme.rs:130`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-327 Theme token text and debug forms

The Hearth feathers theme shall display a theme token or semantic token as its bare text and debug print it as the type name followed by the quoted text in parentheses.

#### Scenario: Acceptance

- **GIVEN** a theme token built from the static text feathers.button.bg
- **WHEN** it is displayed and debug printed
- **THEN** the outputs are feathers.button.bg and ThemeToken("feathers.button.bg")

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that debug prints the bare text without the type name
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-327 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/theme.rs:49`, `crates/bevy_feathers/src/theme.rs:54`, `crates/bevy_feathers/src/theme.rs:59`, `crates/bevy_feathers/src/theme.rs:65`, `crates/bevy_feathers/src/theme.rs:80`, `crates/bevy_feathers/src/theme.rs:90`, `crates/bevy_feathers/src/theme.rs:96`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-328 Themed colors apply on insert

When a theme background, theme border or theme text color component is inserted on an entity, the Hearth feathers theme shall set the background color, all four border colors or the text color to the theme color of its token at the entity surface level, defaulting to Base.

#### Scenario: Acceptance

- **GIVEN** the dark theme and an entity with surface context Highest
- **WHEN** a theme background color with token button.bg is inserted
- **THEN** its background color equals GRAY_3 lightened by 0.05

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the surface context of the entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-328 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/theme.rs:196`, `crates/bevy_feathers/src/theme.rs:205`, `crates/bevy_feathers/src/theme.rs:225`, `crates/bevy_feathers/src/theme.rs:286`, `crates/bevy_feathers/src/theme.rs:304`, `crates/bevy_feathers/src/theme.rs:318`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-329 Theme change recolors themed entities

When the UI theme resource changes or an entity surface context changes, the Hearth feathers theme shall recompute, in the prepare UI set of post update, the theme background color, theme border color and direct theme text color of every themed entity or of the changed entity, and on a UI theme change also the propagated text color of every inheritable theme text color.

Deviation from Bevy v0.20.1: Bevy update_theme never recomputes colors from an inheritable theme text color, which are resolved once at insert, so inherited text keeps the old theme after a swap, contradicting the UiTheme doc that overwriting the resource changes the theme; Hearth re-resolves and re-propagates them on a theme change, citing `crates/bevy_feathers/src/theme.rs:167`, `crates/bevy_feathers/src/theme.rs:244`, `crates/bevy_feathers/src/theme.rs:334` (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** an entity with theme background color window.bg and a parent with inheritable theme text color text.main over a themed text child, all under an empty theme and showing fuchsia
- **WHEN** the UI theme resource is replaced with the dark theme and two updates run
- **THEN** the background color equals GRAY_0 and the themed text child color equals LIGHT_GRAY_1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reproduces Bevy and leaves the inherited text color fuchsia after the theme swap
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-329 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/theme.rs:233`, `crates/bevy_feathers/src/theme.rs:244`, `crates/bevy_feathers/src/theme.rs:258`, `crates/bevy_feathers/src/theme.rs:265`, `crates/bevy_feathers/src/lib.rs:107`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-330 Inherited text color and font

When an inheritable theme text color or an inheritable font is inserted on an entity, the Hearth feathers theme shall propagate, in the propagate UI set of post update, the text color resolved at insert time from the entity surface level, or a text font with that font, size and weight and default other fields, to each descendant reached through an unbroken chain of themed text entities, skipping the source entity itself.

#### Scenario: Acceptance

- **GIVEN** a parent with inheritable font REGULAR size 14 weight normal, a themed text child, and a text grandchild under a plain node child that lacks the themed text marker
- **WHEN** one update runs
- **THEN** the themed child text font has size 14 and the regular Fira Sans handle, and the grandchild under the plain node keeps its default text font

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that propagates the font through nodes lacking the themed text marker
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-330 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/theme.rs:334`, `crates/bevy_feathers/src/font_styles.rs:33`, `crates/bevy_feathers/src/lib.rs:82`, `crates/bevy_feathers/src/lib.rs:91`, `crates/bevy_app/src/propagate.rs:35`, `crates/bevy_app/src/propagate.rs:346`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-331 Dark theme semantic base colors

The Hearth feathers dark theme shall map each semantic token to the Bevy dark theme base color, including surface.window to GRAY_0, text.disabled to LIGHT_GRAY_1 at alpha 0.4, fill.accent.hover to ACCENT lightened by 0.05 and focus.ring to ACCENT at alpha 0.5.

#### Scenario: Acceptance

- **GIVEN** the dark theme
- **WHEN** surface.window, fill.item.default and focus.ring are read from the semantic base map
- **THEN** they are GRAY_0, fully transparent and ACCENT with alpha 0.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses opaque ACCENT for the focus ring
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-331 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/dark_theme.rs:13`, `crates/bevy_feathers/src/dark_theme.rs:16`, `crates/bevy_feathers/src/dark_theme.rs:27`, `crates/bevy_feathers/src/dark_theme.rs:33`, `crates/bevy_feathers/src/dark_theme.rs:57`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-332 Dark theme surface overrides

The Hearth feathers dark theme shall override fill colors only at the Highest, Higher and Floating surface levels with the Bevy values, including fill.field.default to GRAY_3 at all three levels.

#### Scenario: Acceptance

- **GIVEN** the dark theme
- **WHEN** fill.field.default is looked up at Base, Higher, Highest and Floating
- **THEN** Base returns GRAY_2 and the other three return GRAY_3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that adds an override at the Base level
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-332 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/dark_theme.rs:59`, `crates/bevy_feathers/src/dark_theme.rs:64`, `crates/bevy_feathers/src/dark_theme.rs:81`, `crates/bevy_feathers/src/dark_theme.rs:89`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-333 Palette constants equal Bevy values

The Hearth feathers palette shall define each of the 16 palette colors with the Bevy Oklch lightness, chroma, hue and alpha values.

#### Scenario: Acceptance

- **GIVEN** the palette
- **WHEN** GRAY_0, ACCENT and W_AXIS are read
- **THEN** they equal oklch 0.2414 0.0095 285.67 alpha 1, oklch 0.542 0.1594 255.4 alpha 1 and oklch 0.9 0.01 95.0 alpha 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stores ACCENT as an sRGB approximation with different components
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-333 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/palette.rs:5`, `crates/bevy_feathers/src/palette.rs:9`, `crates/bevy_feathers/src/palette.rs:27`, `crates/bevy_feathers/src/palette.rs:35`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-334 Font and icon asset paths

The Hearth feathers constants shall name the five Fira font assets and the three icon assets by the Bevy embedded asset paths under embedded://bevy_feathers/assets.

#### Scenario: Acceptance

- **GIVEN** the font and icon constants
- **WHEN** MONO and X are read
- **THEN** they equal embedded://bevy_feathers/assets/fonts/FiraMono-Medium.ttf and embedded://bevy_feathers/assets/icons/x.png

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that renames the icon assets
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-334 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/constants.rs:6`, `crates/bevy_feathers/src/constants.rs:14`, `crates/bevy_feathers/src/constants.rs:20`, `crates/bevy_feathers/src/constants.rs:24`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-335 Size constants equal Bevy values

The Hearth feathers constants shall set row height 24 px, checkbox and radio size 18 px, header height 30 px, toggle 32 by 18 px and the five font size constants to 16, 14, 13, 12 and 11 px in Bevy order.

#### Scenario: Acceptance

- **GIVEN** the size constants
- **WHEN** ROW_HEIGHT, TOGGLE_WIDTH and COMPACT_FONT are read
- **THEN** they equal 24 px, 32 px and 13 px

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sets the compact font to 12 px
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-335 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/constants.rs:33`, `crates/bevy_feathers/src/constants.rs:36`, `crates/bevy_feathers/src/constants.rs:39`, `crates/bevy_feathers/src/constants.rs:45`, `crates/bevy_feathers/src/constants.rs:51`, `crates/bevy_feathers/src/constants.rs:63`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-336 Window text and button tokens

The Hearth feathers token table shall key each window, focus, text and button design token by its Bevy dotted string under the feathers prefix, each assigned in the dark theme to the same semantic token as Bevy.

#### Scenario: Acceptance

- **GIVEN** the window, focus, text and button design tokens and the dark theme
- **WHEN** sample tokens are printed and resolved through the dark theme token assignments
- **THEN** button.primary.bg is keyed feathers.button.primary.bg and resolves to fill.accent.default, and button.txt is keyed feathers.button.txt

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the feathers prefix from the token string or maps the sample to another semantic token
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-336 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/tokens.rs:10`, `crates/bevy_feathers/src/tokens.rs:38`, `crates/bevy_feathers/src/dark_theme.rs:99`, `crates/bevy_feathers/src/dark_theme.rs:109`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-337 Slider and scrollbar tokens

The Hearth feathers token table shall key each slider and scrollbar design token by its Bevy dotted string under the feathers prefix, each assigned in the dark theme to the same semantic token as Bevy.

#### Scenario: Acceptance

- **GIVEN** the slider and scrollbar design tokens and the dark theme
- **WHEN** sample tokens are printed and resolved through the dark theme token assignments
- **THEN** slider.bar is keyed feathers.slider.bar and resolves to fill.accent.default, and scrollbar.thumb.hover resolves to fill.accent.hover

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the feathers prefix from the token string or maps the sample to another semantic token
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-337 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/tokens.rs:71`, `crates/bevy_feathers/src/tokens.rs:95`, `crates/bevy_feathers/src/dark_theme.rs:133`, `crates/bevy_feathers/src/dark_theme.rs:144`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-338 Checkbox tokens

The Hearth feathers token table shall key each checkbox design token by its Bevy dotted string under the feathers prefix, each assigned in the dark theme to the same semantic token as Bevy.

#### Scenario: Acceptance

- **GIVEN** the checkbox design tokens and the dark theme
- **WHEN** sample tokens are printed and resolved through the dark theme token assignments
- **THEN** checkbox.bg.checked is keyed feathers.checkbox.bg.checked and resolves to fill.accent.default, and checkbox.mark resolves to text.onAccent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the feathers prefix from the token string or maps the sample to another semantic token
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-338 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/tokens.rs:105`, `crates/bevy_feathers/src/dark_theme.rs:148`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-339 Radio button tokens

The Hearth feathers token table shall key each radio button design token by its Bevy dotted string under the feathers prefix, each assigned in the dark theme to the same semantic token as Bevy.

#### Scenario: Acceptance

- **GIVEN** the radio button design tokens and the dark theme
- **WHEN** sample tokens are printed and resolved through the dark theme token assignments
- **THEN** radio.border.checked is keyed feathers.radio.border.checked and radio.mark resolves to fill.accent.default

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the feathers prefix from the token string or maps the sample to another semantic token
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-339 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/tokens.rs:161`, `crates/bevy_feathers/src/dark_theme.rs:193`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-340 Toggle switch tokens

The Hearth feathers token table shall key each toggle switch design token by its Bevy dotted string under the feathers prefix, each assigned in the dark theme to the same semantic token as Bevy.

Known Bevy quirk, copied (council rule Q5-rule): the switch border pressed token is keyed feathers.switch.border.hover.pressed, `crates/bevy_feathers/src/tokens.rs:240`, and the checked pressed switch background maps to fill.solid.pressed rather than fill.accent.pressed, `crates/bevy_feathers/src/dark_theme.rs:231`.

#### Scenario: Acceptance

- **GIVEN** the toggle switch design tokens and the dark theme
- **WHEN** sample tokens are printed and resolved through the dark theme token assignments
- **THEN** switch.border.pressed is keyed feathers.switch.border.hover.pressed and resolves to fill.solid.pressed, and switch.slide.bg.checked resolves to text.default

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the feathers prefix from the token string or maps the sample to another semantic token
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-340 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/tokens.rs:217`, `crates/bevy_feathers/src/tokens.rs:240`, `crates/bevy_feathers/src/dark_theme.rs:225`, `crates/bevy_feathers/src/dark_theme.rs:241`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-341 Color plane menu and text input tokens

The Hearth feathers token table shall key each color plane, menu and text input design token by its Bevy dotted string under the feathers prefix, each assigned in the dark theme to the same semantic token as Bevy.

#### Scenario: Acceptance

- **GIVEN** the color plane, menu and text input design tokens and the dark theme
- **WHEN** sample tokens are printed and resolved through the dark theme token assignments
- **THEN** menuitem.bg.focused is keyed feathers.menuitem.bg.focused and resolves to fill.item.pressed, and textinput.axis.x resolves to axis.x

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the feathers prefix from the token string or maps the sample to another semantic token
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-341 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/tokens.rs:308`, `crates/bevy_feathers/src/tokens.rs:313`, `crates/bevy_feathers/src/tokens.rs:333`, `crates/bevy_feathers/src/dark_theme.rs:293`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-342 Pane group list and dialog tokens

The Hearth feathers token table shall key each pane, subpane, group, list row and dialog design token by its Bevy dotted string under the feathers prefix, each assigned in the dark theme to the same semantic token as Bevy.

#### Scenario: Acceptance

- **GIVEN** the pane, subpane, group, list row and dialog design tokens and the dark theme
- **WHEN** sample tokens are printed and resolved through the dark theme token assignments
- **THEN** pane.header.bg is keyed feathers.pane.header.bg and resolves to surface.pane.header, and listrow.bg.selected resolves to fill.item.pressed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops the feathers prefix from the token string or maps the sample to another semantic token
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-342 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/tokens.rs:360`, `crates/bevy_feathers/src/tokens.rs:410`, `crates/bevy_feathers/src/dark_theme.rs:316`, `crates/bevy_feathers/src/dark_theme.rs:343`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-343 Semantic token names

The Hearth feathers token table shall define the 33 semantic tokens with the Bevy dotted names: 8 surfaces, border.default, 4 text tokens, the accent and solid fill tiers of 4, the item and field fill tiers of 3, fill.none, 4 axes and focus.ring.

#### Scenario: Acceptance

- **GIVEN** the semantic token constants
- **WHEN** SURFACE_WINDOW, TEXT_ON_ACCENT and FILL_ACCENT_DEFAULT are printed
- **THEN** they print surface.window, text.onAccent and fill.accent.default

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that spells text.onAccent as text.on_accent
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-343 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/tokens.rs:426`, `crates/bevy_feathers/src/tokens.rs:432`, `crates/bevy_feathers/src/tokens.rs:462`, `crates/bevy_feathers/src/tokens.rs:469`, `crates/bevy_feathers/src/tokens.rs:516`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
