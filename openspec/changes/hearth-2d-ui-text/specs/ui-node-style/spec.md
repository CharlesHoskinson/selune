# Hearth UI node style components and their defaults

## ADDED Requirements

### Requirement: HUI-114 Overflow clip margin defaults

The Hearth UI node style shall make OverflowClipMargin default to the padding box with margin 0, build content box, padding box and border box margins with margin 0, and replace only the margin in with_margin.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** OverflowClipMargin default and content_box with_margin 4 are built
- **THEN** they are padding box margin 0 and content box margin 4

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the visual box to the content box
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-114 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:1691`, `crates/bevy_ui/src/ui_node.rs:1700`, `crates/bevy_ui/src/ui_node.rs:1706`, `crates/bevy_ui/src/ui_node.rs:1731`, `crates/bevy_ui/src/ui_node.rs:1745`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-115 Node field defaults

The Hearth UI node style shall make a default Node have Auto insets, width, height, min and max sizes and flex basis, flex grow 0, flex shrink 1, Px 0 margin, padding, border and gaps, zero border radius, no aspect ratio, scrollbar width 0, left-to-right direction and empty grid track lists.

#### Scenario: Acceptance

- **GIVEN** a default Node
- **WHEN** its fields are read
- **THEN** width is Auto, flex shrink is 1, margin is Px 0 on every side, row gap is Px 0 and grid template rows is empty

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults flex shrink to 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-115 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:815`, `crates/bevy_ui/src/ui_node.rs:861`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-116 Layout enum defaults

The Hearth UI node style shall default Display to Flex, BoxSizing to BorderBox, PositionType to Relative, FlexDirection to Row, FlexWrap to NoWrap, GridAutoFlow to Row and InlineDirection to Ltr.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** the defaults of the layout enums are read
- **THEN** they are Flex, BorderBox, Relative, Row, NoWrap, Row and Ltr

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults BoxSizing to ContentBox
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-116 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:875`, `crates/bevy_ui/src/ui_node.rs:1472`, `crates/bevy_ui/src/ui_node.rs:1499`, `crates/bevy_ui/src/ui_node.rs:1528`, `crates/bevy_ui/src/ui_node.rs:1771`, `crates/bevy_ui/src/ui_node.rs:1798`, `crates/bevy_ui/src/ui_node.rs:1834`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-117 Node inserts required components

When a Node is inserted on an entity, the Hearth UI node style shall also insert default ComputedNode, ComputedStackIndex, ContentSize, ComputedUiTargetCamera, ComputedUiRenderTargetInfo, UiTransform, BackgroundColor, BorderColor, FocusPolicy, ScrollPosition, Visibility, ZIndex and EmSize components that the entity lacks.

#### Scenario: Acceptance

- **GIVEN** an empty entity
- **WHEN** a default Node is inserted
- **THEN** the entity has a default ComputedNode, an identity UiTransform, a transparent BackgroundColor and ZIndex 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits ScrollPosition from the required set
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-117 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:463`, `crates/bevy_ui/src/ui_node.rs:485`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-118 Override clip and fixed nodes

When a UI node whose Display is not None has OverrideClip or FixedNode, the Hearth UI node style shall discard the clip inherited from its ancestors, with FixedNode also inserting a default Node.

#### Scenario: Acceptance

- **GIVEN** a parent with Overflow clip and a child with OverrideClip
- **WHEN** clipping is updated
- **THEN** the child has no inherited clip rect

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the ancestor clip on an OverrideClip node
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-118 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:2846`, `crates/bevy_ui/src/ui_node.rs:3538`, `crates/bevy_ui/src/layout/clipping.rs:64`, `crates/bevy_ui/src/layout/clipping.rs:69`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-119 Alignment enum defaults

The Hearth UI node style shall default AlignItems, JustifyItems, AlignContent and JustifyContent to Default and AlignSelf and JustifySelf to Auto.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** the defaults of the six alignment enums are read
- **THEN** AlignItems, JustifyItems, AlignContent and JustifyContent are Default and AlignSelf and JustifySelf are Auto

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults AlignItems to Stretch
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-119 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:932`, `crates/bevy_ui/src/ui_node.rs:1020`, `crates/bevy_ui/src/ui_node.rs:1108`, `crates/bevy_ui/src/ui_node.rs:1196`, `crates/bevy_ui/src/ui_node.rs:1288`, `crates/bevy_ui/src/ui_node.rs:1394`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-120 Safe alignment conversion

When to_safe is applied to an alignment value, the Hearth UI node style shall map Start, Center, End, FlexStart and FlexEnd to their Safe variants and keep every other value, with is_safe true only for the Safe variants.

#### Scenario: Acceptance

- **GIVEN** AlignItems Center, AlignItems Baseline and JustifyContent SpaceBetween
- **WHEN** to_safe and is_safe are applied
- **THEN** the results are CenterSafe, Baseline and SpaceBetween, and is_safe is true only for CenterSafe

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that maps Baseline to StartSafe
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-120 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:935`, `crates/bevy_ui/src/ui_node.rs:956`, `crates/bevy_ui/src/ui_node.rs:1023`, `crates/bevy_ui/src/ui_node.rs:1038`, `crates/bevy_ui/src/ui_node.rs:1291`, `crates/bevy_ui/src/ui_node.rs:1314`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-121 Overflow constructors

The Hearth UI node style shall make Overflow default to Visible on both axes, build visible, clip, hidden and scroll with that axis value on both axes and their x and y forms with the other axis Visible, and report an Overflow visible only for both axes Visible.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** Overflow clip_x, scroll and the default are built
- **THEN** clip_x is Clip and Visible and not visible, scroll is Scroll and Scroll, and the default is visible

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sets the other axis of clip_x to Hidden
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-121 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:1545`, `crates/bevy_ui/src/ui_node.rs:1553`, `crates/bevy_ui/src/ui_node.rs:1559`, `crates/bevy_ui/src/ui_node.rs:1575`, `crates/bevy_ui/src/ui_node.rs:1615`, `crates/bevy_ui/src/ui_node.rs:1619`, `crates/bevy_ui/src/ui_node.rs:1669`, `crates/bevy_ui/src/ui_node.rs:1672`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-122 Grid track constructors

When a grid track constructor is called, the Hearth UI node style shall set equal min and max sizing for px, percent, em, rem, viewport, min-content, max-content and auto tracks, an Auto min with a Fraction max for fr, a Px 0 min with a Fraction max for flex, and an Auto min with a fit-content max for fit-content tracks, with Auto as the default min and max sizing function.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** GridTrack fr 2, flex 2 and px 10 are built
- **THEN** they are Auto with Fraction 2, Px 0 with Fraction 2, and Px 10 with Px 10

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that gives fr a Px 0 min sizing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-122 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:1850`, `crates/bevy_ui/src/ui_node.rs:1883`, `crates/bevy_ui/src/ui_node.rs:1927`, `crates/bevy_ui/src/ui_node.rs:1933`, `crates/bevy_ui/src/ui_node.rs:1939`, `crates/bevy_ui/src/ui_node.rs:1977`, `crates/bevy_ui/src/ui_node.rs:1986`, `crates/bevy_ui/src/ui_node.rs:2024`, `crates/bevy_ui/src/ui_node.rs:2046`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-123 Repeated grid track constructors

When a repeated grid track constructor is called, the Hearth UI node style shall hold the given repetition, with integers converted to a Count, with i32 and usize counts cast to u16 by truncation, over one grid track from the matching grid track constructor, with repeat_many holding the given track list and the default holding Count 1 over one auto track.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** RepeatedGridTrack fr of 3 and 1 and the default are built
- **THEN** the first is Count 3 over one Auto with Fraction 1 track and the second is Count 1 over one auto track

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the repetition to AutoFill
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-123 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:2107`, `crates/bevy_ui/src/ui_node.rs:2121`, `crates/bevy_ui/src/ui_node.rs:2127`, `crates/bevy_ui/src/ui_node.rs:2159`, `crates/bevy_ui/src/ui_node.rs:2166`, `crates/bevy_ui/src/ui_node.rs:2316`, `crates/bevy_ui/src/ui_node.rs:2328`, `crates/bevy_ui/src/ui_node.rs:2213`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-124 Grid placement constructors and getters

The Hearth UI node style shall make GridPlacement default to no start, no end and span 1, set the named fields in each constructor and setter with span kept at 1 for start-only and end-only placements and cleared for start_end, and return the stored values from its getters.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** GridPlacement start 5, end minus 4, span 2, start_end 11 21, start_span 3 5 and end_span minus 4 12 are built
- **THEN** their getters give start 5, end minus 4, span 2, no span, no end and no start

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps span 1 for start_end
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-124 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:2387`, `crates/bevy_ui/src/ui_node.rs:2404`, `crates/bevy_ui/src/ui_node.rs:2420`, `crates/bevy_ui/src/ui_node.rs:2433`, `crates/bevy_ui/src/ui_node.rs:2470`, `crates/bevy_ui/src/ui_node.rs:2522`, `crates/bevy_ui/src/ui_node.rs:3568`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-125 Grid placement rejects zero

If a grid placement constructor or setter receives 0 as a start, end or span, then the Hearth UI node style shall not return a placement, panicking with the InvalidZeroIndex or InvalidZeroSpan error.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** GridPlacement span 0, start 0, end 0, start_end minus 1 0, end_span 1 0 and default set_start 0 are called
- **THEN** each call aborts

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that accepts a zero span
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-125 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:2544`, `crates/bevy_ui/src/ui_node.rs:2551`, `crates/bevy_ui/src/ui_node.rs:2559`, `crates/bevy_ui/src/ui_node.rs:3552`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-126 Node colour defaults

The Hearth UI node style shall default BackgroundColor, every BorderColor side and OuterColor to the transparent colour NONE, set all four border sides from one colour in all and set_all, and report a BorderColor fully transparent only for four fully transparent sides.

#### Scenario: Acceptance

- **GIVEN** BorderColor all of red and a default BorderColor
- **WHEN** is_fully_transparent is called on both
- **THEN** the red border gives false with all four sides red and the default gives true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults BackgroundColor to white
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-126 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:2580`, `crates/bevy_ui/src/ui_node.rs:2618`, `crates/bevy_ui/src/ui_node.rs:2627`, `crates/bevy_ui/src/ui_node.rs:2638`, `crates/bevy_ui/src/ui_node.rs:2648`, `crates/bevy_ui/src/ui_node.rs:2903`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-127 Outline defaults

The Hearth UI node style shall default an Outline to width Px 1, offset Px 0 and colour white, with new setting width, offset and colour in that order.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** a default Outline is built
- **THEN** it has width Px 1, offset Px 0 and colour white

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the outline width to Px 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-127 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:2717`, `crates/bevy_ui/src/ui_node.rs:2735`, `crates/bevy_ui/src/ui_node.rs:2744`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-128 Z index defaults

The Hearth UI node style shall default ZIndex and GlobalZIndex to 0.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** ZIndex and GlobalZIndex defaults are read
- **THEN** both hold 0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults GlobalZIndex to 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-128 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:2868`, `crates/bevy_ui/src/ui_node.rs:2886`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-129 Border radius constructors

The Hearth UI node style shall make BorderRadius default and ZERO hold CornerRadius ZERO on every corner, MAX and MAX_ELLIPTICAL hold the matching CornerRadius constant on every corner, px and percent build circular corners, side and corner constructors set the named corners with the rest ZERO, and with builders replace only the named corners.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** BorderRadius px 1 2 3 4 and BorderRadius left of Px 5 are built
- **THEN** the first has top-left circular Px 1 through bottom-left circular Px 4, and the second has circular Px 5 on the left corners and ZERO on the right

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sets the right corners in BorderRadius left
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-129 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:2959`, `crates/bevy_ui/src/ui_node.rs:2977`, `crates/bevy_ui/src/ui_node.rs:2988`, `crates/bevy_ui/src/ui_node.rs:3005`, `crates/bevy_ui/src/ui_node.rs:3032`, `crates/bevy_ui/src/ui_node.rs:3100`, `crates/bevy_ui/src/ui_node.rs:3175`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-130 Border radius resolution

When a BorderRadius is resolved against a node size, the Hearth UI node style shall resolve a corner with both axes Auto to 0 0, a corner with one Auto axis to the other value resolved against the smaller node side and clamped to 0 through half that side on both axes, and any other corner per axis against the node width and height clamped to 0 through half the size, with the array form listing the x radii and then the y radii in top-left, top-right, bottom-right, bottom-left order.

#### Scenario: Acceptance

- **GIVEN** a node 100 by 50 at scale 1 and BorderRadius all of Px 100
- **WHEN** it is resolved and converted to arrays
- **THEN** every corner is 25 25 and the arrays are 25 25 25 25 twice

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that resolves against the longer side
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-130 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/geometry.rs:1393`, `crates/bevy_ui/src/ui_node.rs:3211`, `crates/bevy_ui/src/ui_node.rs:3266`, `crates/bevy_ui/src/ui_node.rs:3274`, `crates/bevy_ui/src/ui_node.rs:3282`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-131 Box shadow defaults

The Hearth UI node style shall default a shadow style to black, x and y offsets of Percent 20, spread Px 0 and blur Percent 10, with BoxShadow new building one shadow style from its arguments.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** a default shadow style is built
- **THEN** it is black with offsets Percent 20, spread Px 0 and blur Percent 10

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults the blur to Px 0
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-131 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:3311`, `crates/bevy_ui/src/ui_node.rs:3315`, `crates/bevy_ui/src/ui_node.rs:3345`, `crates/bevy_ui/src/ui_node.rs:3361`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-132 Layout rounding default

The Hearth UI node style shall default LayoutConfig use rounding to true.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** a default LayoutConfig is built
- **THEN** use rounding is true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults rounding to false
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-132 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:3381`, `crates/bevy_ui/src/ui_node.rs:3389`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-133 Default UI camera selection

When the default UI camera is requested, the Hearth UI node style shall return the only camera marked IsDefaultUiCamera, and without exactly one such camera the camera targeting the primary window with the highest order, ties going to the highest entity, logging a one-time warning for two or more marked cameras, with UiTargetCamera returning its wrapped entity and ComputedUiTargetCamera defaulting to no camera.

#### Scenario: Acceptance

- **GIVEN** two cameras on the primary window with orders 0 and 1 and no marker
- **WHEN** the default UI camera is requested, then the order 0 camera is marked IsDefaultUiCamera
- **THEN** the first request gives the order 1 camera and the second gives the marked camera

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that picks the lowest order camera
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-133 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:3408`, `crates/bevy_ui/src/ui_node.rs:3450`, `crates/bevy_ui/src/ui_node.rs:3460`, `crates/bevy_ui/src/ui_node.rs:3463`, `crates/bevy_ui/src/ui_node.rs:3475`, `crates/bevy_ui/src/ui_node.rs:3492`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-134 Render target info

The Hearth UI node style shall default render target info to scale factor 1 and physical size 0 by 0, and compute its logical size as the physical size divided by the scale factor.

#### Scenario: Acceptance

- **GIVEN** render target info with physical size 800 by 600 and scale factor 2
- **WHEN** logical size is read
- **THEN** it is 400 by 300

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that multiplies by the scale factor
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-134 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:3500`, `crates/bevy_ui/src/ui_node.rs:3507`, `crates/bevy_ui/src/ui_node.rs:3527`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-135 Scroll position defaults

The Hearth UI node style shall default ScrollPosition to 0 0 and IgnoreScroll to false on both axes.

#### Scenario: Acceptance

- **GIVEN** no input
- **WHEN** ScrollPosition and IgnoreScroll defaults are read
- **THEN** they are 0 0 and false false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults IgnoreScroll to true
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-135 fails

Source: Bevy v0.20.1 `crates/bevy_ui/src/ui_node.rs:411`, `crates/bevy_ui/src/ui_node.rs:414`, `crates/bevy_ui/src/ui_node.rs:430`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
