# Hearth feathers interactive controls (bevy_feathers)

## ADDED Requirements

### Requirement: HUI-354 Button state tokens

When a feathers button gains or loses hover, pressed or interaction disabled state or changes variant, the Hearth feathers button shall set its background token by variant with disabled over pressed over hovered, its text token by variant and disabled state, and its cursor to not allowed for a disabled button and pointer otherwise.

#### Scenario: Acceptance

- **GIVEN** a Primary button that is hovered and pressed
- **WHEN** the PreUpdate picking systems run
- **THEN** its background token is feathers.button.primary.bg.pressed, its text token is feathers.button.primary.txt and its cursor is pointer

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that shows the hover token while the button is pressed
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-354 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/button.rs:155`, `crates/bevy_feathers/src/controls/button.rs:166`, `crates/bevy_feathers/src/controls/button.rs:190`, `crates/bevy_feathers/src/controls/button.rs:235`, `crates/bevy_feathers/src/controls/button.rs:250`, `crates/bevy_feathers/src/controls/button.rs:257`, `crates/bevy_feathers/src/controls/button.rs:289`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-355 Button variant from selection

When a button variant is requested from a selected flag, the Hearth feathers button shall return Primary for true and Normal for false.

#### Scenario: Acceptance

- **GIVEN** the selected flag values true and false
- **WHEN** the variant is requested for each
- **THEN** the results are Primary and Normal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns Plain for false
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-355 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/button.rs:47`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-356 Button and tool button layout

When a feathers button is spawned, the Hearth feathers button shall give it height 24 px, horizontal padding 8 px, a 4 px radius on the corners its props select (all by default), tab index 0, a focus indicator, a pointer cursor and the regular font at 14 px with normal weight, and give a tool button horizontal padding 4 px and minimum width 24 px.

#### Scenario: Acceptance

- **GIVEN** a button spawned with default props
- **WHEN** the layout runs
- **THEN** it is 24 px tall with variant Normal, tab index 0, all corners rounded by 4 px and a regular 14 px normal weight caption font

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits the tab index so the button is not focusable
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-356 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/button.rs:83`, `crates/bevy_feathers/src/controls/button.rs:94`, `crates/bevy_feathers/src/controls/button.rs:97`, `crates/bevy_feathers/src/controls/button.rs:100`, `crates/bevy_feathers/src/controls/button.rs:101`, `crates/bevy_feathers/src/controls/button.rs:107`, `crates/bevy_feathers/src/controls/button.rs:111`, `crates/bevy_feathers/src/controls/button.rs:140`, `crates/bevy_feathers/src/controls/button.rs:148`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-357 Checkbox state tokens and mark

When a feathers checkbox gains or loses hover, pressed, checked, interaction disabled or activate on press state, the Hearth feathers checkbox shall pick its outline background and border tokens from the checked or unchecked set with disabled over pressed over hovered, skip the pressed tokens for a checkbox with activate on press, use the disabled mark and text tokens and the not allowed cursor for a disabled checkbox, and show the check mark exactly for the checked state.

#### Scenario: Acceptance

- **GIVEN** a checked checkbox that is hovered
- **WHEN** the picking systems run
- **THEN** the outline background token is feathers.checkbox.bg.checked.hover, the border token is feathers.checkbox.border.checked.hover and the mark visibility is inherited

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the check mark visible after unchecking
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-357 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/checkbox.rs:137`, `crates/bevy_feathers/src/controls/checkbox.rs:198`, `crates/bevy_feathers/src/controls/checkbox.rs:284`, `crates/bevy_feathers/src/controls/checkbox.rs:306`, `crates/bevy_feathers/src/controls/checkbox.rs:328`, `crates/bevy_feathers/src/controls/checkbox.rs:365`, `crates/bevy_feathers/src/controls/checkbox.rs:388`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-358 Radio state tokens and mark

When a feathers radio button gains or loses hover, pressed, checked, interaction disabled or activate on press state, the Hearth feathers radio shall pick its outline background and border tokens from the checked or unchecked set and its mark token with disabled over pressed over hovered, skip the pressed tokens for a radio with activate on press, use the disabled text token and the not allowed cursor for a disabled radio, and show the inner dot exactly for the checked state.

#### Scenario: Acceptance

- **GIVEN** an unchecked disabled radio button
- **WHEN** the picking systems run
- **THEN** the outline background token is feathers.radio.bg.disabled, the mark token is feathers.radio.mark.disabled, the cursor is not allowed and the dot is hidden

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that shows the dot for an unchecked radio
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-358 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/radio.rs:129`, `crates/bevy_feathers/src/controls/radio.rs:273`, `crates/bevy_feathers/src/controls/radio.rs:295`, `crates/bevy_feathers/src/controls/radio.rs:317`, `crates/bevy_feathers/src/controls/radio.rs:332`, `crates/bevy_feathers/src/controls/radio.rs:353`, `crates/bevy_feathers/src/controls/radio.rs:376`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-359 Toggle switch tokens and slide

When a feathers toggle switch gains or loses hover, pressed, checked, interaction disabled or activate on press state, the Hearth feathers toggle switch shall pick its outline and slide background and border tokens from the checked or unchecked set with disabled over pressed over hovered, skip pressed tokens with activate on press, set a not allowed cursor for a disabled switch and pointer otherwise, and put the slide left edge at 50 percent for a checked switch and 0 percent otherwise.

#### Scenario: Acceptance

- **GIVEN** an unchecked, enabled, not hovered toggle switch of 32 by 18 px
- **WHEN** Checked is inserted and the picking systems run
- **THEN** the slide left offset is 50 percent and the outline background token is feathers.switch.bg.checked

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the slide at 0 percent when checked
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-359 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/toggle_switch.rs:48`, `crates/bevy_feathers/src/controls/toggle_switch.rs:86`, `crates/bevy_feathers/src/controls/toggle_switch.rs:238`, `crates/bevy_feathers/src/controls/toggle_switch.rs:260`, `crates/bevy_feathers/src/controls/toggle_switch.rs:304`, `crates/bevy_feathers/src/controls/toggle_switch.rs:326`, `crates/bevy_feathers/src/controls/toggle_switch.rs:384`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-360 Slider gradient bar colors

The Hearth feathers slider shall place background gradient stops 1 and 2 at 100 times the thumb position of its value clamped to 0 to 100 percent (50 percent for a range whose end is not above its start), color stops 0 and 1 with the slider bar token and stops 2 and 3 with the slider background token resolved in its theme context with disabled over pressed over hovered, and set the not allowed cursor for a disabled slider and the east west resize cursor otherwise.

#### Scenario: Acceptance

- **GIVEN** a slider with range 0 to 1 and value 0.25 in the dark theme at surface level Base
- **WHEN** one update runs
- **THEN** gradient stops 1 and 2 sit at 25 percent, stops 0 and 1 are ACCENT from feathers.slider.bar and stops 2 and 3 are GRAY_2 from feathers.slider.bg

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that colors stops 2 and 3 with the bar token
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-360 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/slider.rs:131`, `crates/bevy_feathers/src/controls/slider.rs:221`, `crates/bevy_feathers/src/controls/slider.rs:268`, `crates/bevy_feathers/src/controls/slider.rs:281`, `crates/bevy_feathers/src/controls/slider.rs:300`, `crates/bevy_feathers/src/controls/slider.rs:305`, `crates/bevy_feathers/src/controls/slider.rs:348`, `crates/bevy_ui_widgets/src/slider.rs:202`, `crates/bevy_feathers/src/dark_theme.rs:133`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-361 Slider value text precision

When a feathers slider value, range or children change, the Hearth feathers slider shall set its value text to the value with exactly precision decimal places, or to the shortest decimal form of the value for a negative precision or for a value whose shortest form has more decimal places than the precision, using precision 0 for a slider without a precision component.

#### Scenario: Acceptance

- **GIVEN** a slider with precision 2
- **WHEN** the value is set to 0.5 and later to 0.125
- **THEN** the text shows 0.50 and then 0.125

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that rounds 0.125 to 0.13
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-361 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/slider.rs:59`, `crates/bevy_feathers/src/controls/slider.rs:68`, `crates/bevy_feathers/src/controls/slider.rs:89`, `crates/bevy_feathers/src/controls/slider.rs:325`, `crates/bevy_feathers/src/controls/slider.rs:354`, `crates/bevy_feathers/src/controls/slider.rs:358`, `crates/bevy_feathers/src/controls/slider.rs:365`, `crates/bevy_ui_widgets/src/slider.rs:245`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-362 Disclosure toggle rotation

When a feathers disclosure toggle changes checked or disabled state, the Hearth feathers disclosure toggle shall rotate its chevron by a quarter turn for the checked state and by zero otherwise and use the button text or disabled button text token.

#### Scenario: Acceptance

- **GIVEN** an unchecked disclosure toggle with the right chevron
- **WHEN** it is checked and the picking systems run
- **THEN** its transform rotation is a quarter turn

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that rotates the chevron by a half turn
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-362 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/disclosure_toggle.rs:38`, `crates/bevy_feathers/src/controls/disclosure_toggle.rs:130`, `crates/bevy_feathers/src/controls/disclosure_toggle.rs:142`, `crates/bevy_feathers/src/controls/disclosure_toggle.rs:153`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-363 Scrollbar auto hide and gutter

While a feathers scrollbar has auto hide set, the Hearth feathers scrollbar shall set its visibility to inherited for a target whose content size on the scrollbar axis exceeds the target size minus its scrollbar size clamped at zero and to hidden otherwise, and set the right padding (vertical) or bottom padding (horizontal) of a parent carrying a scrollbar gutter to the gutter value for an overflowing target and to zero otherwise.

#### Scenario: Acceptance

- **GIVEN** a list view with gutter 14 px and a vertical scrollbar whose rows fit the view
- **WHEN** the layout runs and rows are added until content exceeds the view
- **THEN** the scrollbar is first hidden with right padding 0 and then inherited with right padding 14 px

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the gutter padding when the scrollbar hides
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-363 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/scrollbar.rs:47`, `crates/bevy_feathers/src/controls/scrollbar.rs:117`, `crates/bevy_feathers/src/controls/scrollbar.rs:124`, `crates/bevy_feathers/src/controls/scrollbar.rs:130`, `crates/bevy_feathers/src/controls/scrollbar.rs:131`, `crates/bevy_feathers/src/controls/scrollbar.rs:143`, `crates/bevy_feathers/src/controls/scrollbar.rs:146`, `crates/bevy_feathers/src/controls/scrollbar.rs:172`, `crates/bevy_feathers/src/controls/listview.rs:75`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-364 Scrollbar thumb hover token

When a feathers scrollbar thumb is hovered or dragged, the Hearth feathers scrollbar shall set the thumb token to scrollbar.thumb.hover, and to scrollbar.thumb otherwise.

#### Scenario: Acceptance

- **GIVEN** a scrollbar with minimum thumb length 8 and an idle thumb
- **WHEN** the thumb is dragged and then released while not hovered
- **THEN** the token is feathers.scrollbar.thumb.hover during the drag and feathers.scrollbar.thumb after release

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the hover token after the drag ends
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-364 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/scrollbar.rs:73`, `crates/bevy_feathers/src/controls/scrollbar.rs:92`, `crates/bevy_feathers/src/controls/scrollbar.rs:103`, `crates/bevy_feathers/src/controls/scrollbar.rs:170`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-365 Text input disabled styling

When interaction disabled is added to or removed from a feathers text input that carries an inheritable theme text color, the Hearth feathers text input shall switch it to read only or editable, use the textinput.text.disabled or textinput.text token, and set the not allowed or text cursor.

Known Bevy quirk, copied (council rule Q5-rule): the feathers text input disabled styling query requires an InheritableThemeTextColor that the FeathersTextInput scene never inserts, so a stock text input keeps its editable mode, text token and text cursor when disabled, `crates/bevy_feathers/src/controls/text_input.rs:152`.

#### Scenario: Acceptance

- **GIVEN** an editable feathers text input that also carries an inheritable theme text color feathers.textinput.text
- **WHEN** interaction disabled is added and later removed
- **THEN** it is read only with token feathers.textinput.text.disabled and cursor not allowed, then editable with token feathers.textinput.text and cursor text

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the input editable while disabled
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-365 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/text_input.rs:110`, `crates/bevy_feathers/src/controls/text_input.rs:150`, `crates/bevy_feathers/src/controls/text_input.rs:165`, `crates/bevy_feathers/src/controls/text_input.rs:189`, `crates/bevy_feathers/src/controls/text_input.rs:194`, `crates/bevy_feathers/src/controls/text_input.rs:217`, `crates/bevy_feathers/src/theme.rs:212`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-366 Text input container and props

When a feathers text input is spawned, the Hearth feathers text input shall use the regular font at 13 px, no line wrap, cursor width 0.3, the given visible width and maximum characters, and flex grow 0 for a set visible width and 1 otherwise.

#### Scenario: Acceptance

- **GIVEN** a text input with visible width 10 and max characters 8 inside a text input container
- **WHEN** the scene is spawned
- **THEN** the input flex grow is 0, its max characters is 8, the container height is 24 px and the font size is 13 px

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the max characters prop
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-366 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/text_input.rs:42`, `crates/bevy_feathers/src/controls/text_input.rs:91`, `crates/bevy_feathers/src/controls/text_input.rs:102`, `crates/bevy_feathers/src/controls/text_input.rs:113`, `crates/bevy_feathers/src/controls/text_input.rs:141`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-367 List row state tokens

When a feathers list row changes disabled, selected or hovered state, the Hearth feathers list view shall use listrow.bg.selected for an enabled selected row, listrow.bg.hover for an enabled hovered row and listrow.bg otherwise, and the listrow.text.disabled token and the not allowed cursor for a disabled row.

#### Scenario: Acceptance

- **GIVEN** a disabled selected list row
- **WHEN** the picking systems run
- **THEN** its background token is feathers.listrow.bg, its text token is feathers.listrow.text.disabled and its cursor is not allowed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that shows the selected background on a disabled row
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-367 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/listview.rs:147`, `crates/bevy_feathers/src/controls/listview.rs:181`, `crates/bevy_feathers/src/controls/listview.rs:226`, `crates/bevy_feathers/src/controls/listview.rs:232`, `crates/bevy_feathers/src/controls/listview.rs:237`, `crates/bevy_feathers/src/controls/listview.rs:334`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-368 Active row focus outline

When the input focus or the input focus visible resource changes, the Hearth feathers list view shall keep exactly one absolutely positioned outline child with a 2 px focus ring border and 3 px radius on the active descendant row of a focused list box with visible focus, and despawn every other row outline.

#### Scenario: Acceptance

- **GIVEN** a focused list view with visible focus and an outline on active descendant row 2
- **WHEN** an arrow down key moves the active descendant to row 3 and sets focus visible
- **THEN** row 3 has one outline child with border token feathers.focus.ring and row 2 has none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the outline on the previous row
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-368 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/listview.rs:262`, `crates/bevy_feathers/src/controls/listview.rs:269`, `crates/bevy_feathers/src/controls/listview.rs:287`, `crates/bevy_feathers/src/controls/listview.rs:295`, `crates/bevy_feathers/src/controls/listview.rs:310`, `crates/bevy_feathers/src/controls/listview.rs:338`, `crates/bevy_ui_widgets/src/list.rs:191`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-369 Select reemits the chosen row

When a row is chosen in a feathers select list, the Hearth feathers select shall trigger a final value change with the select entity as source and the row entity as value and hide the select popup.

#### Scenario: Acceptance

- **GIVEN** an open select with options Red, Green and Blue
- **WHEN** the Green row is chosen
- **THEN** one value change with source the select and is final true is observed and the popup visibility is hidden

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports the list box entity as source
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-369 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/select.rs:35`, `crates/bevy_feathers/src/controls/select.rs:148`, `crates/bevy_feathers/src/controls/select.rs:168`, `crates/bevy_feathers/src/controls/select.rs:176`, `crates/bevy_feathers/src/controls/select.rs:298`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-370 Select options from strings

When select rows are built from a list of strings and an optional selected index, the Hearth feathers select shall create one list row per string with an option index equal to its position and mark only the row at the selected index as selected.

#### Scenario: Acceptance

- **GIVEN** the strings Red, Green and Blue with selected index 1
- **WHEN** the rows are built and spawned
- **THEN** the rows carry option indices 0, 1 and 2 and only Green is selected

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that numbers option indices from 1
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-370 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/select.rs:43`, `crates/bevy_feathers/src/controls/select.rs:47`, `crates/bevy_feathers/src/controls/select.rs:57`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-371 Select popup sizing

The Hearth feathers select shall cap its popup list height at the maximum visible row count, raised to at least 1 and 8 by default, times 28 px, and in each Update set the popup minimum width to the select computed width in logical pixels rounded to a whole pixel, skipping a select whose width is not positive.

#### Scenario: Acceptance

- **GIVEN** a select with default props and a computed width of 120 px
- **WHEN** the popup opens and one update and layout run
- **THEN** the popup list maximum height is 224 px and the popup minimum width is 120 px

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lets the popup grow past 8 visible rows
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-371 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/select.rs:26`, `crates/bevy_feathers/src/controls/select.rs:88`, `crates/bevy_feathers/src/controls/select.rs:96`, `crates/bevy_feathers/src/controls/select.rs:97`, `crates/bevy_feathers/src/controls/select.rs:120`, `crates/bevy_feathers/src/controls/select.rs:272`, `crates/bevy_feathers/src/controls/select.rs:279`, `crates/bevy_feathers/src/controls/select.rs:304`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-372 Menu popup open and close

When a feathers menu receives a menu event, the Hearth feathers menu shall make its popup child visible and opening with the given navigation for Open, hide a visible popup child or make another popup child visible and opening at the first item for Toggle, hide every popup child for CloseAll and focus its first menu button child for FocusRoot, stop propagation always for Open and otherwise only on finding such a child, and not fault on a popup despawned by another observer.

#### Scenario: Acceptance

- **GIVEN** a menu whose observer despawns the menu, and a visible popup child, as in the Bevy test
- **WHEN** a CloseAll menu event is triggered on the menu
- **THEN** the event completes without a fault even though the popup was despawned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that faults when the popup is despawned during the event
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-372 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/menu.rs:64`, `crates/bevy_feathers/src/controls/menu.rs:69`, `crates/bevy_feathers/src/controls/menu.rs:78`, `crates/bevy_feathers/src/controls/menu.rs:93`, `crates/bevy_feathers/src/controls/menu.rs:113`, `crates/bevy_feathers/src/controls/menu.rs:124`, `crates/bevy_feathers/src/controls/menu.rs:87`, `crates/bevy_feathers/src/controls/menu.rs:632`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-373 Lazy menu spawns popups

When a feathers lazy menu receives a menu event, the Hearth feathers menu shall spawn the popup scene from its callback as a visible child for Open or for Toggle with no popup, and despawn the popup for CloseAll or for Toggle with a popup.

#### Scenario: Acceptance

- **GIVEN** a lazy menu with a menu button child and no popup child
- **WHEN** Toggle is triggered twice
- **THEN** after the first a visible popup child exists and after the second none exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that hides the popup instead of despawning it
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-373 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/menu.rs:172`, `crates/bevy_feathers/src/controls/menu.rs:177`, `crates/bevy_feathers/src/controls/menu.rs:187`, `crates/bevy_feathers/src/controls/menu.rs:200`, `crates/bevy_feathers/src/controls/menu.rs:212`, `crates/bevy_feathers/src/controls/menu.rs:216`, `crates/bevy_feathers/src/controls/menu.rs:226`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-374 Menu item colors and divider

When a feathers menu item changes hover, pressed or interaction disabled state or the input focus or focus visible resource changes, the Hearth feathers menu shall use menuitem.bg.focused for the focused item with visible focus, then menuitem.bg.pressed for a pressed item, then menuitem.bg.hover for a hovered item and menuitem.bg otherwise whatever the disabled state, and the menuitem.text.disabled token for a disabled item.

#### Scenario: Acceptance

- **GIVEN** a menu item that has focus with focus visible and is hovered
- **WHEN** the menu systems run after focus dispatch
- **THEN** its background token is feathers.menuitem.bg.focused

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that shows the hover token on a focused item
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-374 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/menu.rs:447`, `crates/bevy_feathers/src/controls/menu.rs:472`, `crates/bevy_feathers/src/controls/menu.rs:519`, `crates/bevy_feathers/src/controls/menu.rs:535`, `crates/bevy_feathers/src/controls/menu.rs:561`, `crates/bevy_feathers/src/controls/menu.rs:568`, `crates/bevy_feathers/src/controls/menu.rs:612`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-375 Menu button activation and chevron

When a feathers menu button is spawned, the Hearth feathers menu shall make it activate on press and add a down chevron icon for an arrow prop of true, the default.

#### Scenario: Acceptance

- **GIVEN** a menu button with default props
- **WHEN** it is spawned
- **THEN** it has activate on press and a chevron down icon child

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that activates the menu on release instead of press
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-375 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/menu.rs:260`, `crates/bevy_feathers/src/controls/menu.rs:263`, `crates/bevy_feathers/src/controls/menu.rs:277`, `crates/bevy_feathers/src/controls/menu.rs:289`, `crates/bevy_feathers/src/controls/menu.rs:316`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-376 Modal dialog barrier and frame

When a feathers modal dialog is spawned, the Hearth feathers dialog shall place a fixed barrier node at global z index 99 that fills the target camera viewport with padding 0.05 vw by 0.05 vh and centres a frame with the dialog background, border and text tokens, a 1 px border, 4 px radius, 6 px padding and row gap, and the given width, Auto by default.

#### Scenario: Acceptance

- **GIVEN** a modal dialog with default props in a window-sized camera viewport
- **WHEN** it is spawned and layout runs
- **THEN** the barrier covers the viewport with global z index 99 and the frame width is Auto

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that places the dialog above the menu layer at z index 100
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-376 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/dialog.rs:42`, `crates/bevy_feathers/src/controls/dialog.rs:55`, `crates/bevy_feathers/src/controls/dialog.rs:57`, `crates/bevy_feathers/src/controls/dialog.rs:66`, `crates/bevy_feathers/src/controls/dialog.rs:69`, `crates/bevy_feathers/src/controls/dialog.rs:71`, `crates/bevy_feathers/src/controls/dialog.rs:77`, `crates/bevy_feathers/src/controls/dialog.rs:81`, `crates/bevy_feathers/src/controls/dialog.rs:84`, `crates/bevy_ui/src/ui_node.rs:3533`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-377 Floating dialog close despawns

When a request close event reaches a feathers floating dialog, the Hearth feathers dialog shall despawn the dialog, including a request raised by activating its close button.

#### Scenario: Acceptance

- **GIVEN** a floating dialog with default left and top of 120 px and a close button in its header
- **WHEN** the close button is activated
- **THEN** the dialog entity no longer exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that hides the dialog instead of despawning it
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-377 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/dialog.rs:103`, `crates/bevy_feathers/src/controls/dialog.rs:122`, `crates/bevy_feathers/src/controls/dialog.rs:132`, `crates/bevy_feathers/src/controls/dialog.rs:136`, `crates/bevy_feathers/src/controls/dialog.rs:161`, `crates/bevy_feathers/src/controls/dialog.rs:227`, `crates/bevy_feathers/src/controls/dialog.rs:231`, `crates/bevy_feathers/src/controls/dialog.rs:238`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-378 Dialog section contexts and fonts

When a feathers dialog header, body or footer is spawned, the Hearth feathers dialog shall give the header the Higher surface context, the dialog header background token and the regular font at 16 px bold weight, and give the body and footer the Floating surface context and the regular font at 14 px normal weight, with the footer content aligned to the end.

#### Scenario: Acceptance

- **GIVEN** a modal dialog with a header holding a title and a body holding one slider
- **WHEN** one update runs in the dark theme
- **THEN** the slider background color is GRAY_3 from the Floating override of fill.field.default and the header font is 16 px with bold weight

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that propagates Base to dialog bodies
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-378 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/dialog.rs:204`, `crates/bevy_feathers/src/controls/dialog.rs:213`, `crates/bevy_feathers/src/controls/dialog.rs:214`, `crates/bevy_feathers/src/controls/dialog.rs:215`, `crates/bevy_feathers/src/controls/dialog.rs:251`, `crates/bevy_feathers/src/controls/dialog.rs:259`, `crates/bevy_feathers/src/controls/dialog.rs:276`, `crates/bevy_feathers/src/controls/dialog.rs:282`, `crates/bevy_feathers/src/controls/dialog.rs:286`, `crates/bevy_feathers/src/dark_theme.rs:89`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-379 Virtual keyboard key events

When a key button of a feathers virtual keyboard is activated, the Hearth feathers virtual keyboard shall trigger one virtual key pressed event with the keyboard entity and that key.

#### Scenario: Acceptance

- **GIVEN** a virtual keyboard with rows a b and c d
- **WHEN** the button for c is activated
- **THEN** one virtual key pressed event carries the keyboard entity and key c

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that reports the row entity instead of the keyboard
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-379 fails

Source: Bevy v0.20.1 `crates/bevy_feathers/src/controls/virtual_keyboard.rs:24`, `crates/bevy_feathers/src/controls/virtual_keyboard.rs:27`, `crates/bevy_feathers/src/controls/virtual_keyboard.rs:56`, `crates/bevy_feathers/src/controls/virtual_keyboard.rs:93`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
