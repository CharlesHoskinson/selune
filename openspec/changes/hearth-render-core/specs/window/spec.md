# Hearth windows, monitors, cursors and window messages

## ADDED Requirements

### Requirement: HRN-157 Window defaults

The Hearth window plugin shall create a default window with physical resolution 1280 by 720, backend scale factor 1.0 and no scale factor override, present mode Fifo, mode Windowed, position Automatic, level Normal, resizable, decorated and visible, titled with the current executable file stem or App for an unavailable stem or a build without std.

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:481`, `crates/bevy_window/src/window.rs:911`, `crates/bevy_window/src/window.rs:27`, `crates/bevy_window/src/window.rs:1242`.

Bridge ops: `canvas_set_size`; bridge gaps: `document-set-title`.

#### Scenario: Acceptance

- **GIVEN** a default window on a host with executable game
- **WHEN** its fields are read
- **THEN** the physical size is 1280 by 720, present mode is Fifo and the title is game

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-157 fails

### Requirement: HRN-158 Primary window spawn

When the window plugin builds with a primary window, the Hearth window plugin shall spawn one entity holding that window, the PrimaryWindow marker and an empty raw handle holder, plus any configured primary cursor options.

Source: Bevy v0.20.1 `crates/bevy_window/src/lib.rs:128`, `crates/bevy_window/src/lib.rs:129`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a window plugin with the default primary window
- **WHEN** the app builds
- **THEN** exactly one entity holds Window and PrimaryWindow

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-158 fails

### Requirement: HRN-159 Window references

The Hearth window plugin shall normalise a window reference of Primary to the primary window entity and of Entity to that entity, returning none for a Primary reference without a primary window.

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:88`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a primary window entity 3
- **WHEN** WindowRef Primary is normalised
- **THEN** it yields entity 3

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-159 fails

### Requirement: HRN-160 Window resolution and scale factor

The Hearth window plugin shall store the window size in physical pixels and report the logical size as physical size divided by the scale factor, using the override scale factor in place of the backend scale factor wherever an override is set.

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:895`, `crates/bevy_window/src/window.rs:939`, `crates/bevy_window/src/window.rs:976`, `crates/bevy_window/src/window.rs:993`.

Bridge ops: none (host-free); bridge gaps: `window-device-pixel-ratio`.

#### Scenario: Acceptance

- **GIVEN** a resolution of 1600 by 1200 with backend scale factor 2
- **WHEN** the logical width is read
- **THEN** it is 800; with an override of 1 it is 1600

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-160 fails

### Requirement: HRN-161 Cursor position within bounds

If the stored physical cursor position has a coordinate below 0 or an x at or beyond the physical width or a y at or beyond the physical height, then the Hearth window plugin shall report no cursor position for that window.

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:631`, `crates/bevy_window/src/window.rs:620`, `crates/bevy_window/src/window.rs:1533`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a 800 by 600 physical window
- **WHEN** the physical cursor position is set to 800, 300
- **THEN** the cursor position reads as none

#### Scenario: Edge case

- **GIVEN** a 800 by 600 physical window
- **WHEN** the physical cursor position is set to 799.999, 300 and then to -0.001, 300
- **THEN** it reads as 799.999, 300 the first time and as none the second time

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-161 fails

### Requirement: HRN-162 Window resize constraints

The Hearth window plugin shall clamp resize constraint minimums to at least 1 and replace a maximum below its minimum with that minimum, logging a warning for each replaced maximum.

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:710`, `crates/bevy_window/src/window.rs:717`, `crates/bevy_window/src/window.rs:719`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** constraints with minimum width 500 and maximum width 400
- **WHEN** check_constraints runs
- **THEN** the minimum and maximum widths are both 500 and one warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-162 fails

### Requirement: HRN-163 Window position

When the host creates a window, the Hearth window plugin shall leave an Automatic position to the window manager, place an At position at that physical point, and place a Centered position at the selected monitor position plus half the monitor size minus the window physical size, saturating at zero and ignoring decorations.

Source: Bevy v0.20.1 `crates/bevy_winit/src/winit_windows.rs:469`, `crates/bevy_winit/src/winit_windows.rs:481`, `crates/bevy_window/src/window.rs:807`.

Bridge ops: none (host-free); bridge gaps: `native-window-host`.

#### Scenario: Acceptance

- **GIVEN** a 1280 by 720 window with scale factor override 1 centred on a primary monitor of 1920 by 1080 at position 0, 0
- **WHEN** the host creates the window
- **THEN** the window top-left corner is placed at 320, 180

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-163 fails

### Requirement: HRN-164 Cursor options

The Hearth window plugin shall default cursor options to visible, grab mode None and hit test enabled, and apply each changed grab mode through the host, falling back from Locked to Confined and from Confined to None and restoring the previous grab mode on a refused grab.

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:781`, `crates/bevy_winit/src/system.rs:597`, `crates/bevy_winit/src/winit_windows.rs:433`.

Bridge ops: `canvas_request_pointer_lock`, `canvas_exit_pointer_lock`, `canvas_pointer_lock_active`.

#### Scenario: Acceptance

- **GIVEN** a window whose cursor grab mode is set to Locked
- **WHEN** the host applies the options
- **THEN** pointer lock is active

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-164 fails

### Requirement: HRN-165 Window messages

The Hearth window plugin shall register the WindowEvent wrapper message and the window messages for resize, redraw requests, creation, closing, closed, close requests, destruction, cursor movement, entry and exit, IME, focus, occlusion, scale factor and backend scale factor changes, file drag and drop, moves, theme changes and app lifecycle.

Source: Bevy v0.20.1 `crates/bevy_window/src/lib.rs:107`, `crates/bevy_winit/src/state.rs:255`, `crates/bevy_winit/src/state.rs:1061`.

Bridge ops: `canvas_add_pointer_listener`, `canvas_add_key_listener`; bridge gaps: `window-resize-listener`, `window-focus-listener`, `ime-composition-listener`, `drag-drop-listener`.

#### Scenario: Acceptance

- **GIVEN** a primary window with scale factor 1 and a host resize to 640 by 480 physical pixels
- **WHEN** the next update runs
- **THEN** one WindowResized message with logical width 640 and height 480 is readable

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-165 fails

### Requirement: HRN-166 App lifecycle activity

The Hearth window plugin shall report the app lifecycle states Running, WillSuspend and WillResume as active and Idle and Suspended as inactive.

Source: Bevy v0.20.1 `crates/bevy_window/src/event.rs:461`, `crates/bevy_window/src/event.rs:479`.

Bridge ops: none (host-free); bridge gaps: `page-visibility-listener`.

#### Scenario: Acceptance

- **GIVEN** each app lifecycle state
- **WHEN** is_active is queried
- **THEN** it is true only for Running, WillSuspend and WillResume

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-166 fails

### Requirement: HRN-167 Exit when all windows close

Where the window exit condition is OnAllClosed, the Hearth window plugin shall send AppExit with success in every update in which no window exists.

Source: Bevy v0.20.1 `crates/bevy_window/src/lib.rs:143`, `crates/bevy_window/src/system.rs:18`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the default exit condition and two windows
- **WHEN** one window is despawned and the Last schedule runs, then the other is despawned and Last runs again
- **THEN** no AppExit is written on the first run and AppExit Success is written on the second run

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-167 fails

### Requirement: HRN-168 Close when requested

Where close_when_requested is enabled, the Hearth window plugin shall insert, in the Last schedule before the exit systems, ClosingWindow on each still-existing window named by a close request and despawn each window that already holds ClosingWindow.

Source: Bevy v0.20.1 `crates/bevy_window/src/lib.rs:151`, `crates/bevy_window/src/system.rs:50`, `crates/bevy_window/src/system.rs:57`, `crates/bevy_window/src/system.rs:64`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the default window plugin and a close request for the primary window
- **WHEN** two updates run
- **THEN** the window holds ClosingWindow after the first update and is despawned after the second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-168 fails

### Requirement: HRN-169 Monitors

The Hearth window plugin shall spawn one entity per newly reported host monitor holding its name, physical size, position, refresh rate, scale factor and video modes, mark the host primary monitor with PrimaryMonitor, despawn monitors no longer reported, and link each window to its current monitor with OnMonitor.

Source: Bevy v0.20.1 `crates/bevy_winit/src/system.rs:185`, `crates/bevy_winit/src/system.rs:226`, `crates/bevy_winit/src/system.rs:486`, `crates/bevy_window/src/monitor.rs:32`.

Bridge ops: none (host-free); bridge gaps: `screen-details`.

#### Scenario: Acceptance

- **GIVEN** a host with two monitors
- **WHEN** the host backend reports them
- **THEN** two monitor entities exist and one holds PrimaryMonitor

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-169 fails

### Requirement: HRN-170 Raw window handles

When the host creates a window and its window and display handles are available, the Hearth window plugin shall insert a raw handle wrapper holding both handles and a shared window reference, and store the same wrapper in any raw handle holder on that window.

Source: Bevy v0.20.1 `crates/bevy_winit/src/system.rs:94`, `crates/bevy_window/src/raw_handle.rs:66`.

Bridge ops: `canvas_get_context_webgl2`; bridge gaps: `native-window-host`.

#### Scenario: Acceptance

- **GIVEN** the default primary window created by the host backend
- **WHEN** window creation completes
- **THEN** the window entity holds a raw handle wrapper and its raw handle holder contains the same wrapper

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-170 fails

### Requirement: HRN-171 Cursor icons

When a window CursorIcon is added or changed, the Hearth window plugin shall queue that cursor for the host, defaulting to the Default system icon, where custom_cursor is enabled accepting image cursors, retried each frame until loaded, and URL cursors on wasm only, falling back to Default for URL cursors elsewhere.

Source: Bevy v0.20.1 `crates/bevy_winit/src/cursor/mod.rs:111`, `crates/bevy_winit/src/cursor/mod.rs:191`, `crates/bevy_winit/src/cursor/mod.rs:214`, `crates/bevy_window/src/cursor/mod.rs:53`.

Bridge ops: none (host-free); bridge gaps: `canvas-set-cursor`, `canvas2d-to-blob`.

#### Scenario: Acceptance

- **GIVEN** a window with the system cursor icon Pointer
- **WHEN** the cursor systems run
- **THEN** the host cursor is the pointer cursor

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-171 fails

### Requirement: HRN-172 Exit when the primary window closes

Where the window exit condition is OnPrimaryClosed, the Hearth window plugin shall send AppExit with success in every update in which no primary window exists.

Source: Bevy v0.20.1 `crates/bevy_window/src/system.rs:33`, `crates/bevy_window/src/lib.rs:140`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the OnPrimaryClosed exit condition, a primary window and a second window
- **WHEN** the primary window closes
- **THEN** AppExit is sent while the second window is still open

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-172 fails

### Requirement: HRN-173 Logical cursor position

The Hearth window plugin shall report the logical cursor position as the physical cursor position divided by the window scale factor.

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:620`, `crates/bevy_window/src/window.rs:631`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a window with scale factor 2 and physical cursor 400, 300
- **WHEN** the cursor position is read
- **THEN** it is 200, 150

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-173 fails
