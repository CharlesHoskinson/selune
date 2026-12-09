# Hearth pointer events, bubbling, drag and drop, and cursor icon (bevy_picking events, cursor)

## ADDED Requirements

### Requirement: HUI-423 Pointer event bubbling path

When a propagating pointer event is triggered on an entity, the Hearth picking events shall deliver it next to the parent of that entity, or to the window entity of the pointer target for a root entity that is not a window and whose pointer target is a window, and end propagation at any other root, at a window entity, and for enter and leave events, which are sent without propagation.

#### Scenario: Acceptance

- **GIVEN** root R with child C, a pointer on window W, and an observer for pointer over on C, R and W
- **WHEN** a pointer over event is triggered on C
- **THEN** the observers run on C, then R, then W, and the pointer location returned by the event equals the pointer position and target

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stops bubbling at the hierarchy root before the window
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-423 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/events.rs:88`, `crates/bevy_picking/src/events.rs:107`, `crates/bevy_picking/src/events.rs:121`, `crates/bevy_picking/src/events.rs:127`, `crates/bevy_picking/src/events.rs:136`, `crates/bevy_picking/src/events.rs:904`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-424 Over and out on hover changes

When pointer events dispatch, the Hearth picking events shall send for each pointer that has a location one out event for each entity hovered by that pointer last frame and not this frame and one over event for each entity hovered this frame and not last frame, with all out events before all over events and both before the events of that frame pointer inputs.

#### Scenario: Acceptance

- **GIVEN** mouse hovering A last frame and B this frame, and one move input this frame
- **WHEN** pointer events dispatch
- **THEN** out on A precedes over on B, and over on B precedes move on B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sends an over event for an entity that stayed hovered
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-424 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/events.rs:816`, `crates/bevy_picking/src/events.rs:847`, `crates/bevy_picking/src/events.rs:857`, `crates/bevy_picking/src/events.rs:868`, `crates/bevy_picking/src/events.rs:936`, `crates/bevy_picking/src/events.rs:941`, `crates/bevy_picking/src/events.rs:1026`, `crates/bevy_picking/src/events.rs:1045`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-425 Enter and leave over ancestor subsets

When pointer events dispatch, the Hearth picking events shall send enter events without propagation to a newly hovered entity and its ancestors that were not hovered and not ancestors of hovered entities last frame, and leave events without propagation to an unhovered entity and its ancestors that are not hovered and not ancestors of hovered entities this frame, each at most once per pointer and entity, with the in bounds flag true only for directly hovered entities.

Deviation from Bevy v0.20.1: Bevy builds enter events with a propagating pointer at `crates/bevy_picking/src/events.rs:1013`, so they also bubble to ancestors, although its comment at `crates/bevy_picking/src/events.rs:1010` says enter events send without propagation and its test at `crates/bevy_picking/src/events.rs:1493` expects no in bounds enter on the parent; Hearth sends enter events without propagation, like leave events at `crates/bevy_picking/src/events.rs:904`; the Bevy test was not run here, so whether upstream observably bubbles enter events is inferred from the code, not measured (tasks.md 3.35) (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** parent P with children C1 and C2, and an empty hover map
- **WHEN** the hover sets over five frames are C1, then C2 and P, then P, then C2, then empty
- **THEN** the enter and leave message totals after each frame are 2 and 0, 3 and 1, 3 and 2, 4 and 2, then 4 and 4, P is the target of one out of bounds enter message and one out of bounds leave message in total, and observers on P see exactly one out of bounds enter, one out of bounds leave and no in bounds enter or leave

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lets enter events propagate to ancestors, as Bevy does
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-425 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/events.rs:232`, `crates/bevy_picking/src/events.rs:296`, `crates/bevy_picking/src/events.rs:651`, `crates/bevy_picking/src/events.rs:682`, `crates/bevy_picking/src/events.rs:691`, `crates/bevy_picking/src/events.rs:724`, `crates/bevy_picking/src/events.rs:729`, `crates/bevy_picking/src/events.rs:877`, `crates/bevy_picking/src/events.rs:984`, `crates/bevy_picking/src/events.rs:1384`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-426 Press release and click with counts

When pointer events process a press or release input, the Hearth picking events shall first drop click history entries older than the multi-click interval, on press send a press to every entity hovered by that pointer this frame with a click count one above its retained count saturating at 255 or 1 without one, and on release send a click with the press duration and retained count to each entity hovered last frame that this pointer and button pressed, then a release to every entity hovered last frame, then clear the press and drag state of that button.

#### Scenario: Acceptance

- **GIVEN** mouse hovering A in both frames with a 500 millisecond multi-click interval
- **WHEN** press and release at 0 ms, then press and release at 200 ms
- **THEN** the events are press count 1, click count 1, release, press count 2, click count 2, release, all on A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that resets the click count for a second press within the interval
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-426 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/events.rs:1053`, `crates/bevy_picking/src/events.rs:1055`, `crates/bevy_picking/src/events.rs:1068`, `crates/bevy_picking/src/events.rs:1085`, `crates/bevy_picking/src/events.rs:1092`, `crates/bevy_picking/src/events.rs:1098`, `crates/bevy_picking/src/events.rs:1116`, `crates/bevy_picking/src/events.rs:1164`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-427 Drag and drop event sequence

When a pointer moves with a nonzero delta while a button presses an entity, the Hearth picking events shall send drag start once and then drag events with the distance from the press position and the delta from the previous drag position, send drag enter to hovered entities newly dragged over and drag over to hovered entities other than the dragged one, and on release send drag drop to each dragged over entity, then drag end with the total distance, then drag leave.

#### Scenario: Acceptance

- **GIVEN** mouse pressed on A at 0, 0 in an earlier dispatch and hovering A and B
- **WHEN** one pointer events dispatch processes moves to 3, 0 and 5, 0, then a release
- **THEN** A receives drag start, drag with distance 3, 0 and delta 3, 0, drag with distance 5, 0 and delta 2, 0, then drag end with distance 5, 0, and B receives drag enter, drag over twice, drag drop and drag leave

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sends drag start again on every move
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-427 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/events.rs:396`, `crates/bevy_picking/src/events.rs:413`, `crates/bevy_picking/src/events.rs:442`, `crates/bevy_picking/src/events.rs:464`, `crates/bevy_picking/src/events.rs:483`, `crates/bevy_picking/src/events.rs:502`, `crates/bevy_picking/src/events.rs:521`, `crates/bevy_picking/src/events.rs:599`, `crates/bevy_picking/src/events.rs:1176`, `crates/bevy_picking/src/events.rs:1219`, `crates/bevy_picking/src/events.rs:1127`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-428 Move scroll and cancel dispatch

When pointer events process a move with a nonzero delta, a scroll or a cancel input, the Hearth picking events shall send the matching move, scroll or cancel event to every entity hovered by that pointer this frame, send nothing for a zero delta move, and clear the press and drag state of a canceled pointer.

#### Scenario: Acceptance

- **GIVEN** mouse hovering A and B
- **WHEN** a move with delta 0, 0, a move with delta 1, 0, a scroll of y 2 and a cancel are processed
- **THEN** A and B each receive one move with delta 1, 0, one scroll with y 2 and one cancel, and the mouse button states hold no pressing entries afterwards

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sends a move event for a zero delta
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-428 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/events.rs:173`, `crates/bevy_picking/src/events.rs:374`, `crates/bevy_picking/src/events.rs:540`, `crates/bevy_picking/src/events.rs:1168`, `crates/bevy_picking/src/events.rs:1263`, `crates/bevy_picking/src/events.rs:1280`, `crates/bevy_picking/src/events.rs:1294`, `crates/bevy_picking/src/events.rs:1310`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.

### Requirement: HUI-429 Scroll unit conversion

The Hearth picking events shall convert a pixel unit scroll event to lines by dividing x and y by the pixels per line ratio, convert a line unit scroll event to pixels by multiplying by the ratio, and return an unchanged copy for a scroll already in the requested unit.

#### Scenario: Acceptance

- **GIVEN** a pixel scroll with x 40 and y 20 and a ratio of 20 pixels per line
- **WHEN** it is converted to lines, then the result to lines again
- **THEN** the result is a line scroll with x 2 and y 1, and the second conversion returns the same values

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that multiplies instead of divides when converting to lines
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-429 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/events.rs:563`, `crates/bevy_picking/src/events.rs:579`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-430 Pointer button state bookkeeping

The Hearth picking events shall keep one button state per pointer and button, create an empty state on mutable access, and clear only the pressing, dragging and dragging over records of a state while keeping its click history.

#### Scenario: Acceptance

- **GIVEN** a pointer state with no entries
- **WHEN** mutable access for mouse primary inserts a pressing entry and a click entry, then the mouse is cleared
- **THEN** read access for mouse primary returns a state with no pressing entry and one click entry, and read access for mouse middle returns none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that clears the click history on pointer clear
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-430 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/events.rs:622`, `crates/bevy_picking/src/events.rs:635`, `crates/bevy_picking/src/events.rs:699`, `crates/bevy_picking/src/events.rs:708`, `crates/bevy_picking/src/events.rs:713`, `crates/bevy_picking/src/events.rs:735`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-431 Pointer events also written as messages

When the Hearth picking events trigger a pointer event, the Hearth picking events shall also write the same event as one message of its type in the same frame.

#### Scenario: Acceptance

- **GIVEN** an app with the interaction plugin and a mouse hovering A for the first time
- **WHEN** pointer events dispatch
- **THEN** one over message and one enter message for A are readable in that frame

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that triggers observers without writing messages
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-431 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/events.rs:746`, `crates/bevy_picking/src/events.rs:873`, `crates/bevy_picking/src/events.rs:874`, `crates/bevy_picking/src/lib.rs:429`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-432 Cursor icon from hovered entity

When the cursor update runs, the Hearth picking cursor shall choose the override cursor first, then the entity cursor of the first mouse hovered entity found that holds one or has an ancestor holding one, taking the nearest such ancestor and ignoring cursors on window entities, then the default cursor, and insert the chosen cursor as the cursor icon of each window that has no cursor icon or whose icon differs from it, with the cursor icon plugin initialising a missing default cursor and a missing override cursor each on its own.

Deviation from Bevy v0.20.1: Bevy initialises the override cursor only when the default cursor is also missing, `crates/bevy_picking/src/cursor.rs:126`, so an app that inserts a default cursor first has no override cursor and `update_cursor` fails its resource validation and panics under the default error handler; Hearth always initialises the override cursor to none so the update never fails (council rule Q5-rule).

#### Scenario: Acceptance

- **GIVEN** a window with the default system cursor, entity C with no cursor whose parent P holds a pointer cursor, and the mouse hovering C
- **WHEN** the cursor update runs, then runs again unchanged, then an override of the text cursor is set and it runs
- **THEN** the window holds the pointer cursor after the first run, the second run inserts nothing, and the third run sets the text cursor; and in a second app that inserts a default cursor before adding the cursor icon plugin, the override cursor resource exists as none and the cursor update runs without fault

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that skips initialising the override cursor when a default cursor exists, as Bevy does
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-432 fails

Source: Bevy v0.20.1 `crates/bevy_picking/src/cursor.rs:87`, `crates/bevy_picking/src/cursor.rs:96`, `crates/bevy_picking/src/cursor.rs:99`, `crates/bevy_picking/src/cursor.rs:111`, `crates/bevy_picking/src/cursor.rs:64`, `crates/bevy_picking/src/cursor.rs:126`.

Bridge ops: none in ABI v3 covers the host part, see design.md Bridge gaps.
