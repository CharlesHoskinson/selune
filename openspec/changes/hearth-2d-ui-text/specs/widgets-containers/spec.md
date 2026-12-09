# Hearth headless containers: tabs, list, menu, dialog, modal, popover, scroll (bevy_ui_widgets)

## ADDED Requirements

### Requirement: HUI-283 Tab click requests selection

When a primary click lands on an enabled unselected tab of an enabled tab list, the Hearth tabs widget shall emit one final value-change naming that tab from the tab list without changing the selected-tab state.

#### Scenario: Acceptance

- **GIVEN** a tab list with tabs A and B and A selected, no self-update observer
- **WHEN** B is clicked
- **THEN** one request names B and the selected-tab state still names A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that updates the selected-tab state without the self-update observer
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-283 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/tabs.rs:128`, `crates/bevy_ui_widgets/src/tabs.rs:153`, `crates/bevy_ui_widgets/src/tabs.rs:158`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-284 Tab clicks without effect

If a click uses a non-primary button, targets the selected tab, or targets a disabled tab or a disabled tab list, then the Hearth tabs widget shall not emit a selection request.

#### Scenario: Acceptance

- **GIVEN** a tab list with tab B unselected
- **WHEN** B receives a secondary click
- **THEN** no selection request is recorded

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that changes selection on a secondary click
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-284 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/tabs.rs:128`, `crates/bevy_ui_widgets/src/tabs.rs:153`, `crates/bevy_ui_widgets/src/tabs.rs:185`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-285 Tab self update stores selection

When the tab list self-update observer receives a selection value-change from a tab list, the Hearth tabs widget shall store the value as the selected tab of that list.

#### Scenario: Acceptance

- **GIVEN** a tab list with the self-update observer
- **WHEN** a selection request for tab B fires
- **THEN** the selected-tab state names B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores the selection request
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-285 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/tabs.rs:109`, `crates/bevy_ui_widgets/src/tabs.rs:114`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-286 Tab keyboard navigation wraps

When a focused tab receives an arrow key along the list orientation, Home or End, the Hearth tabs widget shall move focus to the previous, next, first or last enabled tab with wrap, set focus-visible to true, and request selection of that tab under Automatic activation.

#### Scenario: Acceptance

- **GIVEN** a horizontal Manual tab list with tabs A, disabled B and C and A focused
- **WHEN** ArrowLeft is pressed
- **THEN** C is focused and no selection request fires

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that moves focus onto the disabled tab
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-286 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/tabs.rs:201`, `crates/bevy_ui_widgets/src/tabs.rs:256`, `crates/bevy_ui_widgets/src/tabs.rs:269`, `crates/bevy_ui_widgets/src/tabs.rs:270`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-287 Manual tabs select on Enter or Space

When a focused enabled unselected tab receives Enter or Space, the Hearth tabs widget shall request selection of that tab.

#### Scenario: Acceptance

- **GIVEN** a Manual tab list with tab B focused and A selected
- **WHEN** Enter is pressed
- **THEN** one selection request names B

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that ignores Enter in Manual mode
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-287 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/tabs.rs:216`, `crates/bevy_ui_widgets/src/tabs.rs:228`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-288 Tab derived selected and roving index

When focus, tab lists or tabs change, the Hearth tabs widget shall mark only the valid selected tab as selected and give tab index 0 to the focused enabled tab, else the selected tab, else the first enabled tab, and tab index minus 1 to the rest.

#### Scenario: Acceptance

- **GIVEN** a tab list with tabs A and B whose selected-tab state names an entity outside the list
- **WHEN** one update runs
- **THEN** no tab is marked selected, A has tab index 0 and B has minus 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the selected marker on an invalid selection
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-288 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/tabs.rs:289`, `crates/bevy_ui_widgets/src/tabs.rs:317`, `crates/bevy_ui_widgets/src/tabs.rs:335`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-289 List keyboard moves active descendant

When a focused list box receives an arrow, Home or End key, the Hearth list widget shall move the active descendant to the previous, next, first or last row with wrap, set focus-visible to true, and trigger a scroll-into-view request for that row.

#### Scenario: Acceptance

- **GIVEN** a focused list box with rows A, B and C and active descendant C
- **WHEN** ArrowDown is pressed
- **THEN** the active descendant is A

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that stops at the last row
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-289 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/list.rs:129`, `crates/bevy_ui_widgets/src/list.rs:190`, `crates/bevy_ui_widgets/src/list.rs:198`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-290 List selection requests and reselect

When a list row is clicked, activated with Space or Enter, or named in a set-selected request, the Hearth list widget shall emit a final entity value-change naming an unselected row or a reselect-row event for an already selected row, which the update-selection observer applies by marking only that row selected.

#### Scenario: Acceptance

- **GIVEN** a list box with rows A and B, A selected, and a list box multi-select marker
- **WHEN** B is clicked with the update-selection observer attached
- **THEN** B is selected and A is not

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps A selected next to B
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-290 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/list.rs:278`, `crates/bevy_ui_widgets/src/list.rs:268`, `crates/bevy_ui_widgets/src/list.rs:361`, `crates/bevy_ui_widgets/src/list.rs:389`, `crates/bevy_ui_widgets/src/list.rs:427`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-291 List focus sets active descendant

When a list box gains focus with no active descendant, the Hearth list widget shall set the active descendant to the first selected enabled row or the first enabled row, and reset it to none on the next focus loss.

#### Scenario: Acceptance

- **GIVEN** a list box with rows A and B and B selected
- **WHEN** the list box gains focus and then loses it
- **THEN** the active descendant is B and then none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sets the active descendant to the first row
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-291 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/list.rs:298`, `crates/bevy_ui_widgets/src/list.rs:312`, `crates/bevy_ui_widgets/src/list.rs:331`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-292 Menu button opens menu

When an enabled menu button is activated or receives ArrowUp, ArrowLeft, ArrowDown or ArrowRight, the Hearth menu widget shall emit a menu event with Toggle, Open Last or Open First from the button.

#### Scenario: Acceptance

- **GIVEN** an enabled focused menu button
- **WHEN** ArrowDown is pressed
- **THEN** one menu event with Open First is emitted from the button

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits Open Last for ArrowDown
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-292 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/menu.rs:429`, `crates/bevy_ui_widgets/src/menu.rs:457`, `crates/bevy_ui_widgets/src/menu.rs:466`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-293 Opening menu focuses first or last item

While a menu popup is in the Opening state, the Hearth menu widget shall focus the first or last focusable item of the popup with cause Navigated and switch the state to Open in PostUpdate.

#### Scenario: Acceptance

- **GIVEN** a menu popup in Opening Last with items X and Y
- **WHEN** one update runs
- **THEN** Y is focused and the popup state is Open

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the popup in Opening
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-293 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/menu.rs:163`, `crates/bevy_ui_widgets/src/menu.rs:171`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-294 Menu closes when focus leaves

When focus leaves the subtree of an Opening or Open menu popup or is cleared, the Hearth menu widget shall set the popup state to Closed and emit exactly one CloseAll menu event.

#### Scenario: Acceptance

- **GIVEN** an open popup whose item holds focus
- **WHEN** focus moves to an entity outside the popup and two updates run
- **THEN** the popup is Closed and one CloseAll event was counted

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits CloseAll on every frame after closing
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-294 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/menu.rs:188`, `crates/bevy_ui_widgets/src/menu.rs:208`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-295 Menu item activation closes menu

When an enabled menu item is clicked while pressed or receives Enter or Space, the Hearth menu widget shall trigger activate on the item followed by FocusRoot and CloseAll menu events.

#### Scenario: Acceptance

- **GIVEN** an open popup with a focused enabled item
- **WHEN** Enter is pressed
- **THEN** activate, FocusRoot and CloseAll are triggered in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that activates without closing the menu
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-295 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/menu.rs:237`, `crates/bevy_ui_widgets/src/menu.rs:348`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-296 Menu popup keyboard navigation

When a focused menu popup receives Escape, a layout-matching arrow key, Home or End, the Hearth menu widget shall emit CloseAll and FocusRoot for Escape, move focus to the previous, next, first or last item for the other keys with focus cleared on a failed move except for Row ArrowRight, and clear focus after a successful Row ArrowRight move.

#### Scenario: Acceptance

- **GIVEN** a Row menu popup with items X and Y and X focused
- **WHEN** ArrowRight is pressed
- **THEN** focus is set to Y and then cleared in the same handler, so input focus reads none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps Y focused after ArrowRight in a Row layout
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-296 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/menu.rs:262`, `crates/bevy_ui_widgets/src/menu.rs:277`, `crates/bevy_ui_widgets/src/menu.rs:307`, `crates/bevy_ui_widgets/src/menu.rs:310`, `crates/bevy_ui_widgets/src/menu.rs:316`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-297 Menu popup defaults

The Hearth menu widget shall default a menu popup to the Column layout, the Closed focus state and a modal tab group.

#### Scenario: Acceptance

- **GIVEN** a freshly spawned menu popup
- **WHEN** its components are read
- **THEN** layout is Column, state is Closed and its tab group is modal

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that defaults to the Row layout
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-297 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/menu.rs:95`, `crates/bevy_ui_widgets/src/menu.rs:123`, `crates/bevy_ui_widgets/src/menu.rs:125`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-298 Dialog stack z ordering

When a dialog is added or pressed, the Hearth dialog widget shall move it to the top of the dialog stack and assign each stacked dialog a global z index of 50 plus its stack position, capped at 89.

#### Scenario: Acceptance

- **GIVEN** dialogs A and B added in that order
- **WHEN** A is pressed
- **THEN** B has global z index 50 and A has 51

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps A below B after the press
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-298 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/dialog.rs:51`, `crates/bevy_ui_widgets/src/dialog.rs:77`, `crates/bevy_ui_widgets/src/dialog.rs:116`, `crates/bevy_ui_widgets/src/dialog.rs:139`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-299 Dialog drag stays inside window

When a primary drag moves a dialog drag handle, the Hearth dialog widget shall translate the enclosing dialog by the drag distance divided by UI scale, clamped so that the pointer stays 16 logical pixels inside the primary window.

#### Scenario: Acceptance

- **GIVEN** a dialog at translation 0,0 in an 800 by 600 window with drag start at 100,100
- **WHEN** the handle is dragged by minus 200,0
- **THEN** the dialog translation is minus 84,0

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that lets the dialog leave the window
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-299 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/dialog.rs:172`, `crates/bevy_ui_widgets/src/dialog.rs:201`, `crates/bevy_ui_widgets/src/dialog.rs:206`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-300 Modal barrier requests close

When the barrier of a modal dialog is clicked or receives Escape without repeat, the Hearth modal dialog widget shall stop propagation and emit one request-close event from the barrier.

#### Scenario: Acceptance

- **GIVEN** a modal dialog with a barrier
- **WHEN** the barrier is clicked
- **THEN** one request-close event names the barrier

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that closes on a click inside the dialog
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-300 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/modal.rs:55`, `crates/bevy_ui_widgets/src/modal.rs:74`, `crates/bevy_ui_widgets/src/modal.rs:61`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-301 Modal dialog traps and seeds focus

When a modal dialog is spawned, the Hearth modal dialog widget shall make its tab group modal and, 0.1 seconds later, focus the last focusable entity in the dialog and set focus-visible to true, keeping focus that already lies inside the dialog.

#### Scenario: Acceptance

- **GIVEN** a modal dialog with focusable entities X and Y and focus outside
- **WHEN** 0.1 seconds of time pass
- **THEN** Y is focused and focus-visible reads true

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that focuses the first focusable entity
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-301 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/modal.rs:45`, `crates/bevy_ui_widgets/src/modal.rs:90`, `crates/bevy_ui_widgets/src/modal.rs:114`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-302 Popover picks least occluded placement

When UI layout completes, the Hearth popover widget shall place the popover at the first listed placement whose rectangle loses the least area outside the window inset by the window margin, using the side, alignment and gap of that placement relative to the parent, and set its position type to absolute.

#### Scenario: Acceptance

- **GIVEN** a 100 by 40 popover under a parent at the window bottom with placements Bottom Start and Top Start, gap 4
- **WHEN** layout runs
- **THEN** the popover sits above the parent with a 4 pixel gap, left edges aligned

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the Bottom placement that is clipped
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-302 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/popover.rs:158`, `crates/bevy_ui_widgets/src/popover.rs:166`, `crates/bevy_ui_widgets/src/popover.rs:231`, `crates/bevy_ui_widgets/src/popover.rs:235`, `crates/bevy_ui_widgets/src/popover.rs:266`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-303 Popover side mirror

The Hearth popover widget shall mirror Top to Bottom, Bottom to Top, Left to Right and Right to Left.

#### Scenario: Acceptance

- **GIVEN** each popover side
- **WHEN** mirror is called
- **THEN** results are Bottom, Top, Right and Left

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that returns the same side
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-303 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/popover.rs:38`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-304 Scroll area wheel scrolling clamps

When a mouse wheel event reaches a scroll area, the Hearth scroll area widget shall subtract the pixel delta from the scroll position on each axis whose overflow is Scroll, clamped between 0 and content size minus visible size.

#### Scenario: Acceptance

- **GIVEN** a vertical scroll area with visible height 100, content height 300 and position 190
- **WHEN** a wheel delta of minus 50 pixels arrives
- **THEN** the vertical scroll position is 200

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that scrolls beyond the content end
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-304 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/scrollarea.rs:41`, `crates/bevy_ui_widgets/src/scrollarea.rs:44`, `crates/bevy_ui_widgets/src/scrollarea.rs:48`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-305 Scroll into view reveals target

When a scroll-into-view request names a descendant of a scroll area, the Hearth scroll area widget shall change the scroll position by the least amount that places the target inside the visible region, clamped to the scroll range.

#### Scenario: Acceptance

- **GIVEN** a scroll area of height 100 and content height 300 at position 0 with a row spanning 150 to 170
- **WHEN** a scroll-into-view request names the row
- **THEN** the vertical scroll position is 70

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves the row hidden
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-305 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/scrollarea.rs:88`, `crates/bevy_ui_widgets/src/scrollarea.rs:103`, `crates/bevy_ui_widgets/src/scrollarea.rs:115`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-306 Scrollbar thumb size and position

The Hearth scrollbar widget shall size the thumb as track length times visible size over content size, bounded below by the minimum thumb length and above by the track length, offset it by scroll position times free track over scroll range, and fill the track for content that fits.

#### Scenario: Acceptance

- **GIVEN** a vertical scrollbar with track 100, visible 100, content 400, scroll position 150 and minimum thumb 8
- **WHEN** the thumb update system runs
- **THEN** the thumb length is 25 and its offset is 37.5

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that sizes the thumb to the whole track
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-306 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/scrollbar.rs:324`, `crates/bevy_ui_widgets/src/scrollbar.rs:341`, `crates/bevy_ui_widgets/src/scrollbar.rs:121`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-307 Scrollbar track click and thumb drag

When a pointer presses the scrollbar track outside the thumb, the Hearth scrollbar widget shall move the scroll position one visible size toward the click, clamped to the scroll range.

#### Scenario: Acceptance

- **GIVEN** a vertical scrollbar over visible 100 and content 400 at position 0
- **WHEN** the track below the thumb is pressed
- **THEN** the scroll position is 100

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that moves the position to the click point
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-307 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/scrollbar.rs:181`, `crates/bevy_ui_widgets/src/scrollbar.rs:188`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-308 Observe bundle attaches observer

When an entity is spawned with an observe bundle, the Hearth widgets shall attach the bundled observer to that entity and add no component.

#### Scenario: Acceptance

- **GIVEN** an entity spawned with an observe bundle for a click observer
- **WHEN** the entity is clicked
- **THEN** the observer runs once for that entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that registers a global observer
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-308 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/observe.rs:82`, `crates/bevy_ui_widgets/src/observe.rs:77`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-309 Widget plugin group contents

The Hearth widgets plugin group shall add the button, checkbox, text input, list box, menu, dialog, modal dialog, popover, radio group, scroll area, scrollbar, slider, tab and pointer focus plugins.

#### Scenario: Acceptance

- **GIVEN** an app with the widgets plugin group
- **WHEN** the plugin list is read
- **THEN** it holds those 14 plugins in that order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that omits the pointer focus plugin
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-309 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/lib.rs:89`, `crates/bevy_ui_widgets/src/lib.rs:93`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-310 Scrollbar thumb drag maps to content

When a primary drag moves a scrollbar thumb, the Hearth scrollbar widget shall set the scroll position to the position at drag start plus drag distance times content size over track length, clamped to the scroll range.

#### Scenario: Acceptance

- **GIVEN** a vertical scrollbar with track 100 over content 400 and visible 100 at position 0
- **WHEN** the thumb is dragged down 10 pixels
- **THEN** the scroll position is 40

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that moves the content by the raw drag distance
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-310 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/scrollbar.rs:210`, `crates/bevy_ui_widgets/src/scrollbar.rs:246`, `crates/bevy_ui_widgets/src/scrollbar.rs:267`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HUI-311 Modal dialog body keeps clicks

When a click lands on a modal dialog body, the Hearth modal dialog widget shall stop the click from propagating and emit no request-close event.

#### Scenario: Acceptance

- **GIVEN** a modal dialog with a barrier
- **WHEN** the dialog body is clicked
- **THEN** no request-close event fires and the barrier receives no click

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that closes the dialog on a body click
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HUI-311 fails

Source: Bevy v0.20.1 `crates/bevy_ui_widgets/src/modal.rs:61`.

Bridge ops: none (host-free behaviour, native and wasm-gc).
