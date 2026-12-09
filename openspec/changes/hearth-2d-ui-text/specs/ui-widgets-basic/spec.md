# Hearth basic UI widgets (image, text, inline image, editable text sizing, viewport, button, label)

## ADDED Requirements

### Requirement: HUI-184 Image node defaults and builders

The Hearth UI widgets shall give a default image node a white tint, the transparent image handle, no atlas, no flips, no rect, auto image mode and the content visual box, and make each image node builder set the image, color, atlas, flip, rect, mode or visual box field it names.

#### Scenario: Acceptance

- **GIVEN** no inputs
- **WHEN** a default image node is built and a solid color node of red with flip x is built
- **THEN** the default has white tint and auto mode, and the second has red tint, the default image handle and flip x true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the tint to black
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-184 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/widget/image.rs:18`, `crates/bevy_ui/src/widget/image.rs:47`, `crates/bevy_ui/src/widget/image.rs:74`, `crates/bevy_ui/src/widget/image.rs:85`, `crates/bevy_ui/src/widget/image.rs:99`, `crates/bevy_ui/src/widget/image.rs:109`, `crates/bevy_ui/src/widget/image.rs:179`, `crates/bevy_ui/src/widget/image.rs:192`, `crates/bevy_ui/src/widget/image.rs:238`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-185 Image measure keeps aspect ratio

When an image node is measured, the Hearth UI widgets shall widen the resolved axis sizes by the visual box inset, derive a missing axis from the style aspect ratio or else the image aspect ratio, take the image size for an axis still unknown, clamp each axis to the min and max sizes, subtract the visual box inset and floor the result at zero.

#### Scenario: Acceptance

- **GIVEN** an image measure of size 200 by 100 with the content visual box and a known width of 100
- **WHEN** the measure runs
- **THEN** the result is 100 by 50

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the image aspect ratio
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-185 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/widget/image.rs:268`, `crates/bevy_ui/src/widget/image.rs:320`, `crates/bevy_ui/src/widget/image.rs:342`, `crates/bevy_ui/src/widget/image.rs:355`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-186 Image content size follows texture size

When the image content size update runs, the Hearth UI widgets shall set the image node size of each auto mode image node without text, whose image is not the transparent image and whose size is known, to the rect size, the atlas rect size or the texture size, install on a change of size, target, content size or image a measure of that size times the target scale factor, and clear the measure of a changed image node in another mode or with the transparent image.

#### Scenario: Acceptance

- **GIVEN** an auto mode image node of a 64 by 32 texture at target scale factor 2
- **WHEN** the image content size update runs
- **THEN** the image node size is 64 by 32 and the measure size is 128 by 64

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that installs a measure for the transparent image
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-186 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/widget/image.rs:372`, `crates/bevy_ui/src/widget/image.rs:386`, `crates/bevy_ui/src/widget/image.rs:396`, `crates/bevy_ui/src/widget/image.rs:404`, `crates/bevy_ui/src/widget/image.rs:411`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-187 Text node defaults

The Hearth UI widgets shall make a text node require a node, text layout, font, color, line height, letter spacing, text node flags, content size and enabled font hinting, start its flags with a measure and a recompute pending, read and write UI text spans through the text reader and writer for the text root, and give a default text shadow an offset of 4 by 4 and color linear black with alpha 0.75.

#### Scenario: Acceptance

- **GIVEN** no inputs
- **WHEN** a text entity is spawned from the string hello and a default text shadow is built
- **THEN** the entity has a content size and enabled hinting, its text reads hello, and the shadow offset is 4 by 4 with alpha 0.75

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that spawns text without a content size
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-187 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/widget/text.rs:116`, `crates/bevy_ui/src/widget/text.rs:128`, `crates/bevy_ui/src/widget/text.rs:132`, `crates/bevy_ui/src/widget/text.rs:46`, `crates/bevy_ui/src/widget/text.rs:171`, `crates/bevy_ui/src/widget/text.rs:181`, `crates/bevy_ui/src/widget/text.rs:184`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-188 Text measure fits available width

When a text node is measured, the Hearth UI widgets shall take the known width, or else a definite available width raised to the min content width and then capped at the max content width, or the min or max content width for min or max content space, clamp it to the style min and max widths, lay out the text at that width only for an unknown height with a known width or definite available width, use the min or max content height otherwise, and round the result up.

#### Scenario: Acceptance

- **GIVEN** text with min content width 40 and max content width 120, measured with no known size and max content available width
- **WHEN** the measure runs
- **THEN** the width is 120 and the height is the max content height rounded up, and no text layout buffer is requested

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that requests a layout buffer for max content space
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-188 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/widget/text.rs:187`, `crates/bevy_ui/src/widget/text.rs:194`, `crates/bevy_ui/src/widget/text.rs:205`, `crates/bevy_ui/src/widget/text.rs:242`, `crates/bevy_ui/src/widget/text.rs:274`, `crates/bevy_ui/src/layout/ui_surface.rs:409`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-189 Text measure rebuilt on text changes

When the text, spans, target, rem size or scale factor of a text node changes, its content size is added or a measure rebuild is pending, the Hearth UI widgets shall rebuild its measure as a fixed measure of the max content size for no-wrap text that is reinstalled only for a new size or a newly added content size, and as a text measure otherwise, keep a measure rebuild pending for a missing font, a missing font family or a degenerate scale factor, and log an error, skip the node for this frame and keep the measure rebuild pending for a glyph or atlas failure.

Deviation from Bevy v0.20.1: Bevy panics and terminates the process when measure creation fails with FailedToAddGlyph, FailedToGetGlyphImage, MissingAtlasLayout, MissingAtlasTexture or InconsistentAtlasState; Hearth logs an error, skips the node this frame and retries next frame, because a text error must not terminate the app, citing `crates/bevy_ui/src/widget/text.rs:375` (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** a no-wrap text node whose measure creation fails with a missing atlas texture, and empty text node flags
- **WHEN** the measure system runs for two frames and a no-wrap size of 100 by 20 is cached twice and then 101 by 20 is cached
- **THEN** the app keeps running, an error is logged, the node keeps a measure rebuild pending, and the three cache calls report changed, unchanged and changed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that terminates the process on a missing atlas texture during measure creation, as Bevy v0.20.1 does
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-189 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/widget/text.rs:34`, `crates/bevy_ui/src/widget/text.rs:58`, `crates/bevy_ui/src/widget/text.rs:322`, `crates/bevy_ui/src/widget/text.rs:345`, `crates/bevy_ui/src/widget/text.rs:366`, `crates/bevy_ui/src/widget/text.rs:375`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
### Requirement: HUI-190 Text layout fills computed node bounds

When the computed node or font hinting of a text node changes or a recompute is pending while no measure rebuild is pending, the Hearth UI widgets shall lay out the text inside the content box size, or unbounded for no-wrap text, keep the recompute pending for a missing font, a missing font family or a degenerate scale factor, clear the text layout info after a glyph image failure, and log an error, skip the node for this frame and keep the recompute pending for a glyph add or atlas failure.

Deviation from Bevy v0.20.1: Bevy panics and terminates the process when text layout fails with FailedToAddGlyph, MissingAtlasLayout, MissingAtlasTexture or InconsistentAtlasState; Hearth logs an error, skips the node this frame and retries next frame, because a text error must not terminate the app, citing `crates/bevy_ui/src/widget/text.rs:449` (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** a wrapping text node with a content box of 200 by 50 and a loaded font, and a second text node whose glyph cannot be added to the atlas
- **WHEN** the text system runs
- **THEN** the first node has text layout bounds 200 by 50 with its recompute flag cleared, an error is logged for the second node, its recompute flag stays set, and the app keeps running

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that terminates the process when a glyph cannot be added to the atlas, as Bevy v0.20.1 does
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-190 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/widget/text.rs:389`, `crates/bevy_ui/src/widget/text.rs:406`, `crates/bevy_ui/src/widget/text.rs:412`, `crates/bevy_ui/src/widget/text.rs:436`, `crates/bevy_ui/src/widget/text.rs:449`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
### Requirement: HUI-191 Inline image box size

When an inline image changes, the Hearth UI widgets shall size its inline box from the set width and height with an unset axis derived from the image aspect ratio, and mark the box out of flow with size 0 by 0 for a missing image or a size that is not finite and positive.

#### Scenario: Acceptance

- **GIVEN** an image of size 5 by 10
- **WHEN** box sizes are resolved for width 20 and height 10, for width 10 only and for height 10 only
- **THEN** the sizes are 20 by 10, 10 by 20 and 5 by 10

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the aspect ratio for a single set axis
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-191 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/widget/inline_image.rs:24`, `crates/bevy_ui/src/widget/inline_image.rs:44`, `crates/bevy_ui/src/widget/inline_image.rs:60`, `crates/bevy_ui/src/widget/inline_image.rs:79`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-192 Editable text visible size

When the visible lines, visible width, font, line height, target or rem size of an editable text changes, the Hearth UI widgets shall set its measured height to visible lines times the resolved line height times the scale factor and its measured width to visible width times the advance of the digit zero in the first matching font times the scale factor, and clear the content size of an editable text for which neither value resolves.

#### Scenario: Acceptance

- **GIVEN** an editable text with 3 visible lines, line height 20 pixels and target scale factor 2
- **WHEN** the content size update runs and the layout measures the node with no known size
- **THEN** the measured height is 120

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses the font size instead of the line height
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-192 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/widget/text_input_layout.rs:38`, `crates/bevy_ui/src/widget/text_input_layout.rs:43`, `crates/bevy_ui/src/widget/text_input_layout.rs:81`, `crates/bevy_ui/src/widget/text_input_layout.rs:171`, `crates/bevy_ui/src/widget/text_input_layout.rs:184`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-193 Editable text style sync

When the font, line height, layout, target or rem size of an editable text changes, the Hearth UI widgets shall copy the target scale factor, the resolved font size, the font family, weight, width, style, features, variations and smoothing, the line height, the alignment and the word break, overflow wrap and wrap mode for its line break setting into the editor styles.

#### Scenario: Acceptance

- **GIVEN** an editable text with line break set to no wrap
- **WHEN** the style sync runs
- **THEN** the editor styles hold word break normal, overflow wrap normal and wrap mode no wrap

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the editor wrapping
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-193 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/widget/text_input_layout.rs:192`, `crates/bevy_ui/src/widget/text_input_layout.rs:206`, `crates/bevy_ui/src/widget/text_input_layout.rs:257`, `crates/bevy_ui/src/widget/text_input_layout.rs:268`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-194 Editable text layout and viewport sync

When the content box size of an editable text node differs from its viewport size, the Hearth UI widgets shall set the editor viewport size to the content box size and the editor width to the content box width.

#### Scenario: Acceptance

- **GIVEN** an editable text node whose content box grows from 100 by 20 to 150 by 20
- **WHEN** the viewport sync runs
- **THEN** the viewport size is 150 by 20 and the editor width is 150

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the old editor width
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-194 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/widget/text_input_layout.rs:288`, `crates/bevy_ui/src/widget/text_input_layout.rs:291`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-195 Editable text cursor blink and reveal

While an editable text has input focus, the Hearth UI widgets shall show its cursor with width equal to the cursor width times the font size in the first half of each blink period, restart the blink timer on a focus change, a layout change or a full period, reveal the caret in the viewport on a focus change, and clamp the viewport inside the scrollable layout size.

#### Scenario: Acceptance

- **GIVEN** a focused editable text with blink period 1 second, cursor width 0.1 and font size 20
- **WHEN** the layout update runs at 0.2 seconds and at 0.7 seconds following the focus change
- **THEN** the cursor is 2 pixels wide and visible at 0.2 seconds and hidden at 0.7 seconds, and an unfocused editable text reports a hidden zero width cursor

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that shows the cursor of an unfocused editable text
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-195 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/widget/text_input_layout.rs:323`, `crates/bevy_ui/src/widget/text_input_layout.rs:523`, `crates/bevy_ui/src/widget/text_input_layout.rs:528`, `crates/bevy_ui/src/widget/text_input_layout.rs:536`, `crates/bevy_ui/src/widget/text_input_layout.rs:543`, `crates/bevy_ui/src/widget/text_input_layout.rs:551`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-196 Viewport node resizes its render target

When the computed node or the viewport node of a viewport node changes, the Hearth UI widgets shall resize the image render target of its camera to the node size truncated to whole pixels with each axis at least 1, set the viewport camera to none for a camera entity without a render target, and log an error and skip the viewport node for a render target image that is not in the image assets.

Deviation from Bevy v0.20.1: Bevy calls unwrap on the image asset lookup and terminates the process when the render target image is missing from the image assets; Hearth logs an error, skips that viewport node and keeps running, because a missing asset must not terminate the app, citing `crates/bevy_ui/src/widget/viewport.rs:188` (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** a viewport node of size 0 by 300 whose camera renders to an image, and a second viewport node whose camera renders to an image handle with no loaded asset
- **WHEN** the render target size update runs
- **THEN** the first image size is 1 by 300, an error is logged for the second node, and the app keeps running

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that terminates the process on the missing render target image, as Bevy v0.20.1 does
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-196 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/widget/viewport.rs:166`, `crates/bevy_ui/src/widget/viewport.rs:179`, `crates/bevy_ui/src/widget/viewport.rs:187`, `crates/bevy_ui/src/widget/viewport.rs:188`, `crates/bevy_ui/src/widget/viewport.rs:43`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
### Requirement: HUI-197 Button and label markers

The Hearth UI widgets shall make the deprecated button marker require a node, a blocking focus policy and an interaction state of none, and provide a label marker that gives text the accessibility label role.

#### Scenario: Acceptance

- **GIVEN** no inputs
- **WHEN** an entity is spawned with the button marker
- **THEN** the entity has a node, focus policy block and interaction none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that gives buttons a pass focus policy
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-197 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/widget/button.rs:19`, `crates/bevy_ui/src/widget/button.rs:30`, `crates/bevy_ui/src/widget/label.rs:7`, `crates/bevy_ui/src/accessibility.rs:159`, `crates/bevy_ui/src/focus.rs:72`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-450 Editable text layout info rebuild

When the editor layout generation or the font hinting of an editable text changes, the Hearth UI widgets shall rewrite its text layout info with the layout scale and size and the glyphs, run geometry, preedit underline rectangles and selection rectangles of the new layout, extending each selection rectangle that ends above the next one down to the top of the next one.

#### Scenario: Acceptance

- **GIVEN** an editable text whose new layout has selection rectangles spanning y 0 to 18 and y 20 to 38
- **WHEN** the editable text layout update runs after the layout generation changed
- **THEN** the first selection rectangle spans y 0 to 20 and the second spans y 20 to 38

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the gap between selection rectangles
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-450 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/widget/text_input_layout.rs:301`, `crates/bevy_ui/src/widget/text_input_layout.rs:357`, `crates/bevy_ui/src/widget/text_input_layout.rs:362`, `crates/bevy_ui/src/widget/text_input_layout.rs:497`, `crates/bevy_ui/src/widget/text_input_layout.rs:504`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
