# Hearth feathers core plugins, focus outlines, display widgets and containers (bevy_feathers)

## ADDED Requirements

### Requirement: HUI-344 Core plugin setup

When the feathers core plugin is added, the Hearth feathers core plugin shall initialise an empty UI theme, set the default cursor to the system default icon, and add the controls, cursor icon, propagation and focus outline plugins.

#### Scenario: Acceptance

- **GIVEN** an app with the feathers core plugin and no theme inserted
- **WHEN** the app updates once
- **THEN** the UI theme has no token assignments and the default cursor resource is the system default icon

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that installs the dark theme as the default UI theme
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-344 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/lib.rs:55`, `crates/bevy_feathers/src/lib.rs:59`, `crates/bevy_feathers/src/lib.rs:79`, `crates/bevy_feathers/src/lib.rs:100`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-345 Feathers plugin group order

The Hearth feathers plugin group shall add the tab navigation plugin and then the feathers core plugin.

#### Scenario: Acceptance

- **GIVEN** the feathers plugin group
- **WHEN** the group is built
- **THEN** it lists tab navigation first and feathers core second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits the tab navigation plugin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-345 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/lib.rs:132`, `crates/bevy_feathers/src/lib.rs:137`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-346 Controls plugin group contents

The Hearth feathers controls plugin group shall add the alpha pattern plugin and the button, checkbox, color input, color plane, color slider, color swatch, color swatch grid, color wheel, disclosure toggle, list view, menu, number input, radio, scrollbar, select, slider, text input and toggle switch plugins in the Bevy order.

#### Scenario: Acceptance

- **GIVEN** the controls plugin group
- **WHEN** the group is built
- **THEN** it lists 19 plugins starting with alpha pattern and ending with toggle switch, and no virtual keyboard plugin

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that adds a virtual keyboard plugin or drops the color swatch grid plugin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-346 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/mod.rs:49`, `crates/bevy_feathers/src/controls/mod.rs:54`, `crates/bevy_feathers/src/controls/mod.rs:72`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-347 Alpha pattern material fill

When an alpha pattern marker is added to a node that carries an alpha pattern material node, the Hearth feathers renderer shall set that material node to the single shared alpha pattern material.

#### Scenario: Acceptance

- **GIVEN** two color swatches spawned with the alpha pattern marker
- **WHEN** their material nodes are read
- **THEN** both hold the same material handle created at startup

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that creates a new material per swatch
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-347 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/alpha_pattern.rs:29`, `crates/bevy_feathers/src/alpha_pattern.rs:45`, `crates/bevy_feathers/src/alpha_pattern.rs:60`, `crates/bevy_feathers/src/lib.rs:127`, `crates/bevy_feathers/src/controls/color_swatch.rs:91`.

Bridge ops: `gl_create_shader`, `gl_shader_source_arena`, `gl_compile_shader`, `gl_create_program`, `gl_attach_shader`, `gl_link_program`, `gl_use_program`, `gl_uniform_f32v_arena`, `gl_draw_elements`.

### Requirement: HUI-348 Focus outlines follow visible focus

When the input focus, the input focus visibility or the UI theme has changed, the Hearth feathers focus outlines shall run in the content UI set of post update after menu focus and give an outline of width 2 px, offset 2 px and the focus ring color at Base to each focus indicator on a visibly focused entity or its descendants and each focus within indicator on a visibly focused entity or its ancestors, and remove the outline from every other indicator.

#### Scenario: Acceptance

- **GIVEN** the dark theme, a text input container with a focus within indicator whose child text input has focus, and a button with a focus indicator
- **WHEN** focus becomes visible and then focus visibility is cleared
- **THEN** the container gets a 2 px outline at offset 2 px in ACCENT at alpha 0.5, the button has none, and after clearing neither has an outline

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that outlines ancestors of a focus indicator target
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-348 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/focus.rs:48`, `crates/bevy_feathers/src/focus.rs:53`, `crates/bevy_feathers/src/focus.rs:62`, `crates/bevy_feathers/src/focus.rs:76`, `crates/bevy_feathers/src/focus.rs:87`, `crates/bevy_feathers/src/focus.rs:101`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-349 Rounded corners to border radius

When rounded corners are converted to a border radius with a radius value, the Hearth feathers core shall give the selected corners that radius in px and the other corners zero, with All selected by default.

#### Scenario: Acceptance

- **GIVEN** rounded corners Right and a radius of 4
- **WHEN** the border radius is computed
- **THEN** top right and bottom right are 4 px and top left and bottom left are 0 px

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that rounds the left corners for Right
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-349 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/rounded_corners.rs:14`, `crates/bevy_feathers/src/rounded_corners.rs:40`, `crates/bevy_feathers/src/rounded_corners.rs:76`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-350 Label scene fonts and colors

When a label, dim label or field caption label is spawned, the Hearth feathers display shall give the text the regular font at 14 px, 14 px or 11 px and the text main, text dim or text main theme color.

#### Scenario: Acceptance

- **GIVEN** the dark theme
- **WHEN** a dim label with text Name is spawned and one update runs
- **THEN** its font size is 14 px and its text color is LIGHT_GRAY_2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the main text color for dim labels
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-350 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/display/label.rs:22`, `crates/bevy_feathers/src/display/label.rs:36`, `crates/bevy_feathers/src/display/label.rs:50`, `crates/bevy_feathers/src/theme.rs:318`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-351 Themed icons tint by text color

When the text color of an icon marked as themed changes, the Hearth feathers display shall set the icon image tint to that text color and leave untinted icons unchanged.

#### Scenario: Acceptance

- **GIVEN** a disclosure toggle with a themed chevron icon of height 14 px in the dark theme
- **WHEN** the toggle becomes disabled and one update runs
- **THEN** the icon tint equals the text.disabled color LIGHT_GRAY_1 at alpha 0.4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that tints untinted icons as well
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-351 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/display/icon.rs:19`, `crates/bevy_feathers/src/display/icon.rs:32`, `crates/bevy_feathers/src/display/icon.rs:43`, `crates/bevy_feathers/src/lib.rs:108`, `crates/bevy_feathers/src/controls/disclosure_toggle.rs:126`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-352 Container surface contexts

When a pane, subpane or group container part is spawned, the Hearth feathers containers shall propagate a surface context to that part and its descendants of Base for pane headers, Higher for pane and subpane bodies, and Highest for subpane headers and groups.

#### Scenario: Acceptance

- **GIVEN** a group containing a button in the dark theme
- **WHEN** two updates run
- **THEN** the button background equals GRAY_3 lightened by 0.05, the Highest override

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the group children at Base
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-352 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/containers/pane.rs:52`, `crates/bevy_feathers/src/containers/pane.rs:93`, `crates/bevy_feathers/src/containers/subpane.rs:49`, `crates/bevy_feathers/src/containers/subpane.rs:75`, `crates/bevy_feathers/src/containers/group.rs:28`, `crates/bevy_feathers/src/lib.rs:84`, `crates/bevy_feathers/src/theme.rs:265`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-353 Container layout values

When a container part is spawned, the Hearth feathers containers shall apply the Bevy layout, including a header minimum height of 30 px, body padding of 6 px with row gap 4 px, a flex spacer with flex grow 1, and a pane header divider 1 px wide extending 6 px above and below.

#### Scenario: Acceptance

- **GIVEN** a pane with a header and a body
- **WHEN** the UI layout runs
- **THEN** the header is at least 30 px tall and the body content is inset 6 px

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that gives the flex spacer a flex grow of 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-353 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/containers/pane.rs:45`, `crates/bevy_feathers/src/containers/pane.rs:71`, `crates/bevy_feathers/src/containers/pane.rs:89`, `crates/bevy_feathers/src/containers/subpane.rs:69`, `crates/bevy_feathers/src/containers/group.rs:59`, `crates/bevy_feathers/src/containers/flex_spacer.rs:9`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
