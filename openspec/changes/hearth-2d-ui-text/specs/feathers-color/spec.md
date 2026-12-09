# Hearth feathers color picking widgets (bevy_feathers)

## ADDED Requirements

### Requirement: HUI-380 Color channel ranges

The Hearth feathers color slider shall give the hue channels the range 0 to 360 and every other color channel the range 0 to 1, with Red as the default channel.

#### Scenario: Acceptance

- **GIVEN** the channels HslHue, OkhslHue and Alpha
- **WHEN** their ranges are read
- **THEN** they are 0 to 360, 0 to 360 and 0 to 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that gives the hue channel the range 0 to 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-380 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/color_slider.rs:45`, `crates/bevy_feathers/src/controls/color_slider.rs:71`, `crates/bevy_feathers/src/controls/color_slider.rs:81`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-381 Color channel gradient ends

When the gradient ends of a color channel are computed from a base color, the Hearth feathers color slider shall return the base color with that channel set to 0, 0.5 and 1, except that hue channels return hues 0.0001, 180 and 359.9999 at full saturation and half lightness.

#### Scenario: Acceptance

- **GIVEN** base color sRGB 0.2 0.4 0.6 and channel Red
- **WHEN** the gradient ends are computed
- **THEN** they are sRGB 0 0.4 0.6, 0.5 0.4 0.6 and 1 0.4 0.6

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the base red value at the start of the red gradient
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-381 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/color_slider.rs:87`, `crates/bevy_feathers/src/controls/color_slider.rs:92`, `crates/bevy_feathers/src/controls/color_slider.rs:116`, `crates/bevy_feathers/src/controls/color_slider.rs:163`, `crates/bevy_feathers/src/controls/color_slider.rs:176`, `crates/bevy_feathers/src/controls/color_slider.rs:213`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-382 Color slider track interpolation

When the base color of a color slider changes, the Hearth feathers color slider shall set its two track gradients to the channel gradient ends and interpolate in sRGB for RGB channels, HSL for HSL channels, Okhsl for Okhsl channels and the base color space for Alpha.

#### Scenario: Acceptance

- **GIVEN** a color slider on channel OkhslLightness
- **WHEN** its base color is set to an Okhsla color
- **THEN** both track gradients use the Okhsla interpolation space

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that interpolates every channel in sRGB
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-382 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/color_slider.rs:191`, `crates/bevy_feathers/src/controls/color_slider.rs:195`, `crates/bevy_feathers/src/controls/color_slider.rs:206`, `crates/bevy_feathers/src/controls/color_slider.rs:351`, `crates/bevy_feathers/src/controls/color_slider.rs:375`, `crates/bevy_feathers/src/controls/color_slider.rs:405`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-383 Color plane pointer value

When the pointer presses or drags on an enabled feathers color plane, the Hearth feathers color plane shall trigger a value change with the pointer position normalised to 0 to 1 on both axes, clamped, with y increasing upward.

#### Scenario: Acceptance

- **GIVEN** a 100 by 100 px color plane
- **WHEN** the pointer is pressed 25 px from the left and 25 px from the top
- **THEN** one value change with value 0.25 0.75 and is final false is observed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports y increasing downward
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-383 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/color_plane.rs:55`, `crates/bevy_feathers/src/controls/color_plane.rs:78`, `crates/bevy_feathers/src/controls/color_plane.rs:284`, `crates/bevy_feathers/src/controls/color_plane.rs:290`, `crates/bevy_feathers/src/controls/color_plane.rs:313`, `crates/bevy_feathers/src/controls/color_plane.rs:435`.

Bridge ops: `gl_create_shader`, `gl_shader_source_arena`, `gl_compile_shader`, `gl_create_program`, `gl_attach_shader`, `gl_link_program`, `gl_use_program`, `gl_uniform_f32v_arena`, `gl_draw_elements`.

### Requirement: HUI-384 Color wheel pointer value

When the pointer presses or drags on an enabled feathers color wheel, the Hearth feathers color wheel shall set the hue from the pointer angle on the ring, or set whiteness and blackness clamped to 0 to 1 with their sum at most 1 inside the triangle, and trigger a value change.

#### Scenario: Acceptance

- **GIVEN** a color wheel with hue 0
- **WHEN** the pointer is pressed on the ring straight below the centre
- **THEN** a value change with hue 90 degrees and unchanged whiteness and blackness is observed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves whiteness plus blackness above 1 for points outside the triangle
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-384 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/color_wheel.rs:63`, `crates/bevy_feathers/src/controls/color_wheel.rs:381`, `crates/bevy_feathers/src/controls/color_wheel.rs:394`, `crates/bevy_feathers/src/controls/color_wheel.rs:411`, `crates/bevy_feathers/src/controls/color_wheel.rs:414`, `crates/bevy_feathers/src/controls/color_wheel.rs:608`.

Bridge ops: `gl_create_shader`, `gl_shader_source_arena`, `gl_compile_shader`, `gl_create_program`, `gl_attach_shader`, `gl_link_program`, `gl_use_program`, `gl_uniform_f32v_arena`, `gl_draw_elements`.

### Requirement: HUI-385 Color wheel value conversions

When a color wheel value is converted to or from HWB, HSL or HSV, the Hearth feathers color wheel shall convert through HWB with alpha 1.

#### Scenario: Acceptance

- **GIVEN** HSL hue 120, saturation 1, lightness 0.5
- **WHEN** a color wheel value is made from it and converted back to HSL
- **THEN** the value has hue 120, whiteness 0, blackness 0, and the HSL result equals the input with alpha 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the source alpha instead of 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-385 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/color_wheel.rs:72`, `crates/bevy_feathers/src/controls/color_wheel.rs:83`, `crates/bevy_feathers/src/controls/color_wheel.rs:92`, `crates/bevy_feathers/src/controls/color_wheel.rs:102`, `crates/bevy_feathers/src/controls/color_wheel.rs:107`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-386 Color swatch shows its value

When a color swatch value changes, the Hearth feathers color swatch shall set the first child background to that color and the second child background to that color with alpha 1.

#### Scenario: Acceptance

- **GIVEN** a swatch with opaque color percentage 50 and radius 5
- **WHEN** its value is set to red at alpha 0.5
- **THEN** the first child is red at alpha 0.5 and the right half child is opaque red

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that shows the translucent color in the opaque strip
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-386 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/color_swatch.rs:29`, `crates/bevy_feathers/src/controls/color_swatch.rs:32`, `crates/bevy_feathers/src/controls/color_swatch.rs:47`, `crates/bevy_feathers/src/controls/color_swatch.rs:56`, `crates/bevy_feathers/src/controls/color_swatch.rs:63`, `crates/bevy_feathers/src/controls/color_swatch.rs:111`, `crates/bevy_feathers/src/controls/color_swatch.rs:131`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-387 Swatch grid update from colors

When a color swatch grid is updated from a color list and a selected color, the Hearth feathers swatch grid shall keep exactly width times height cells, fill cells past the list end with empty disabled cells, and check only cells whose color equals the selected color.

#### Scenario: Acceptance

- **GIVEN** a 12 by 2 grid
- **WHEN** it is updated with 3 colors and the second color selected
- **THEN** the grid has 24 cells, cells 4 to 24 are disabled and only cell 2 is checked

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves excess cells after the grid shrinks
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-387 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/color_swatch_grid.rs:45`, `crates/bevy_feathers/src/controls/color_swatch_grid.rs:110`, `crates/bevy_feathers/src/controls/color_swatch_grid.rs:143`, `crates/bevy_feathers/src/controls/color_swatch_grid.rs:206`, `crates/bevy_feathers/src/controls/color_swatch_grid.rs:234`, `crates/bevy_feathers/src/controls/color_swatch_grid.rs:264`, `crates/bevy_feathers/src/controls/color_swatch_grid.rs:421`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-388 Swatch grid selection event

When a cell holding a color is selected in a color swatch grid, the Hearth feathers swatch grid shall trigger a final value change carrying that color with the grid as source.

#### Scenario: Acceptance

- **GIVEN** a grid whose first cell holds blue
- **WHEN** the first cell is clicked
- **THEN** one value change with color blue and is final true is observed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits the cell entity instead of the color
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-388 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/color_swatch_grid.rs:89`, `crates/bevy_feathers/src/controls/color_swatch_grid.rs:158`, `crates/bevy_feathers/src/controls/color_swatch_grid.rs:177`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-389 Recent colors list

When a color is added to the recent colors, the Hearth feathers color input shall remove any equal entry, insert the color at the front and keep at most 24 entries.

#### Scenario: Acceptance

- **GIVEN** recent colors red, green and 22 other colors
- **WHEN** green is added
- **THEN** the list starts with green then red and still has 24 entries

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps duplicate entries
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-389 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/color_input.rs:58`, `crates/bevy_feathers/src/controls/color_input.rs:89`, `crates/bevy_feathers/src/controls/color_input.rs:99`, `crates/bevy_feathers/src/controls/color_input.rs:1144`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-390 Color input settings defaults

When the color input plugin is added, the Hearth feathers color input shall initialise shared settings with the Wheel editing mode and an empty recent colors list.

#### Scenario: Acceptance

- **GIVEN** an app with the color input plugin
- **WHEN** the settings resource is read
- **THEN** the mode is Wheel and the recent colors list is empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that starts in the RG plane mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-390 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/color_input.rs:68`, `crates/bevy_feathers/src/controls/color_input.rs:71`, `crates/bevy_feathers/src/controls/color_input.rs:1338`, `crates/bevy_feathers/src/controls/color_input.rs:1342`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-391 Color input self update

When a color value change targets a color input that observes the self update function, the Hearth feathers color input shall store the new color as its value and copy it to its button swatch.

#### Scenario: Acceptance

- **GIVEN** a color input observing the self update function
- **WHEN** a value change with color blue is triggered on it
- **THEN** its value is blue and its swatch value is blue after one update

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the old value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-391 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/color_input.rs:64`, `crates/bevy_feathers/src/controls/color_input.rs:126`, `crates/bevy_feathers/src/controls/color_input.rs:130`, `crates/bevy_feathers/src/controls/color_input.rs:910`, `crates/bevy_feathers/src/controls/color_input.rs:1351`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-392 Hex entry commits valid colors

If the hex field of a color input holds text that is not a valid hex color on Enter or focus loss, then the Hearth feathers color input shall not emit a value change.

#### Scenario: Acceptance

- **GIVEN** an open color input popup showing hex FF0000
- **WHEN** the hex text is changed to zzz and Enter is pressed
- **THEN** no value change is observed and the value stays red

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits black for the invalid text
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-392 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/color_input.rs:838`, `crates/bevy_feathers/src/controls/color_input.rs:877`, `crates/bevy_feathers/src/controls/color_input.rs:887`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
