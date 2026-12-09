# Host input, clock, timer and console slice

Window input, clocks, timers and console ops in the first group of the bridge change, as the ABI v4 candidate of the Jenevelle bridge (council ruling Q3). The ABI v3 operation manifest and its digest are not changed. Op arguments and returns are in design.md; Web API sources are cited by URL and not pinned.

## ADDED Requirements

### Requirement: HBR-014 Wheel input

When the canvas receives a wheel event, the Jenevelle bridge glue shall deliver its deltaX, deltaY and deltaMode to the callback that the Wasm-GC module registered through canvas_add_wheel_listener.

Ops: `canvas_add_wheel_listener`.

Needed by: HFD-142..HFD-143, HUI-411, HUI-428, HXT-135, HXT-144.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/Element/wheel_event.

#### Scenario: Acceptance

- **GIVEN** a wheel listener registered on the canvas
- **WHEN** the harness dispatches a wheel event with deltaY 3 and deltaMode DOM_DELTA_LINE
- **THEN** the callback receives delta_y 3 and delta_mode 1

#### Scenario: Negative control

- **GIVEN** a glue mutant that drops deltaMode
- **WHEN** the same event is dispatched
- **THEN** the callback receives delta_mode 0 and the case fails

Evidence ceiling L0.

### Requirement: HBR-015 Window focus

When the window gains or loses focus, the Jenevelle bridge glue shall deliver the new focus state to the callback that the Wasm-GC module registered through window_add_focus_listener.

Ops: `window_add_focus_listener`.

Needed by: HFD-140, HRN-165, HRN-181.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/Window/focus_event.

#### Scenario: Acceptance

- **GIVEN** a focus listener and a held key
- **WHEN** the harness blurs the window and then focuses it
- **THEN** the callback receives 0 then 1, so Hearth can emit KeyboardFocusLost

#### Scenario: Negative control

- **GIVEN** a glue mutant that listens to blur only
- **WHEN** the window is focused again
- **THEN** no focused 1 call arrives and the case fails

Evidence ceiling L0.

### Requirement: HBR-016 Fullscreen

When a Wasm-GC module calls a fullscreen op of the ABI v4 candidate (requestFullscreen, exitFullscreen, fullscreenElement), the Jenevelle bridge glue shall make that call on the canvas or the document and return or deliver its result to the module.

Ops: `canvas_request_fullscreen`, `document_exit_fullscreen`, `fullscreen_active`.

Needed by: HRN-178.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/Element/requestFullscreen, https://developer.mozilla.org/en-US/docs/Web/API/Document/exitFullscreen, https://developer.mozilla.org/en-US/docs/Web/API/Document/fullscreenElement.

#### Scenario: Acceptance

- **GIVEN** a trusted click handler on the canvas
- **WHEN** the module calls canvas_request_fullscreen
- **THEN** the callback receives status 0 and fullscreen_active returns 1

#### Scenario: Negative control

- **GIVEN** a call outside any trusted input event
- **WHEN** canvas_request_fullscreen runs
- **THEN** the callback receives a non-zero status and fullscreen_active returns 0

Evidence ceiling L0.

### Requirement: HBR-017 Monotonic and wall clocks

When a Wasm-GC module calls perf_now or date_now_ms, the Jenevelle bridge glue shall return the performance.now or Date.now value in milliseconds as a Double, with perf_now values that never decrease within one bridge instance.

Ops: `perf_now`, `date_now_ms`.

Needed by: HEA-207..HEA-209, HEB-238, HEB-252, HUI-426, HXT-117..HXT-118, HXT-148..HXT-150.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/Performance/now, https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Date/now.

#### Scenario: Acceptance

- **GIVEN** a bridge instance outside any animation frame callback
- **WHEN** the module calls perf_now twice with a 5 ms busy wait between the calls
- **THEN** the second value is at least 5 greater than the first

#### Scenario: Negative control

- **GIVEN** a glue mutant that returns the last requestAnimationFrame timestamp
- **WHEN** the same two calls run outside an animation frame
- **THEN** the values are equal and the case fails

Evidence ceiling L0.

### Requirement: HBR-018 Host timer

When a host timer that a Wasm-GC module set through timer_set_timeout expires before any timer_clear_timeout call for it, the Jenevelle bridge glue shall invoke the registered callback exactly once.

Ops: `timer_set_timeout`, `timer_clear_timeout`.

Needed by: HEB-279, HRN-175.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/Window/setTimeout, https://developer.mozilla.org/en-US/docs/Web/API/Window/clearTimeout.

#### Scenario: Acceptance

- **GIVEN** a timer set with a delay of 1 ms
- **WHEN** the harness waits 50 ms
- **THEN** the callback ran once

#### Scenario: Negative control

- **GIVEN** a timer cleared with timer_clear_timeout before it expires
- **WHEN** the harness waits 50 ms
- **THEN** the callback did not run

Evidence ceiling L0.

### Requirement: HBR-019 Console sink

When a Wasm-GC module calls console_log_arena with a level and a UTF-8 message in the staging arena, the Jenevelle bridge glue shall write that message through the console method of that level.

Ops: `console_log_arena`.

Needed by: HEB-088, HEB-130, HEB-215, HEB-218, HFD-164..HFD-166.

Web API (not pinned): https://developer.mozilla.org/en-US/docs/Web/API/console.

#### Scenario: Acceptance

- **GIVEN** a page that records console calls
- **WHEN** the module logs the message hearth at level 1
- **THEN** console.warn received hearth once

#### Scenario: Negative control

- **GIVEN** a glue mutant that writes every level through console.log
- **WHEN** the same call runs
- **THEN** console.warn received nothing and the case fails

Evidence ceiling L0.
