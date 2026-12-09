# Hearth UI debug overlay

## ADDED Requirements

### Requirement: HUI-240 Debug options defaults and toggle

Where the bevy_ui_debug feature is enabled, the Hearth UI debug overlay shall default its global and per-node options to disabled, line width 1, border box outline on, padding, content and scrollbar outlines off, no color override and hidden, clipped and sharp-corner display off, and invert the enabled flag on toggle.

#### Scenario: Acceptance

- **GIVEN** a default global UI debug options resource
- **WHEN** toggle is called twice
- **THEN** enabled reads true after the first call and false after the second, and line width reads 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the overlay to enabled
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-240 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:22`, `crates/bevy_ui_render/src/debug_overlay.rs:41`, `crates/bevy_ui_render/src/debug_overlay.rs:65`, `crates/bevy_ui_render/src/debug_overlay.rs:70`, `crates/bevy_ui_render/src/debug_overlay.rs:109`, `crates/bevy_ui_render/src/debug_overlay.rs:133`, `crates/bevy_ui_render/src/debug_overlay.rs:138`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-241 Debug outlines draw above all UI

Where the bevy_ui_debug feature is enabled, the Hearth UI debug overlay shall extract outlines for each changed node whose per-node debug options, or else the global options, are enabled, with sort key equal to the UI stack length plus the node stack index, in the override color or else a per-entity dispersed hue, with the node clip removed for options with clipped display on.

#### Scenario: Acceptance

- **GIVEN** a UI stack of 10 nodes and a node with stack index 4 and a per-node debug option enabled while the global option is disabled
- **WHEN** the debug overlay is extracted
- **THEN** the node outline exists with sort key 14

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores a per-node debug option that overrides the global option
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-241 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/debug_overlay.rs:172`, `crates/bevy_ui_render/src/lib.rs:283`, `crates/bevy_ui_render/src/debug_overlay.rs:200`, `crates/bevy_ui_render/src/debug_overlay.rs:212`, `crates/bevy_ui_render/src/debug_overlay.rs:215`, `crates/bevy_ui_render/src/debug_overlay.rs:234`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-242 Hidden node outlines need show hidden

If a UI node is not visible and its effective debug options have hidden display off, then the Hearth UI debug overlay shall not extract outlines for that node.

#### Scenario: Acceptance

- **GIVEN** an invisible node with debug enabled, once with show hidden off and once on
- **WHEN** the debug overlay is extracted
- **THEN** no outline exists in the first case and an outline exists in the second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that outlines hidden nodes with show hidden off
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-242 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/debug_overlay.rs:204`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-243 Debug outlines follow selected boxes

Where debug outlines are enabled for a UI node, the Hearth UI debug overlay shall outline each non-empty border box with the node radii, padding box with the inner radii, content box with square corners and scrollbar gutter and thumb with square corners for each box option that is on, drawing every outline with square corners for options with sharp-corner display (ignore border radius) on, with line width divided by the node inverse scale factor.

Deviation from Bevy v0.20.1: Bevy never reads ignore_border_radius and always draws the border box with the node radii and the padding box with the inner radii, although the field is documented to draw sharp corners; Hearth honours the documented contract and uses zero radii when the option is on, citing `crates/bevy_ui_render/src/debug_overlay.rs:60`, `crates/bevy_ui_render/src/debug_overlay.rs:128`, `crates/bevy_ui_render/src/debug_overlay.rs:257` (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** a 100 by 40 node with border 5, padding 5, scale factor 2 and border, padding and content outlines on with line width 1
- **WHEN** the debug overlay is extracted
- **THEN** three outlines of sizes 100 by 40, 90 by 30 and 80 by 20 exist with line thickness 2, and with a node border radius of 8 and ignore border radius on, all three outlines have corner radius 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that, like Bevy v0.20.1, ignores the ignore border radius option and draws the border box outline with radius 8
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-243 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/debug_overlay.rs:216`, `crates/bevy_ui_render/src/debug_overlay.rs:220`, `crates/bevy_ui_render/src/debug_overlay.rs:254`, `crates/bevy_ui_render/src/debug_overlay.rs:260`, `crates/bevy_ui_render/src/debug_overlay.rs:267`, `crates/bevy_ui_render/src/debug_overlay.rs:275`, `crates/bevy_ui_render/src/debug_overlay.rs:60`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
