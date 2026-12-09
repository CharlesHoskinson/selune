# Hearth host window backend and event loop

## ADDED Requirements

### Requirement: HRN-174 Host event loop runner

When the host window backend runs the app, the Hearth host window backend shall drive app updates from the host event loop (requestAnimationFrame on wasm-gc, the native window event loop on native) and exit the loop after an update that leaves AppExit messages, returning on native the first error AppExit among them or else Success, and on wasm-gc returning Success once the loop is spawned.

Source: Bevy v0.20.1 `crates/bevy_winit/src/state.rs:1031`, `crates/bevy_winit/src/state.rs:760`, `crates/bevy_app/src/app.rs:1406`, `crates/bevy_winit/src/lib.rs:156`.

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

While the lifecycle is active (running, will-suspend or will-resume), the Hearth host window backend shall run an app update in Continuous mode after a wait elapse or any event and in Reactive mode after a wait elapse or an event of an enabled kind (device, user or window), and in no other case outside the first five forced startup updates and the forced updates on suspend and resume transitions.

Source: Bevy v0.20.1 `crates/bevy_winit/src/state.rs:767`, `crates/bevy_winit/src/state.rs:545`, `crates/bevy_winit/src/state.rs:166`, `crates/bevy_winit/src/winit_config.rs:127`.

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

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-176 fails

### Requirement: HRN-177 Window creation from components

When the event loop resumes or is woken because a Window entity was added, the Hearth host window backend shall create a host window for each Window entity that has none, using its mode, position, size, title, level, theme and cursor options, binding the canvas matching the configured selector or appending a new canvas on the wasm-gc target, then insert the raw handle wrapper and send WindowCreated.

Source: Bevy v0.20.1 `crates/bevy_winit/src/system.rs:62`, `crates/bevy_winit/src/winit_windows.rs:56`, `crates/bevy_winit/src/winit_windows.rs:274`, `crates/bevy_winit/src/lib.rs:171`, `crates/bevy_winit/src/state.rs:198`.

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

When a Window component changes, the Hearth host window backend shall apply, in the Last schedule, to the host window each field that differs from its cached copy, including title, mode, position, size, decorations, level, theme and visibility, where a size change takes effect at once only if the host applies it immediately and otherwise through a later host resize event, and revert transparency changes with a warning.

Source: Bevy v0.20.1 `crates/bevy_winit/src/system.rs:320`, `crates/bevy_winit/src/system.rs:404`, `crates/bevy_winit/src/system.rs:518`, `crates/bevy_winit/src/lib.rs:157`.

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

Where the custom_cursor feature is enabled, the Hearth host window backend shall build a custom image window cursor by using rgba8 pixels as they are or converting rgba32float pixels to rgba8 by clamping to 0 to 1, scaling by 255 and rounding, rejecting other formats, cropping to the atlas or requested rectangle, applying the requested flips with the hotspot mirrored to match, and caching the host cursor by image, atlas, flips and rectangle.

Source: Bevy v0.20.1 `crates/bevy_winit/src/cursor/mod.rs:111`, `crates/bevy_winit/src/cursor/mod.rs:145`, `crates/bevy_winit/src/cursor/custom_cursor.rs:42`, `crates/bevy_winit/src/cursor/custom_cursor.rs:91`, `crates/bevy_winit/src/cursor/custom_cursor.rs:118`, `crates/bevy_winit/src/cursor/custom_cursor.rs:147`.

Bridge ops: none (host-free); bridge gaps: `canvas-set-cursor`, `canvas2d-to-blob`.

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
