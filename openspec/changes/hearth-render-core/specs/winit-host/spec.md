# Hearth host window backend and event loop

## ADDED Requirements

### Requirement: HRN-174 Host event loop runner

When the host window backend runs the app, the Hearth host window backend shall drive app updates from the host event loop, using requestAnimationFrame callbacks on the wasm-gc target and the native window event loop on the native target, and stop the loop with the exit code of the first AppExit.

Source: Bevy v0.20.1 `crates/bevy_winit/src/state.rs:1031`, `crates/bevy_winit/src/lib.rs:66`.

Bridge ops: `raf_request`, `raf_cancel`, `bridge_handshake_v3`, `bridge_dispose_v3`; bridge gaps: `native-window-host`.

#### Scenario: Acceptance

- **GIVEN** an app with the host window backend whose third update sends AppExit with code 2
- **WHEN** the runner runs
- **THEN** three updates run and the runner returns code 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-174 fails

### Requirement: HRN-175 Update modes

The Hearth host window backend shall run an app update in Continuous mode on every loop wake, and in Reactive mode only after the wait elapses or an event of an enabled kind (device, user or window) arrives, never in a lifecycle state that is not active.

Source: Bevy v0.20.1 `crates/bevy_winit/src/winit_config.rs:84`, `crates/bevy_winit/src/state.rs:767`.

Bridge ops: `raf_request`; bridge gaps: `host-timer`.

#### Scenario: Acceptance

- **GIVEN** Reactive mode with a 5 second wait that ignores device events and a device event arriving after 1 second
- **WHEN** 6 seconds pass
- **THEN** exactly one update runs, at the 5 second wake

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-175 fails

### Requirement: HRN-176 Winit settings presets

The Hearth host window backend shall provide the presets game (focused Continuous, unfocused reactive low-power at 1/60 s), desktop_app (reactive 5 s, unfocused reactive low-power 60 s), mobile (reactive 1/60 s, unfocused reactive low-power 1 s) and continuous (Continuous for both), and choose the focused or unfocused mode from window focus.

Source: Bevy v0.20.1 `crates/bevy_winit/src/winit_config.rs:6`, `crates/bevy_winit/src/winit_config.rs:18`, `crates/bevy_winit/src/winit_config.rs:31`, `crates/bevy_winit/src/winit_config.rs:44`, `crates/bevy_winit/src/winit_config.rs:64`.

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

When a Window entity is spawned, the Hearth host window backend shall create a host window, or bind the configured canvas on the wasm-gc target, with the component size, title, position, mode and cursor options, and attach the raw handle wrapper.

Source: Bevy v0.20.1 `crates/bevy_winit/src/system.rs:49`, `crates/bevy_winit/src/winit_windows.rs:56`.

Bridge ops: `canvas_set_size`, `canvas_get_rect`; bridge gaps: `document-set-title`, `native-window-host`.

#### Scenario: Acceptance

- **GIVEN** a Window entity of 640 by 480 titled demo on wasm-gc
- **WHEN** the next update runs
- **THEN** the canvas is sized 640 by 480 and the entity holds a raw handle wrapper

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-177 fails

### Requirement: HRN-178 Window component changes reach the host

When a field of a Window component changes, the Hearth host window backend shall apply that field to the host window in the same update, including size, title, mode, position, cursor options and visibility.

Source: Bevy v0.20.1 `crates/bevy_winit/src/system.rs:49`, `crates/bevy_winit/src/winit_windows.rs:469`.

Bridge ops: `canvas_set_size`; bridge gaps: `document-set-title`, `fullscreen-request`.

#### Scenario: Acceptance

- **GIVEN** a window whose title changes from a to b
- **WHEN** one update runs
- **THEN** the host window title is b

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-178 fails

### Requirement: HRN-179 Resize and scale factor reactions

When the host reports a new size or scale factor for a window, the Hearth host window backend shall update the Window resolution and send WindowResized or WindowBackendScaleFactorChanged and WindowScaleFactorChanged messages, sending none for an unchanged value.

Source: Bevy v0.20.1 `crates/bevy_winit/src/state.rs:1061`, `crates/bevy_winit/src/state.rs:1077`, `crates/bevy_winit/src/state.rs:1119`, `crates/bevy_winit/src/state.rs:1274`.

Bridge ops: none (host-free); bridge gaps: `window-resize-listener`, `window-device-pixel-ratio`.

#### Scenario: Acceptance

- **GIVEN** a window at scale factor 1 and a host report of scale factor 2
- **WHEN** one update runs
- **THEN** the resolution scale factor is 2 and one message of each scale factor kind exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-179 fails

### Requirement: HRN-180 Input conversion

The Hearth host window backend shall convert host keyboard, mouse button, touch, key code, logical key, cursor icon, window level, theme, enabled button and resize direction values to the Hearth input and window values one to one.

Source: Bevy v0.20.1 `crates/bevy_winit/src/converters.rs:18`, `crates/bevy_winit/src/converters.rs:101`, `crates/bevy_winit/src/converters.rs:307`, `crates/bevy_winit/src/converters.rs:651`.

Bridge ops: `canvas_add_key_listener`, `canvas_add_pointer_listener`, `canvas_remove_listener`.

#### Scenario: Acceptance

- **GIVEN** a host key-down of the physical key A with logical key a
- **WHEN** it is converted
- **THEN** the result is KeyCode A pressed with logical character a

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-180 fails

### Requirement: HRN-181 Pressed keys released on focus loss

When a window loses focus, the Hearth host window backend shall send a key release for every key held on that window and clear its pressed key set.

Source: Bevy v0.20.1 `crates/bevy_winit/src/system.rs:168`, `crates/bevy_winit/src/system.rs:652`.

Bridge ops: none (host-free); bridge gaps: `window-focus-listener`.

#### Scenario: Acceptance

- **GIVEN** a window with keys W and Shift held
- **WHEN** the window loses focus
- **THEN** two key release messages for W and Shift are sent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-181 fails

### Requirement: HRN-182 Monitor discovery

The Hearth host window backend shall spawn one monitor entity per host monitor at startup and on each monitor change, despawn entities of removed monitors, and find a monitor entity by index.

Source: Bevy v0.20.1 `crates/bevy_winit/src/system.rs:185`, `crates/bevy_winit/src/winit_monitors.rs:15`, `crates/bevy_winit/src/winit_monitors.rs:25`.

Bridge ops: none (host-free); bridge gaps: `screen-details`, `native-window-host`.

#### Scenario: Acceptance

- **GIVEN** a host with one monitor that then reports two
- **WHEN** two updates run
- **THEN** two monitor entities exist

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-182 fails

### Requirement: HRN-183 Custom cursor images

When a window cursor is a custom image, the Hearth host window backend shall convert the image to RGBA8, apply the requested flip and rectangle, transform the hotspot to match, and cache the host cursor by image and options.

Source: Bevy v0.20.1 `crates/bevy_winit/src/cursor/custom_cursor.rs:11`, `crates/bevy_winit/src/cursor/custom_cursor.rs:300`, `crates/bevy_winit/src/cursor/custom_cursor.rs:532`.

Bridge ops: none (host-free); bridge gaps: `canvas-set-cursor`, `canvas2d-to-blob`.

#### Scenario: Acceptance

- **GIVEN** a 100 by 200 cursor rectangle with hotspot 10, 20 flipped on x
- **WHEN** the hotspot is transformed
- **THEN** it is 89, 20 and transforming again returns 10, 20

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-183 fails

### Requirement: HRN-184 Accessibility tree bridge

Where accessibility is enabled, the Hearth host window backend shall expose the accessibility tree of each window to the host assistive technology and deliver host action requests to the app as messages.

Source: Bevy v0.20.1 `crates/bevy_winit/src/accessibility.rs:31`, `crates/bevy_winit/src/accessibility.rs:42`, `crates/bevy_winit/src/accessibility.rs:311`.

Bridge ops: none (host-free); bridge gaps: `dom-aria-mirror`.

#### Scenario: Acceptance

- **GIVEN** a window with one labelled button node and a host click action on it
- **WHEN** the action arrives
- **THEN** one action request message targets that node

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-184 fails
