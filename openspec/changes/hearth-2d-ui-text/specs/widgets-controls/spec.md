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

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/button.rs:44`, `crates/bevy_ui_widgets/src/button.rs:48`, `crates/bevy_ui_widgets/src/button.rs:52`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-268 Button press and click lifecycle

When a pointer presses an enabled button that is not already pressed, the Hearth button widget shall insert the pressed marker, trigger activate at once for an activate-on-press button and otherwise on a later click of the still-pressed button, and remove the pressed marker on release, drag end or cancel.

#### Scenario: Acceptance

- **GIVEN** an enabled button without activate-on-press
- **WHEN** a pointer press, then a click and then a release arrive, in the order Bevy picking emits them
- **THEN** pressed is inserted, one activate event fires on the click, and pressed is removed on the release

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that activates on pointer press for a plain button
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-268 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/button.rs:93`, `crates/bevy_ui_widgets/src/button.rs:70`, `crates/bevy_ui_widgets/src/button.rs:109`, `crates/bevy_ui_widgets/src/button.rs:122`, `crates/bevy_picking/src/events.rs:1104`.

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

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/button.rs:45`, `crates/bevy_ui_widgets/src/checkbox.rs:77`, `crates/bevy_ui_widgets/src/radio.rs:218`, `crates/bevy_ui_widgets/src/slider.rs:599`, `crates/bevy_ui_widgets/src/tabs.rs:153`, `crates/bevy_ui_widgets/src/list.rs:242`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-270 Checkbox toggle emits inverted value

When an enabled checkbox without activate-on-press is clicked, or an enabled checkbox is focused and receives a non-repeat Enter or Space press, the Hearth checkbox widget shall emit one final value-change carrying the inverse of its checked state, which the self-update observer applies by inserting or removing the checked marker.

#### Scenario: Acceptance

- **GIVEN** an unchecked checkbox with the self-update observer
- **WHEN** it is clicked twice
- **THEN** it reads checked and then unchecked

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits the current value instead of its inverse
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-270 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/checkbox.rs:53`, `crates/bevy_ui_widgets/src/checkbox.rs:77`, `crates/bevy_ui_widgets/src/checkbox.rs:280`, `crates/bevy_ui_widgets/src/lib.rs:122`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-271 Checkbox press focuses the checkbox root

When a pointer presses a checkbox or any descendant of it, the Hearth checkbox widget shall set input focus to the checkbox with cause Pressed and set focus-visible to false, also for a disabled checkbox, wherever those resources exist.

#### Scenario: Acceptance

- **GIVEN** a checkbox with a nested child two levels deep
- **WHEN** the inner child is clicked
- **THEN** the checkbox root is checked and focused

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that focuses the clicked child
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-271 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/checkbox.rs:103`, `crates/bevy_ui_widgets/src/checkbox.rs:108`, `crates/bevy_ui_widgets/src/checkbox.rs:111`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-272 Set and toggle checked requests

When an enabled checkbox receives a set-checked request naming a value different from its current state or a toggle-checked request, the Hearth checkbox widget shall emit one final value-change with the requested or inverted value.

#### Scenario: Acceptance

- **GIVEN** a checked checkbox
- **WHEN** set-checked true and then toggle-checked are triggered
- **THEN** the first emits nothing and the second emits false

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits a value-change for an unchanged set-checked
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-272 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/checkbox.rs:228`, `crates/bevy_ui_widgets/src/checkbox.rs:233`, `crates/bevy_ui_widgets/src/checkbox.rs:249`, `crates/bevy_ui_widgets/src/checkbox.rs:253`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-273 Radio selection emits button and group events

When an unchecked enabled radio button is clicked without activate-on-press, pressed with activate-on-press, or focused and given a non-repeat Enter or Space press, the Hearth radio widget shall emit a final true value-change on the button and, for a radio group ancestor, a final entity value-change naming the button on the nearest one, which the group self-update applies to its direct radio children.

#### Scenario: Acceptance

- **GIVEN** a group with radio buttons A and B and the self-update observer
- **WHEN** A is clicked and then B is clicked
- **THEN** only B is checked at the end

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves A checked after B is selected
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-273 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/radio.rs:187`, `crates/bevy_ui_widgets/src/radio.rs:252`, `crates/bevy_ui_widgets/src/radio.rs:303`, `crates/bevy_ui_widgets/src/radio.rs:316`, `crates/bevy_ui_widgets/src/radio.rs:361`.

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

When a focused radio group receives a non-repeat ArrowUp, ArrowLeft, ArrowDown, ArrowRight, Home or End press, the Hearth radio widget shall pick from its enabled radio descendants the previous, next, first or last button relative to the checked one, wrapping at the ends and starting from the last or first with none checked, and emit a final true value-change on that button and a final entity value-change on the group only for a changed selection.

#### Scenario: Acceptance

- **GIVEN** a focused group with enabled buttons A, B and C, C checked, and the radio self-update observer
- **WHEN** ArrowDown is pressed
- **THEN** A becomes checked

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stops at the last button
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-275 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/radio.rs:77`, `crates/bevy_ui_widgets/src/radio.rs:93`, `crates/bevy_ui_widgets/src/radio.rs:108`, `crates/bevy_ui_widgets/src/radio.rs:119`, `crates/bevy_ui_widgets/src/radio.rs:142`, `crates/bevy_ui_widgets/src/radio.rs:150`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-276 Slider keys step clamp and jump

When a focused enabled slider receives an ArrowLeft, ArrowRight, Home or End press, repeats included, the Hearth slider widget shall stop propagation and emit a final value-change equal to the value minus one step clamped, the value plus one step clamped, the range start or the range end, even for an unchanged value.

#### Scenario: Acceptance

- **GIVEN** a focused slider with value 50, range 0 to 100 and step 10
- **WHEN** ArrowRight is pressed, then ArrowLeft twice, then End and ArrowRight
- **THEN** values read 60, 40, 100 and 100

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that exceeds the range end
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-276 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/slider.rs:599`, `crates/bevy_ui_widgets/src/slider.rs:601`, `crates/bevy_ui_widgets/src/slider.rs:609`, `crates/bevy_ui_widgets/src/slider.rs:737`, `crates/bevy_ui_widgets/src/slider.rs:230`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-277 Slider range arithmetic

The Hearth slider range shall default to start 0 and end 1, return end minus start as span, the midpoint as center, from clamp the value limited to the lesser and the greater of start and end with a NaN bound ignored and never terminating the process, and the fraction of the span as thumb position, with 0.5 for a range whose end is not greater than its start.

Deviation from Bevy v0.20.1: Bevy clamps with f32::clamp(start, end), which panics when start is greater than end or a bound is NaN even though SliderRange::new accepts a reversed range with only a warning; Hearth clamps to the lesser and greater bound and ignores a NaN bound instead, so a bad range never terminates the process, citing `crates/bevy_ui_widgets/src/slider.rs:197` and `crates/bevy_ui_widgets/src/slider.rs:149` (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** a range built with new 0 and 100, a reversed range built with new 100 and 0, and a range with start NaN and end 10
- **WHEN** span, center, clamp 150 and thumb position 25 are read on the first, clamp 150 and clamp minus 5 on the second, and clamp 20 and clamp minus 5 on the third
- **THEN** results are 100, 50, 100 and 0.25, then 100 and 0, then 10 and minus 5, and the process keeps running

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that clamps with a panicking clamp(start, end) as Bevy does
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

When a pointer presses the track of an enabled slider rather than its thumb, the Hearth slider widget shall insert the pressed marker and emit a non-final value-change of the value minus one step for a click below it and plus one step otherwise in Step mode, the precision-rounded click value in Snap mode, clamped to the range, and nothing in the default Drag mode.

#### Scenario: Acceptance

- **GIVEN** a horizontal slider with value 50, range 0 to 100, step 10 and track click Step
- **WHEN** the track right of the thumb is pressed
- **THEN** a non-final value-change of 60 fires

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that jumps to the click position in Step mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-279 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/slider.rs:284`, `crates/bevy_ui_widgets/src/slider.rs:307`, `crates/bevy_ui_widgets/src/slider.rs:339`, `crates/bevy_ui_widgets/src/slider.rs:357`, `crates/bevy_ui_widgets/src/slider.rs:373`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-280 Slider drag captures pointer

When a drag starts on an enabled slider, the Hearth slider widget shall capture the pointer, record the current value as offset, emit for each drag a non-final value-change of offset plus drag distance over UI scale times span divided by the logical track length minus thumb length, at least 1, rounded by any precision and clamped, and at drag end emit it as final, remove pressed and release the capture.

#### Scenario: Acceptance

- **GIVEN** an enabled horizontal slider 200 logical pixels wide with no thumb, value 50, range 0 to 100, UI scale 1 and identity transform
- **WHEN** a primary drag starts on it and moves 20 pixels right
- **THEN** the pointer capture map names the slider and a non-final value-change of 60 fires

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the pointer uncaptured
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-280 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/slider.rs:394`, `crates/bevy_ui_widgets/src/slider.rs:513`, `crates/bevy_ui_widgets/src/slider.rs:531`, `crates/bevy_ui_widgets/src/slider.rs:541`, `crates/bevy_ui_widgets/src/slider.rs:545`, `crates/bevy_ui_widgets/src/slider.rs:489`, `crates/bevy_ui_widgets/src/slider.rs:491`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-281 Set slider value requests

When a set-slider-value request yields a clamped absolute, relative or step-relative value that differs from the current value, the Hearth slider widget shall emit one final value-change with that value, regardless of the interaction-disabled marker.

#### Scenario: Acceptance

- **GIVEN** a slider with value 0.5, range 0 to 1 and step 0.1
- **WHEN** a relative-step request of 2 arrives
- **THEN** a final value-change of 0.7 fires

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits a value-change for an unchanged value
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-281 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/slider.rs:716`, `crates/bevy_ui_widgets/src/slider.rs:717`, `crates/bevy_ui_widgets/src/slider.rs:724`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-282 Widget accessibility roles and slider values

The Hearth widgets shall require an accessibility node with the widget role for an entity that has none, and on each insert of a slider, slider value, slider range or slider step copy orientation as Vertical for a vertical slider and Horizontal otherwise, the numeric value, the range bounds and the step into that node.

#### Scenario: Acceptance

- **GIVEN** a tab list with one tab
- **WHEN** one update runs
- **THEN** the list role is TabList, the tab role is Tab and the tab is selectable

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the tab role unset
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-282 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/tabs.rs:53`, `crates/bevy_ui_widgets/src/tabs.rs:85`, `crates/bevy_ui_widgets/src/button.rs:28`, `crates/bevy_ui_widgets/src/slider.rs:619`, `crates/bevy_ui_widgets/src/slider.rs:634`, `crates/bevy_ui_widgets/src/slider.rs:642`, `crates/bevy_ui_widgets/src/slider.rs:651`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
