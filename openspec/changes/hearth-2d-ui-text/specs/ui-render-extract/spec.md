# Hearth UI render extraction and stacking order

## ADDED Requirements

### Requirement: HUI-209 Stack z offsets order node layers

The Hearth UI renderer shall give each extracted UI item the sort key of its node stack index plus its layer offset, with box shadow -0.1, background color and outer color 0.0, border and outline 0.01, background gradient 0.02, border gradient 0.03, image, viewport and texture slice 0.04, material 0.05 by default, text selection 0.055, text glyphs, text shadows and text background colors 0.06, strikethrough, underline and preedit underline 0.07, text cursor 0.08 and inline image 0.09, and sort the phase stably so items with equal keys keep their extraction order.

#### Scenario: Acceptance

- **GIVEN** a node with stack index 3 that has a box shadow, a background color, a border and an image
- **WHEN** the UI phase is queued and sorted
- **THEN** the sort keys are 2.9, 3.0, 3.01 and 3.04 and the draw order is shadow, background, border, image

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that draws a node border below its background color
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-209 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:117`, `crates/bevy_ui_render/src/lib.rs:774`, `crates/bevy_ui_render/src/lib.rs:1134`, `crates/bevy_ui_render/src/box_shadow.rs:455`, `crates/bevy_ui_render/src/gradient.rs:761`, `crates/bevy_ui_render/src/render_pass.rs:134`, `crates/bevy_ui_render/src/lib.rs:1700`, `crates/bevy_ui_render/src/lib.rs:1880`, `crates/bevy_ui_render/src/lib.rs:1951`, `crates/bevy_ui_render/src/text.rs:294`, `crates/bevy_ui_render/src/ui_texture_slice_pipeline.rs:466`, `crates/bevy_ui_render/src/ui_material.rs:116`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-210 Extract sets run in Bevy order

When the UI render plugin is added, the Hearth UI renderer shall run its extraction sets in the order changes, camera views, box shadows, backgrounds, viewport nodes, images, texture slices, borders, text backgrounds, text shadows, text, cursor, debug and inline images, run gradient extraction after background extraction, and add the texture slicer, gradient and box shadow plugins.

#### Scenario: Acceptance

- **GIVEN** an app with the UI render plugin and a render sub-app
- **WHEN** the extract schedule is built
- **THEN** the change extraction system runs before the camera view extraction and the text shadow extraction runs before the text extraction

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that extracts text before text shadows so shadows draw over glyphs
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-210 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:133`, `crates/bevy_ui_render/src/lib.rs:245`, `crates/bevy_ui_render/src/lib.rs:305`, `crates/bevy_ui_render/src/gradient.rs:59`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-211 Changed nodes are extracted again

When a render-relevant component of a UI node changes or is removed, or the global UI debug options change in a build with the bevy_ui_debug feature (which counts as a change of every UI node), the Hearth UI renderer shall despawn every render item previously extracted for that node, mark the node changed for the other extraction systems, and mark changed the nearest ancestor text node of a changed text span or inline box.

#### Scenario: Acceptance

- **GIVEN** a text node T with child text span S whose text color is red, both already extracted
- **WHEN** the text color of S changes to blue
- **THEN** S and T are both in the changed set and the old render items of T are despawned before new ones are extracted

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the stale glyph items of the ancestor text node after a span color change
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-211 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:408`, `crates/bevy_ui_render/src/lib.rs:439`, `crates/bevy_ui_render/src/lib.rs:672`, `crates/bevy_ui_render/src/lib.rs:690`, `crates/bevy_ui_render/src/lib.rs:583`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-212 Image asset change marks image node

When the image asset or texture atlas layout used by an image node changes, the Hearth UI renderer shall mark that image node changed in PostUpdate after the UI content set and keep the node texture atlas layout component equal to the image node atlas layout.

#### Scenario: Acceptance

- **GIVEN** an image node whose image asset is loaded
- **WHEN** the image asset is modified
- **THEN** the image node reads as changed in that PostUpdate and is re-extracted in the next extraction

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps drawing the old texture size after the image asset is replaced
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-212 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/image.rs:49`, `crates/bevy_ui_render/src/image.rs:53`, `crates/bevy_ui_render/src/image.rs:72`, `crates/bevy_ui_render/src/lib.rs:218`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-213 UI camera view uses top left origin

While a 2D or 3D camera is active with a nonzero physical target size, the Hearth UI renderer shall maintain one UI view for it with subview index 1, an orthographic projection with origin at the top left of the physical viewport and far plane 1000, and a view translation of z 999.9.

#### Scenario: Acceptance

- **GIVEN** an active 2D camera with physical viewport 800 by 600
- **WHEN** camera views are extracted
- **THEN** the UI view maps point 0,0 to clip -1,1 and point 800,600 to clip 1,-1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses a bottom left origin for the UI projection
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-213 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:1205`, `crates/bevy_ui_render/src/lib.rs:1209`, `crates/bevy_ui_render/src/lib.rs:1216`, `crates/bevy_ui_render/src/lib.rs:1247`, `crates/bevy_ui_render/src/lib.rs:1287`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-214 Nodes without render camera are skipped

If a UI node has no target camera or its target camera has no render entity, then the Hearth UI renderer shall not extract any render item for that node.

#### Scenario: Acceptance

- **GIVEN** a UI node targeting a camera entity that was never synced to the render world
- **WHEN** backgrounds are extracted
- **THEN** no extracted item exists for the node and the mapper current camera is none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that extracts nodes for a camera without a render entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-214 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:312`, `crates/bevy_ui_render/src/lib.rs:761`, `crates/bevy_ui_render/src/lib.rs:1092`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-215 Background and border extraction

When a visible UI node has a background, outer color, border color or outline that is not fully transparent, the Hearth UI renderer shall extract one rectangle per non-transparent fill of a non-empty node, one inverted rectangle for the outer color, one border item per distinct non-transparent side color of a node with nonzero border and display not none with equal side colors merged into one item, and one outline item with all border flags for a positive outline width.

#### Scenario: Acceptance

- **GIVEN** a node with border width 2 on all sides, left and top border color red, right and bottom border color blue
- **WHEN** borders are extracted
- **THEN** two border items exist, red with flags 768 and blue with flags 3072

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits four border items for two distinct colors
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-215 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:713`, `crates/bevy_ui_render/src/lib.rs:749`, `crates/bevy_ui_render/src/lib.rs:795`, `crates/bevy_ui_render/src/lib.rs:1050`, `crates/bevy_ui_render/src/lib.rs:1115`, `crates/bevy_ui_render/src/lib.rs:1166`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-216 Image viewport and inline image extraction

While an image node is visible with a non-sliced, non-tiled image mode, a color that is not fully transparent, an image other than the transparent image handle and a visual box of positive size, the Hearth UI renderer shall extract one textured rectangle centered in its visual box, sized for Auto mode as the source size times the smaller ratio of visual box size to source size, or as the full visual box for a zero source dimension or a mode other than Auto.

#### Scenario: Acceptance

- **GIVEN** an Auto mode image node with source size 200 by 100 and content box 100 by 100
- **WHEN** images are extracted
- **THEN** one image item of size 100 by 50 centered in the content box exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stretches Auto mode images to the full visual box
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-216 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:903`, `crates/bevy_ui_render/src/lib.rs:947`, `crates/bevy_ui_render/src/lib.rs:960`, `crates/bevy_ui_render/src/lib.rs:983`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-217 Text glyph runs split per atlas

When a visible non-empty text node is extracted, the Hearth UI renderer shall emit one glyph item for each run of consecutive glyphs sharing an atlas texture, colored white for non alpha-mask glyphs, any configured cursor style selected text color for glyphs whose rectangle lies inside a selection rectangle, and their section text color otherwise, and, for a node with a text shadow, first emit shadow glyph items split on each section or atlas change, in the shadow color and offset by the shadow offset divided by the node inverse scale factor, at the same text sort key.

#### Scenario: Acceptance

- **GIVEN** a text node with 5 glyphs where glyphs 0 to 2 use atlas A and glyphs 3 to 4 use atlas B
- **WHEN** text is extracted
- **THEN** two glyph items exist with 3 and 2 glyphs and images A and B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits all glyphs of a text node as one item bound to the first atlas
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-217 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:1468`, `crates/bevy_ui_render/src/lib.rs:1561`, `crates/bevy_ui_render/src/lib.rs:1584`, `crates/bevy_ui_render/src/lib.rs:1663`, `crates/bevy_ui_render/src/lib.rs:1687`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-218 Text decorations cursor and selection

When a visible non-empty text node is extracted, the Hearth UI renderer shall extract strikethrough and underline rectangles per run in the decoration color or else the section text color, selection rectangles for a non-static node with a not fully transparent selection color in the focused selection color only for a focused Editable node and in the unfocused selection color otherwise with corner radius equal to the rectangle height times the selection radius clamped to 0 to 0.5, a cursor rectangle for a non-static node whose layout cursor is visible and non-empty with a not fully transparent cursor color, and preedit underline rectangles in the text color for an editable node.

#### Scenario: Acceptance

- **GIVEN** an editable text node with underline and no underline color, text color green, not focused, and one selection rectangle of height 20 with selection radius 1.0
- **WHEN** text decorations and the cursor are extracted
- **THEN** the underline item is green and the selection item uses the unfocused selection color with corner radius 10

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that draws a cursor on a static text node
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-218 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:1790`, `crates/bevy_ui_render/src/lib.rs:1901`, `crates/bevy_ui_render/src/lib.rs:1937`, `crates/bevy_ui_render/src/text.rs:37`, `crates/bevy_ui_render/src/text.rs:103`, `crates/bevy_ui_render/src/text.rs:114`, `crates/bevy_ui_render/src/text.rs:189`, `crates/bevy_ui_render/src/text.rs:225`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-219 Inactive camera UI view is removed

When a 2D or 3D camera with a UI view becomes inactive, loses its viewport, main pass format or nonzero target size, or loses its Camera component, the Hearth UI renderer shall despawn that UI view and drop its UI render phase, and for a camera that still has a Camera component remove the UI camera view, UI anti-alias and box shadow samples components from its render entity.

#### Scenario: Acceptance

- **GIVEN** an active 2D camera with an extracted UI view
- **WHEN** the camera is set inactive and camera views are extracted
- **THEN** the UI view entity no longer exists and no UI render phase remains for that camera

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps drawing UI for an inactive camera
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-219 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:1273`, `crates/bevy_ui_render/src/lib.rs:1349`, `crates/bevy_ui_render/src/lib.rs:1365`, `crates/bevy_ui_render/src/lib.rs:1380`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-220 Camera mapper caches last lookup

When the UI camera mapper maps a target camera, the Hearth UI renderer shall return the render entity of that camera, reuse the cached render entity for a repeat of the last mapped camera, and report the last mapped camera as the current camera.

#### Scenario: Acceptance

- **GIVEN** camera C1 synced to render entity R1 and a fresh mapper
- **WHEN** C1 is mapped twice
- **THEN** both calls return R1 and the current camera is C1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the render entity of the previously mapped camera for a different camera
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-220 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:320`, `crates/bevy_ui_render/src/lib.rs:341`, `crates/bevy_ui_render/src/lib.rs:343`, `crates/bevy_ui_render/src/lib.rs:353`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-221 Viewport and inline images are drawn

While a UI node is visible and non-empty, the Hearth UI renderer shall extract one white textured rectangle of the node size at the image layer offset for a viewport node whose camera renders to an image, and one textured rectangle at the inline image layer offset for each inline image of the node text layout with a non-empty box, a not fully transparent color and an image other than the transparent handle, placed at the content box minimum plus the inline box center.

#### Scenario: Acceptance

- **GIVEN** a 200 by 100 viewport node whose camera renders to image I
- **WHEN** viewport nodes are extracted
- **THEN** one white item of size 200 by 100 with image I exists at the image layer offset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips viewport nodes whose camera renders to an image
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-221 fails

Source: Bevy v0.20.1 `crates/bevy_ui_render/src/lib.rs:1384`, `crates/bevy_ui_render/src/lib.rs:1427`, `crates/bevy_ui_render/src/lib.rs:1431`, `crates/bevy_ui_render/src/lib.rs:824`, `crates/bevy_ui_render/src/lib.rs:864`, `crates/bevy_ui_render/src/lib.rs:882`.

Bridge ops: `gl_framebuffer_texture_2d`.
