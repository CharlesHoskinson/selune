# Platform extras

Further browser ops that Hearth design.md bridge gap tables name, as the ABI v4 candidate of the Jenevelle bridge (council ruling Q3). The ABI v3 operation manifest and its digest are not changed. Op arguments and returns are in design.md; Web API sources are cited by URL and not pinned.

## ADDED Requirements

### Requirement: HBR-028 Pointer identity and pressure

When the canvas receives a pointerdown, pointerup, pointermove or pointercancel event, the Jenevelle bridge glue shall deliver its pointerId, pointerType and pressure to the callback that the Wasm-GC module registered through canvas_add_pointer_detail_listener.

Ops: `canvas_add_pointer_detail_listener`.

Needed by: HFD-144..HFD-145, HUI-412..HUI-413.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/PointerEvent.

#### Scenario: Acceptance

- **GIVEN** a detail listener for pointerdown
- **WHEN** the harness dispatches a touch pointerdown with pointerId 7 and pressure 0.5
- **THEN** the callback receives pointer_id 7, pointer_type 2 and pressure 0.5

#### Scenario: Negative control

- **GIVEN** a glue mutant that reports every pointer as a mouse
- **WHEN** the same touch event is dispatched
- **THEN** pointer_type is 0 and the case fails

Evidence ceiling L0.

### Requirement: HBR-029 IME composition

When a Wasm-GC module calls an IME op of the ABI v4 candidate (attach a hidden input, set its cursor area, listen for composition events), the Jenevelle bridge glue shall make that DOM call and deliver the kind and UTF-8 data of each composition event to the registered callback.

Ops: `ime_attach_input`, `ime_set_cursor_area`, `ime_add_composition_listener`.

Needed by: HRN-165, HUI-088, HUI-091, HUI-319..HUI-320, HUI-365, HUI-395.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/HTMLElement/focus, https://developer.mozilla.org/en-US/docs/Web/API/CSSStyleDeclaration, https://developer.mozilla.org/en-US/docs/Web/API/CompositionEvent.

#### Scenario: Acceptance

- **GIVEN** an attached IME input with a composition listener
- **WHEN** the harness dispatches compositionupdate with data ni then compositionend with data 你
- **THEN** the callback receives kind 1 with ni and kind 2 with 你

#### Scenario: Negative control

- **GIVEN** a glue mutant that drops compositionupdate
- **WHEN** the same events are dispatched
- **THEN** no kind 1 call arrives and the case fails

Evidence ceiling L0.

### Requirement: HBR-030 Accessibility mirror

When a Wasm-GC module calls an accessibility op of the ABI v4 candidate (tree update, action listener), the Jenevelle bridge glue shall keep a DOM mirror whose elements carry the ARIA role, label and state of each node and deliver each activation of a mirror element to the registered callback with its node id.

Ops: `a11y_tree_update_arena`, `a11y_add_action_listener`.

Needed by: HRN-184, HUI-157, HUI-159..HUI-160, HUI-206..HUI-208, HUI-282, HUI-359, HUI-367..HUI-368, HUI-443..HUI-444.

Web API (not pinned): https://www.w3.org/TR/wai-aria-1.2/, https://developer.mozilla.org/en-US/docs/Web/API/Element/click_event.

#### Scenario: Acceptance

- **GIVEN** an update with a button node labelled Play and a switch node with toggled set
- **WHEN** the module applies it
- **THEN** the mirror holds an element with role button and name Play and an element with role switch and aria-checked true

#### Scenario: Negative control

- **GIVEN** a glue mutant that ignores the flags
- **WHEN** the same update is applied
- **THEN** the switch element has no aria-checked true and the case fails

Evidence ceiling L0.

### Requirement: HBR-031 Local font access

Where system font discovery is enabled, when a Wasm-GC module calls a local font op of the ABI v4 candidate (queryLocalFonts, FontData.blob), the Jenevelle bridge glue shall report the granted font count and write the family name, style name and file bytes of a requested font into the staging arena.

Ops: `local_fonts_query_start`, `local_font_read_arena`.

Needed by: HUI-064..HUI-065.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/Window/queryLocalFonts, https://developer.mozilla.org/en-US/docs/Web/API/FontData/blob.

#### Scenario: Acceptance

- **GIVEN** a browser with the Local Font Access API and permission granted
- **WHEN** the module queries and reads font 0
- **THEN** the arena holds its family, style and an sfnt file header

#### Scenario: Negative control

- **GIVEN** a browser without window.queryLocalFonts
- **WHEN** the module starts a query
- **THEN** local_fonts_query_start returns 0 and Hearth keeps the bundled fonts

Evidence ceiling L0.

### Requirement: HBR-032 Navigator information

When a Wasm-GC module calls a navigator information op of the ABI v4 candidate, the Jenevelle bridge glue shall return the navigator.platform, navigator.language or navigator.hardwareConcurrency value that the op names.

Ops: `navigator_platform_arena`, `navigator_language_arena`, `navigator_hardware_concurrency`.

Needed by: HEB-216, HEB-265, HUI-312..HUI-313.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/Navigator/platform, https://developer.mozilla.org/en-US/docs/Web/API/Navigator/language, https://developer.mozilla.org/en-US/docs/Web/API/Navigator/hardwareConcurrency.

#### Scenario: Acceptance

- **GIVEN** a harness page that overrides navigator.platform to MacIntel and hardwareConcurrency to 8
- **WHEN** the module calls navigator_platform_arena and navigator_hardware_concurrency
- **THEN** it reads MacIntel and 8, so Hearth picks Super as the command key

#### Scenario: Negative control

- **GIVEN** a page that overrides hardwareConcurrency to undefined
- **WHEN** the module calls navigator_hardware_concurrency
- **THEN** it returns 1

Evidence ceiling L0.

### Requirement: HBR-033 Error stack capture

When a Wasm-GC module calls error_stack_arena, the Jenevelle bridge glue shall write the stack string of a new JavaScript Error into the staging arena.

Ops: `error_stack_arena`.

Needed by: HEB-272..HEB-273, HEB-275.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Error/stack.

#### Scenario: Acceptance

- **GIVEN** a Chromium page
- **WHEN** the module calls error_stack_arena from a nested call
- **THEN** the arena holds a non-empty stack text

#### Scenario: Negative control

- **GIVEN** a page where Error.prototype.stack is undefined
- **WHEN** the module calls error_stack_arena
- **THEN** it returns 0 and Hearth takes the HEB-275 fallback

Evidence ceiling L0.

### Requirement: HBR-034 Document title

When a Wasm-GC module calls document_set_title_arena with a UTF-8 title, the Jenevelle bridge glue shall set document.title to that title.

Ops: `document_set_title_arena`.

Needed by: HRN-157, HRN-177..HRN-178.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/Document/title.

#### Scenario: Acceptance

- **GIVEN** a window title of Hearth demo
- **WHEN** the module calls document_set_title_arena
- **THEN** document.title equals Hearth demo

#### Scenario: Negative control

- **GIVEN** a glue mutant that decodes the title as Latin-1
- **WHEN** the title Selûne is set
- **THEN** document.title differs and the case fails

Evidence ceiling L0.

### Requirement: HBR-035 Display metrics and resize

When a Wasm-GC module calls a display metrics op of the ABI v4 candidate (devicePixelRatio read, metrics listener), the Jenevelle bridge glue shall return the current device pixel ratio or deliver each change of the canvas CSS size and ratio to the registered callback.

Ops: `window_device_pixel_ratio`, `canvas_add_metrics_listener`.

Needed by: HRN-160, HRN-165, HRN-179.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/Window/devicePixelRatio, https://developer.mozilla.org/en-US/docs/Web/API/ResizeObserver.

#### Scenario: Acceptance

- **GIVEN** a metrics listener on a 640 by 480 canvas
- **WHEN** the harness resizes the canvas to 800 by 600
- **THEN** the callback receives 800, 600 and the current ratio

#### Scenario: Negative control

- **GIVEN** a glue mutant that observes window resize only
- **WHEN** the canvas is resized by CSS without a window resize
- **THEN** no callback arrives and the case fails

Evidence ceiling L0.

### Requirement: HBR-036 Screen details

When a Wasm-GC module calls screen_details_arena, the Jenevelle bridge glue shall write the width, height, available width, available height and device pixel ratio of each screen that the browser exposes into the staging arena.

Ops: `screen_details_arena`.

Needed by: HRN-169, HRN-182.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/Window_Management_API.

#### Scenario: Acceptance

- **GIVEN** a page without the Window Management API
- **WHEN** the module calls screen_details_arena
- **THEN** the arena holds one record equal to window.screen and window.devicePixelRatio

#### Scenario: Negative control

- **GIVEN** a glue mutant that writes the canvas size as the screen size
- **WHEN** the same call runs
- **THEN** the record differs from window.screen and the case fails

Evidence ceiling L0.

### Requirement: HBR-037 Page visibility

When document.visibilityState changes, the Jenevelle bridge glue shall deliver the new visibility state to the callback that the Wasm-GC module registered through document_add_visibility_listener.

Ops: `document_add_visibility_listener`.

Needed by: HRN-166.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/Document/visibilitychange_event.

#### Scenario: Acceptance

- **GIVEN** a visibility listener
- **WHEN** the harness hides the page and shows it again
- **THEN** the callback receives 0 then 1

#### Scenario: Negative control

- **GIVEN** a glue mutant that reads document.hasFocus instead
- **WHEN** the page is hidden while it keeps focus
- **THEN** the callback receives 1 and the case fails

Evidence ceiling L0.

### Requirement: HBR-038 File drag and drop

When the canvas receives a drop event that carries files, the Jenevelle bridge glue shall report the file count to the callback that the Wasm-GC module registered through canvas_add_drop_listener and write each file name and its bytes into the staging arena on drop_file_read_arena.

Ops: `canvas_add_drop_listener`, `drop_file_read_arena`.

Needed by: HRN-165.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/HTML_Drag_and_Drop_API, https://developer.mozilla.org/en-US/docs/Web/API/DataTransfer/files.

#### Scenario: Acceptance

- **GIVEN** a drop listener and a harness drop of one file named level.ron of 42 bytes
- **WHEN** the module reads file 0
- **THEN** the callback reported 1 file and the arena holds level.ron and the 42 bytes

#### Scenario: Negative control

- **GIVEN** a glue mutant that omits preventDefault on dragover
- **WHEN** the same drop is dispatched
- **THEN** the browser navigates to the file and the callback never runs

Evidence ceiling L0.
