# Hearth host window backend and event loop

## ADDED Requirements

### Requirement: HRN-174 Host event loop runner

When the host window backend runs the app, the Hearth host window backend shall drive app updates from the host event loop (requestAnimationFrame on wasm-gc, the native window event loop on native) and exit the loop after an update that leaves AppExit messages, returning on native the first error AppExit among them or else Success, and on wasm-gc returning Success once the loop is spawned.

Source: Bevy v0.20.1 `crates/bevy_winit/src/state.rs:1031`, `crates/bevy_winit/src/state.rs:1044`, `crates/bevy_winit/src/state.rs:1049`, `crates/bevy_winit/src/state.rs:760`, `crates/bevy_app/src/app.rs:1406`, `crates/bevy_winit/src/lib.rs:156`.

External: wasm-gc event scheduling follows the winit 0.30 Web backend (external, not in the input tree).

Bridge ops: `raf_request`, `raf_cancel`, `bridge_handshake_v3`, `bridge_dispose_v3`; bridge gaps: `native-window-host`.

#### Scenario: Acceptance

- **GIVEN** a native app with the host window backend whose third update sends AppExit with error code 2
- **WHEN** the runner runs
- **THEN** three updates run and the runner returns code 2

#### Scenario: Edge case

- **GIVEN** a native app whose first update sends AppExit Success and then AppExit with error code 3
- **WHEN** the runner runs
- **THEN** one update runs and the runner returns code 3, the first error exit

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-174 fails

### Requirement: HRN-175 Update modes

While the lifecycle is active (running, will-suspend or will-resume), the Hearth host window backend shall run an app update in Continuous mode after a wait elapse or any event and in Reactive mode after a wait elapse or an event of an enabled kind (device, user or window), and in no other case outside the first five forced startup updates and the forced updates on suspend and resume transitions, running a decided update only if no update has run since the last host redraw or every window is invisible.

Source: Bevy v0.20.1 `crates/bevy_winit/src/state.rs:767`, `crates/bevy_winit/src/state.rs:788`, `crates/bevy_winit/src/state.rs:545`, `crates/bevy_winit/src/state.rs:551`, `crates/bevy_winit/src/state.rs:572`, `crates/bevy_winit/src/state.rs:638`, `crates/bevy_winit/src/state.rs:166`, `crates/bevy_winit/src/winit_config.rs:127`.

Bridge ops: `raf_request`; bridge gaps: `host-timer`.

#### Scenario: Acceptance

- **GIVEN** a running app past its five forced startup updates in Reactive mode with a 5 second wait and device events disabled, whose wait has not elapsed
- **WHEN** only a device event arrives
- **THEN** the update decision is false, and it becomes true once the 5 second wait has elapsed

#### Scenario: Edge case

- **GIVEN** an app in Continuous mode past its startup updates that has run its suspend transition update and is now suspended
- **WHEN** a window event arrives
- **THEN** no app update runs

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-175 fails

### Requirement: HRN-176 Winit settings presets

The Hearth host window backend shall provide the presets game (focused Continuous, unfocused reactive low-power at 1/60 s, also the default), desktop_app (reactive 5 s, unfocused reactive low-power 60 s), mobile (reactive 1/60 s, unfocused reactive low-power 1 s) and continuous (Continuous for both), and select the focused mode for an app with at least one focused window and the unfocused mode for an app with none.

Source: Bevy v0.20.1 `crates/bevy_winit/src/winit_config.rs:18`, `crates/bevy_winit/src/winit_config.rs:31`, `crates/bevy_winit/src/winit_config.rs:44`, `crates/bevy_winit/src/winit_config.rs:54`, `crates/bevy_winit/src/winit_config.rs:73`, `crates/bevy_winit/src/winit_config.rs:64`, `crates/bevy_winit/src/state.rs:540`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the desktop_app preset and an unfocused window
- **WHEN** update_mode is read
- **THEN** it is reactive low-power with a 60 second wait

#### Scenario: Edge case

- **GIVEN** the default settings and no focused window
- **WHEN** update_mode is read
- **THEN** it is reactive low-power with a 1/60 second wait, the game preset

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-176 fails

### Requirement: HRN-177 Window creation from components

When the event loop resumes or is woken because a Window entity was added, the Hearth host window backend shall create a host window for each Window entity added since the last creation pass that has no host window, using its mode, position, size, title, level, theme and cursor options, binding the canvas matching the configured selector or appending a new canvas on the wasm-gc target, then store the host scale factor, insert the raw handle wrapper only if both host handles are acquired, and send WindowCreated for every created window.

Source: Bevy v0.20.1 `crates/bevy_winit/src/system.rs:62`, `crates/bevy_winit/src/system.rs:84`, `crates/bevy_winit/src/system.rs:94`, `crates/bevy_winit/src/system.rs:133`, `crates/bevy_winit/src/lib.rs:260`, `crates/bevy_winit/src/winit_windows.rs:56`, `crates/bevy_winit/src/winit_windows.rs:274`, `crates/bevy_winit/src/lib.rs:171`, `crates/bevy_winit/src/state.rs:180`, `crates/bevy_winit/src/state.rs:198`.

Bridge ops: `canvas_set_size`, `canvas_get_rect`; bridge gaps: `document-set-title`, `native-window-host`.

#### Scenario: Acceptance

- **GIVEN** a Window entity of 640 by 480 titled demo with no canvas selector on wasm-gc
- **WHEN** the event loop handles the window-added wake
- **THEN** a canvas of logical size 640 by 480 is appended, the entity holds a raw handle wrapper and one WindowCreated message names it

#### Scenario: Edge case

- **GIVEN** a Window entity that already has a host window
- **WHEN** the event loop handles another window-added wake
- **THEN** no second host window is created

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-177 fails

### Requirement: HRN-178 Window component changes reach the host

When a Window component changes, the Hearth host window backend shall apply, in the Last schedule, to the host window each field that differs from its cached copy, including title, mode, position, size, decorations, level, theme and visibility, where a size change takes effect at once only if the host applies it immediately and otherwise through a later host resize event, send WindowResized for a size the host applies at once and WindowScaleFactorChanged for a changed app-side scale factor, and revert transparency changes and, on the wasm-gc target, canvas selector changes, each with a warning.

Source: Bevy v0.20.1 `crates/bevy_winit/src/system.rs:320`, `crates/bevy_winit/src/system.rs:338`, `crates/bevy_winit/src/system.rs:404`, `crates/bevy_winit/src/system.rs:409`, `crates/bevy_winit/src/system.rs:417`, `crates/bevy_winit/src/system.rs:519`, `crates/bevy_winit/src/system.rs:525`, `crates/bevy_winit/src/system.rs:592`, `crates/bevy_winit/src/lib.rs:157`.

Bridge ops: `canvas_set_size`; bridge gaps: `document-set-title`, `fullscreen-request`.

#### Scenario: Acceptance

- **GIVEN** a window whose title changes from a to b
- **WHEN** the Last schedule of one update runs
- **THEN** the host window title is b

#### Scenario: Edge case

- **GIVEN** a window created opaque whose transparent field is set to true
- **WHEN** the Last schedule of one update runs
- **THEN** the field is reset to false and the host window is unchanged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-178 fails

### Requirement: HRN-179 Resize and scale factor reactions

When the host reports a new size or scale factor for a window, the Hearth host window backend shall update the Window resolution and send WindowResized for every size report and WindowBackendScaleFactorChanged for every scale factor report, and send WindowScaleFactorChanged only when no scale factor override is set and the new factor differs from the prior one.

Source: Bevy v0.20.1 `crates/bevy_winit/src/state.rs:255`, `crates/bevy_winit/src/state.rs:1061`, `crates/bevy_winit/src/state.rs:1077`, `crates/bevy_winit/src/state.rs:1186`, `crates/bevy_winit/src/state.rs:1314`.

Bridge ops: none (host-free); bridge gaps: `window-resize-listener`, `window-device-pixel-ratio`.

#### Scenario: Acceptance

- **GIVEN** a window at scale factor 1 and a host report of scale factor 2
- **WHEN** one update runs
- **THEN** the resolution scale factor is 2 and one message of each scale factor kind exists

#### Scenario: Edge case

- **GIVEN** a window at scale factor 1 and a host report of scale factor 1
- **WHEN** one update runs
- **THEN** one WindowBackendScaleFactorChanged message and no WindowScaleFactorChanged message exist

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-179 fails

### Requirement: HRN-180 Input conversion

The Hearth host window backend shall convert host keyboard input, mouse buttons and touch input to Hearth input values, mapping physical key codes it does not list to an unidentified key code, and convert Hearth system cursor icons, window levels, themes, enabled buttons and resize directions to host values, mapping system cursor icons it does not list to the default icon.

Source: Bevy v0.20.1 `crates/bevy_winit/src/converters.rs:18`, `crates/bevy_winit/src/converters.rs:41`, `crates/bevy_winit/src/converters.rs:63`, `crates/bevy_winit/src/converters.rs:101`, `crates/bevy_winit/src/converters.rs:301`, `crates/bevy_winit/src/converters.rs:307`, `crates/bevy_winit/src/converters.rs:651`, `crates/bevy_winit/src/converters.rs:716`.

Bridge ops: `canvas_add_key_listener`, `canvas_add_pointer_listener`, `canvas_remove_listener`.

#### Scenario: Acceptance

- **GIVEN** a host key-down of the physical key A with logical key a
- **WHEN** it is converted
- **THEN** the result is KeyCode A pressed with logical character a

#### Scenario: Edge case

- **GIVEN** a host physical key code that the converter does not list
- **WHEN** it is converted
- **THEN** the result is an unidentified key code with an unidentified native code

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-180 fails

### Requirement: HRN-181 Pressed keys released on focus loss

When a window loses focus and no window gains focus in the same update, the Hearth host window backend shall send one KeyboardFocusLost message and, for each window that lost focus, a non-repeat key release without text for every key held on that window, and clear its pressed key set.

Source: Bevy v0.20.1 `crates/bevy_winit/src/system.rs:141`, `crates/bevy_winit/src/system.rs:158`, `crates/bevy_winit/src/system.rs:168`, `crates/bevy_winit/src/state.rs:281`.

Bridge ops: none (host-free); bridge gaps: `window-focus-listener`.

#### Scenario: Acceptance

- **GIVEN** a window with keys W and Shift held
- **WHEN** the window loses focus and no window gains focus
- **THEN** one KeyboardFocusLost message and two key release messages for W and Shift are sent

#### Scenario: Edge case

- **GIVEN** a window with key W held
- **WHEN** focus moves from it to another Hearth window in the same update
- **THEN** no key release and no KeyboardFocusLost message are sent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-181 fails

### Requirement: HRN-182 Monitor discovery

When the event loop is about to wait, the Hearth host window backend shall spawn one Monitor entity for each host monitor it does not yet track, marking the host primary monitor with PrimaryMonitor, despawn the entities of tracked monitors the host no longer reports, and return the tracked monitor handle at a given index or for a given monitor entity.

Source: Bevy v0.20.1 `crates/bevy_winit/src/state.rs:478`, `crates/bevy_winit/src/system.rs:185`, `crates/bevy_winit/src/system.rs:234`, `crates/bevy_winit/src/winit_monitors.rs:25`, `crates/bevy_winit/src/winit_monitors.rs:30`.

Bridge ops: none (host-free); bridge gaps: `screen-details`, `native-window-host`.

#### Scenario: Acceptance

- **GIVEN** a host with one monitor that then reports two
- **WHEN** the event loop reaches its wait twice
- **THEN** two monitor entities exist

#### Scenario: Edge case

- **GIVEN** a host with two tracked monitors that then reports only the first
- **WHEN** the event loop reaches its wait
- **THEN** the second monitor entity is despawned and the first remains

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-182 fails

### Requirement: HRN-183 Custom cursor images

Where the custom_cursor feature is enabled, the Hearth host window backend shall build a custom image window cursor by using rgba8 pixels as they are or converting rgba32float pixels to rgba8 by clamping to 0 to 1, scaling by 255 and rounding, rejecting other formats, cropping to the atlas or requested rectangle, applying the requested flips with the hotspot mirrored to match, and caching the host cursor by image, atlas, flips and rectangle, handing a new image cursor to the wasm-gc canvas as a PNG data URL.

Source: Bevy v0.20.1 `crates/bevy_winit/src/cursor/mod.rs:111`, `crates/bevy_winit/src/cursor/mod.rs:145`, `crates/bevy_winit/src/cursor/custom_cursor.rs:42`, `crates/bevy_winit/src/cursor/custom_cursor.rs:91`, `crates/bevy_winit/src/cursor/custom_cursor.rs:118`, `crates/bevy_winit/src/cursor/custom_cursor.rs:147`.

Bridge ops: none (host-free); bridge gaps: `canvas-set-cursor`.

#### Scenario: Acceptance

- **GIVEN** a 100 by 200 cursor rectangle with hotspot 10, 20 flipped on x
- **WHEN** the hotspot is transformed
- **THEN** it is 89, 20 and transforming again returns 10, 20

#### Scenario: Edge case

- **GIVEN** a custom cursor image in a format that is neither rgba8 nor rgba32float
- **WHEN** the cursor update runs
- **THEN** no host cursor is created and a warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-183 fails

### Requirement: HRN-184 Accessibility tree bridge

The Hearth host window backend shall attach an accessibility adapter to every host window, deliver queued host action requests to the app as action request messages in PostUpdate, and, with accessibility requested, managed updates enabled and an input focus resource present, publish the primary window node tree with the focused node to the host.

Source: Bevy v0.20.1 `crates/bevy_winit/src/accessibility.rs:135`, `crates/bevy_winit/src/accessibility.rs:176`, `crates/bevy_winit/src/accessibility.rs:188`, `crates/bevy_winit/src/accessibility.rs:195`, `crates/bevy_winit/src/accessibility.rs:239`, `crates/bevy_winit/src/accessibility.rs:314`.

Bridge ops: none (host-free); bridge gaps: `dom-aria-mirror`.

#### Scenario: Acceptance

- **GIVEN** a window with one labelled button node and a host click action on it
- **WHEN** the next PostUpdate runs
- **THEN** one action request message targets that node

#### Scenario: Edge case

- **GIVEN** a secondary window with accessibility nodes and accessibility requested
- **WHEN** the accessibility update runs
- **THEN** only the primary window node tree is published

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-184 fails

### Requirement: HRN-266 Browser window operations without effect

Where the target is wasm-gc, when the app requests a minimise, maximise, drag move, drag resize, window position change, window level change or fullscreen video mode on a window, the Hearth host window backend shall accept the request without error, log a warning only the first time each such operation kind is requested, and leave the canvas size, position and document stacking unchanged.

Source: Bevy v0.20.1 `crates/bevy_winit/src/system.rs:376`, `crates/bevy_winit/src/system.rs:490`, `crates/bevy_winit/src/system.rs:494`, `crates/bevy_winit/src/system.rs:498`, `crates/bevy_winit/src/system.rs:503`, `crates/bevy_winit/src/system.rs:514`, `crates/bevy_winit/src/winit_windows.rs:362`.

External: the per-operation Web behaviour follows the winit 0.30 Web backend (external, not in the input tree).

Bridge ops: `canvas_get_rect`.

#### Scenario: Acceptance

- **GIVEN** a wasm-gc window with a 640 by 480 canvas
- **WHEN** set_maximized(true) is called in two successive updates and the Last schedule runs after each
- **THEN** the canvas stays 640 by 480 and exactly one warning is logged

#### Scenario: Edge case

- **GIVEN** a wasm-gc window whose window level is set to AlwaysOnTop and which then calls start_drag_move
- **WHEN** the Last schedule runs
- **THEN** no error is returned, the canvas is unchanged and one warning per operation kind is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-266 fails

### Requirement: HRN-267 Browser fullscreen mapping

Where the target is wasm-gc, when a window is created in or changes to a BorderlessFullscreen or Fullscreen mode, the Hearth host window backend shall request browser fullscreen for that window canvas through the Fullscreen API, ignoring the monitor selection and any video mode selection, and exit browser fullscreen for a change back to Windowed mode.

Source: Bevy v0.20.1 `crates/bevy_winit/src/winit_windows.rs:73`, `crates/bevy_winit/src/winit_windows.rs:84`, `crates/bevy_winit/src/winit_windows.rs:381`, `crates/bevy_winit/src/system.rs:342`, `crates/bevy_winit/src/system.rs:359`, `crates/bevy_winit/src/system.rs:365`, `crates/bevy_winit/src/system.rs:368`.

External: the Fullscreen API mapping follows the winit 0.30 Web backend (external, not in the input tree).

Bridge ops: none (host-free); bridge gaps: `fullscreen-request`.

#### Scenario: Acceptance

- **GIVEN** a wasm-gc window in Windowed mode
- **WHEN** its mode is set to BorderlessFullscreen on the primary monitor and the Last schedule runs
- **THEN** one browser fullscreen request targets that window canvas

#### Scenario: Edge case

- **GIVEN** a wasm-gc window in Fullscreen mode with a specific 1920 by 1080 video mode
- **WHEN** its mode is set to Windowed and the Last schedule runs
- **THEN** one browser fullscreen exit is requested and no video mode change is attempted

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-267 fails

### Requirement: HRN-268 Browser canvas per window

Where the target is wasm-gc, when the host creates a window, the Hearth host window backend shall back every Window entity, including each window after the first, with a canvas element and never an OS window, binding the element matched by that window canvas selector (windows with the same selector share that element) or else appending a new canvas element to the document, set the canvas style width and height to 100 percent for a window with fit_canvas_to_parent set, and suppress browser default event handling on the canvas for a window with prevent_default_event_handling set.

Source: Bevy v0.20.1 `crates/bevy_winit/src/winit_windows.rs:274`, `crates/bevy_winit/src/winit_windows.rs:288`, `crates/bevy_winit/src/winit_windows.rs:290`, `crates/bevy_winit/src/system.rs:62`, `crates/bevy_winit/src/system.rs:103`, `crates/bevy_window/src/window.rs:251`, `crates/bevy_window/src/window.rs:266`.

External: canvas append and default prevention follow the winit 0.30 Web backend (external, not in the input tree).

Bridge ops: `canvas_set_size`, `canvas_get_rect`, `canvas_add_pointer_listener`, `canvas_add_key_listener`.

#### Scenario: Acceptance

- **GIVEN** a wasm-gc app with a primary window bound to selector #game and a second Window entity with no selector
- **WHEN** both windows are created
- **THEN** the primary window uses the #game canvas, a second canvas is appended to the document and each entity holds its own raw handle wrapper

#### Scenario: Edge case

- **GIVEN** a wasm-gc window with fit_canvas_to_parent set
- **WHEN** the window is created
- **THEN** its canvas style width and height are both 100%

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-268 fails

### Requirement: HRN-269 Missing browser canvas

If a wasm-gc window canvas selector is invalid or matches no element when the host creates that window, then the Hearth host window backend shall log an error naming the selector and create no host window and send no WindowCreated message for that entity.

Source: Bevy v0.20.1 `crates/bevy_winit/src/winit_windows.rs:277`, `crates/bevy_winit/src/winit_windows.rs:279`, `crates/bevy_winit/src/winit_windows.rs:284`.

Deviation from Bevy v0.20.1: Bevy panics with Cannot query for canvas element or Cannot find element, terminating the app; Hearth logs and skips the window (council ruling Q5-rule), `crates/bevy_winit/src/winit_windows.rs:284`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a wasm-gc Window entity whose canvas selector is #missing and a document with no such element
- **WHEN** the event loop handles the window-added wake
- **THEN** an error naming #missing is logged, the app keeps running and no WindowCreated message names that entity

#### Scenario: Edge case

- **GIVEN** a wasm-gc Window entity whose canvas selector is the invalid selector [[
- **WHEN** the event loop handles the window-added wake
- **THEN** an error naming [[ is logged and no host window is created for that entity

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-269 fails

### Requirement: HRN-270 Native window state requests

Where the target is native, when the app calls set_maximized, set_minimized, start_drag_move or start_drag_resize on a window, the Hearth host window backend shall consume each pending request once in the next Last schedule and pass it to the native host window, logging a warning for each drag move or drag resize the host refuses.

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:531`, `crates/bevy_window/src/window.rs:538`, `crates/bevy_window/src/window.rs:546`, `crates/bevy_window/src/window.rs:554`, `crates/bevy_window/src/window.rs:1117`, `crates/bevy_window/src/window.rs:1132`, `crates/bevy_winit/src/system.rs:490`, `crates/bevy_winit/src/system.rs:498`, `crates/bevy_winit/src/system.rs:503`.

Bridge ops: none (host-free); bridge gaps: `native-window-host`.

#### Scenario: Acceptance

- **GIVEN** a native window on which set_maximized(true) is called
- **WHEN** the Last schedule runs twice
- **THEN** the host window is maximised once and the second run sends no maximise request

#### Scenario: Edge case

- **GIVEN** a native window whose host refuses drag moves and on which start_drag_move is called
- **WHEN** the Last schedule runs
- **THEN** one warning is logged and the pending move request is cleared

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-270 fails
