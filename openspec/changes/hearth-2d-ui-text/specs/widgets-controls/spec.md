# Hearth headless controls: button, checkbox, radio, slider (bevy_ui_widgets)

## ADDED Requirements

### Requirement: HUI-267 Button activates on Enter or Space

When Enter or Space is pressed without repeat on a focused enabled button, the Hearth button widget shall stop propagation and trigger one activate event on the button.

#### Scenario: Acceptance

- **GIVEN** a focused enabled button
- **WHEN** Space is pressed
- **THEN** one activate event targets the button

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that activates on key repeat
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-267 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/button.rs:44`, `crates/bevy_ui_widgets/src/button.rs:50`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-268 Button press and click lifecycle

When a pointer presses an enabled button, the Hearth button widget shall insert the pressed marker, trigger activate on the press for an activate-on-press button and otherwise on a later click of the pressed button, and remove the pressed marker on release, drag end or cancel.

#### Scenario: Acceptance

- **GIVEN** an enabled button without activate-on-press
- **WHEN** pointer press, release and click arrive
- **THEN** pressed is inserted then removed and one activate event fires on the click

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that activates on pointer press for a plain button
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-268 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/button.rs:93`, `crates/bevy_ui_widgets/src/button.rs:70`, `crates/bevy_ui_widgets/src/button.rs:109`, `crates/bevy_ui_widgets/src/button.rs:146`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-269 Disabled widgets ignore interaction

If a button, checkbox, radio button, slider, tab or list row carries the interaction-disabled marker, then the Hearth widgets shall not emit activate or value-change events for pointer or key input on it.

#### Scenario: Acceptance

- **GIVEN** a checkbox with the interaction-disabled marker
- **WHEN** it is clicked
- **THEN** no value-change event fires and the checked marker stays absent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that toggles the disabled checkbox
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-269 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/button.rs:45`, `crates/bevy_ui_widgets/src/checkbox.rs:77`, `crates/bevy_ui_widgets/src/radio.rs:218`, `crates/bevy_ui_widgets/src/slider.rs:599`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-270 Checkbox toggle emits inverted value

When an enabled checkbox is clicked or receives Enter or Space, the Hearth checkbox widget shall emit one final value-change event carrying the inverse of its checked state, which the self-update observer applies by inserting or removing the checked marker.

#### Scenario: Acceptance

- **GIVEN** an unchecked checkbox with the self-update observer
- **WHEN** it is clicked twice
- **THEN** it reads checked and then unchecked

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits the current value instead of its inverse
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-270 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/checkbox.rs:58`, `crates/bevy_ui_widgets/src/checkbox.rs:78`, `crates/bevy_ui_widgets/src/checkbox.rs:280`, `crates/bevy_ui_widgets/src/lib.rs:122`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-271 Checkbox press focuses the checkbox root

When a pointer presses a checkbox or any descendant of it, the Hearth checkbox widget shall set input focus to the checkbox with cause Pressed and set focus-visible to false.

#### Scenario: Acceptance

- **GIVEN** a checkbox with a nested child two levels deep
- **WHEN** the inner child is clicked
- **THEN** the checkbox root is checked and focused

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that focuses the clicked child
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-271 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/checkbox.rs:108`, `crates/bevy_ui_widgets/src/checkbox.rs:111`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-272 Set and toggle checked requests

When a set-checked request names a value different from the current state or a toggle-checked request arrives for an enabled checkbox, the Hearth checkbox widget shall emit one final value-change event with the requested or inverted value.

#### Scenario: Acceptance

- **GIVEN** a checked checkbox
- **WHEN** set-checked true and then toggle-checked are triggered
- **THEN** the first emits nothing and the second emits false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits a value-change for an unchanged set-checked
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-272 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/checkbox.rs:233`, `crates/bevy_ui_widgets/src/checkbox.rs:253`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-273 Radio selection emits button and group events

When an unchecked enabled radio button is clicked or receives Enter or Space, the Hearth radio widget shall emit a true value-change on the button and an entity value-change naming the button on the nearest radio group ancestor, which the group self-update applies by checking that button and unchecking its siblings.

#### Scenario: Acceptance

- **GIVEN** a group with radio buttons A and B and the self-update observer
- **WHEN** A is clicked and then B is clicked
- **THEN** only B is checked at the end

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves A checked after B is selected
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-273 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/radio.rs:303`, `crates/bevy_ui_widgets/src/radio.rs:316`, `crates/bevy_ui_widgets/src/radio.rs:349`, `crates/bevy_ui_widgets/src/radio.rs:363`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-274 Checked radio click keeps selection

If a radio button that is already checked is clicked, then the Hearth radio widget shall not emit a value-change event.

#### Scenario: Acceptance

- **GIVEN** a group with one checked radio button
- **WHEN** the button is clicked again
- **THEN** the button stays checked

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that unchecks the radio button
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-274 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/radio.rs:218`, `crates/bevy_ui_widgets/src/radio.rs:187`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-275 Radio group arrow keys wrap

When a focused radio group receives an arrow, Home or End key, the Hearth radio widget shall select the previous, next, first or last enabled radio button, wrapping at the ends, and emit both value-change events.

#### Scenario: Acceptance

- **GIVEN** a focused group with enabled buttons A, B and C, C checked, and the radio self-update observer
- **WHEN** ArrowDown is pressed
- **THEN** A becomes checked

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stops at the last button
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-275 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/radio.rs:108`, `crates/bevy_ui_widgets/src/radio.rs:121`, `crates/bevy_ui_widgets/src/radio.rs:150`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-276 Slider keys step clamp and jump

When a focused enabled slider receives ArrowLeft, ArrowRight, Home or End, the Hearth slider widget shall emit a final value-change equal to the value minus one step, plus one step, the range start or the range end, clamped to the range.

#### Scenario: Acceptance

- **GIVEN** a focused slider with value 50, range 0 to 100 and step 10
- **WHEN** ArrowRight is pressed, then ArrowLeft twice, then End and ArrowRight
- **THEN** values read 60, 40, 100 and 100

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that exceeds the range end
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-276 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/slider.rs:601`, `crates/bevy_ui_widgets/src/slider.rs:610`, `crates/bevy_ui_widgets/src/slider.rs:737`, `crates/bevy_ui_widgets/src/slider.rs:230`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-277 Slider range arithmetic

The Hearth slider range shall default to start 0 and end 1, return end minus start as span, the midpoint as center, the clamped value from clamp, and the fraction of the span as thumb position with 0.5 for an empty range.

#### Scenario: Acceptance

- **GIVEN** a range built with new 0 and 100
- **WHEN** span, center, clamp 150 and thumb position 25 are read
- **THEN** results are 100, 50, 100 and 0.25

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns 0 as thumb position for an empty range
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-277 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/slider.rs:211`, `crates/bevy_ui_widgets/src/slider.rs:186`, `crates/bevy_ui_widgets/src/slider.rs:191`, `crates/bevy_ui_widgets/src/slider.rs:196`, `crates/bevy_ui_widgets/src/slider.rs:202`, `crates/bevy_ui_widgets/src/slider.rs:148`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-278 Slider precision rounding

The Hearth slider precision shall round a value to the given number of decimal places, with negative precision rounding to powers of ten.

#### Scenario: Acceptance

- **GIVEN** precisions 2, 0 and minus 1
- **WHEN** 1.234567, 1.235, 1.4 and 14.0 are rounded
- **THEN** results are 1.23, 1.24, 1.0 and 10.0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that truncates instead of rounding
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-278 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/slider.rs:248`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-279 Slider track click modes

When a pointer presses the track of an enabled slider, the Hearth slider widget shall insert the pressed marker and emit a non-final value-change of one step toward the click for Step mode, the rounded click value for Snap mode, and nothing for the default Drag mode.

#### Scenario: Acceptance

- **GIVEN** a horizontal slider with value 50, range 0 to 100, step 10 and track click Step
- **WHEN** the track right of the thumb is pressed
- **THEN** a non-final value-change of 60 fires

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that jumps to the click position in Step mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-279 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/slider.rs:307`, `crates/bevy_ui_widgets/src/slider.rs:357`, `crates/bevy_ui_widgets/src/slider.rs:373`, `crates/bevy_ui_widgets/src/slider.rs:56`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-280 Slider drag captures pointer

When a drag starts on an enabled slider, the Hearth slider widget shall capture the pointer, record the current value as offset, emit a non-final value-change of offset plus drag distance times span over the logical slider length minus thumb length, at least 1, for each drag event, and emit a final value-change and release the capture at drag end.

#### Scenario: Acceptance

- **GIVEN** an enabled slider
- **WHEN** a primary drag starts on it
- **THEN** the pointer capture map names the slider

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the pointer uncaptured
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-280 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/slider.rs:394`, `crates/bevy_ui_widgets/src/slider.rs:541`, `crates/bevy_ui_widgets/src/slider.rs:489`, `crates/bevy_ui_widgets/src/slider.rs:491`, `crates/bevy_ui_widgets/src/slider.rs:531`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-281 Set slider value requests

When a set-slider-value request yields a clamped absolute, relative or step-relative value that differs from the current value, the Hearth slider widget shall emit one final value-change with that value.

#### Scenario: Acceptance

- **GIVEN** a slider with value 0.5, range 0 to 1 and step 0.1
- **WHEN** a relative-step request of 2 arrives
- **THEN** a final value-change of 0.7 fires

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits a value-change for an unchanged value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-281 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/slider.rs:717`, `crates/bevy_ui_widgets/src/slider.rs:724`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-282 Widget accessibility roles and slider values

When a widget component is inserted, the Hearth widgets shall attach an accessibility node with the matching role and, for a slider, copy value, range bounds, step and orientation into that node.

#### Scenario: Acceptance

- **GIVEN** a tab list with one tab
- **WHEN** one update runs
- **THEN** the list role is TabList, the tab role is Tab and the tab is selectable

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the tab role unset
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-282 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/tabs.rs:53`, `crates/bevy_ui_widgets/src/tabs.rs:85`, `crates/bevy_ui_widgets/src/slider.rs:634`, `crates/bevy_ui_widgets/src/slider.rs:642`, `crates/bevy_ui_widgets/src/button.rs:28`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
