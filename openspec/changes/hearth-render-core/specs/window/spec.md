# Hearth windows, monitors, cursors and window messages

## ADDED Requirements

### Requirement: HRN-157 Window defaults

The Hearth window plugin shall create a default window with physical resolution 1280 by 720, backend scale factor 1.0 and no scale factor override, present mode Fifo, mode Windowed, position Automatic, level Normal, resizable, decorated and visible, titled with the current executable file stem or App for an unavailable stem or a build without std.

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:481`, `crates/bevy_window/src/window.rs:911`, `crates/bevy_window/src/window.rs:28`, `crates/bevy_window/src/window.rs:1242`, `crates/bevy_window/src/window.rs:1340`, `crates/bevy_window/src/window.rs:1398`.

Bridge ops: `canvas_set_size`; bridge gaps: `document-set-title`.

#### Scenario: Acceptance

- **GIVEN** a default window on a host with executable game
- **WHEN** its fields are read
- **THEN** the physical size is 1280 by 720, present mode is Fifo and the title is game

#### Scenario: Edge case

- **GIVEN** a default window in a build without std
- **WHEN** its title is read
- **THEN** the title is App

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-157 fails

### Requirement: HRN-158 Primary window spawn

When the window plugin builds with a primary window, the Hearth window plugin shall spawn one entity holding that window, the PrimaryWindow marker and an empty raw handle holder, plus any configured primary cursor options.

Source: Bevy v0.20.1 `crates/bevy_window/src/lib.rs:128`, `crates/bevy_window/src/lib.rs:130`, `crates/bevy_window/src/lib.rs:134`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a window plugin with the default primary window
- **WHEN** the app builds
- **THEN** exactly one entity holds Window and PrimaryWindow

#### Scenario: Edge case

- **GIVEN** a window plugin whose primary cursor options have grab mode Locked
- **WHEN** the app builds
- **THEN** the primary window entity holds those cursor options and an empty raw handle holder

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

#### Scenario: Edge case

- **GIVEN** no primary window entity
- **WHEN** WindowRef Primary is normalised and WindowRef Entity 7 is normalised
- **THEN** the first yields none and the second yields entity 7

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-159 fails

### Requirement: HRN-160 Window resolution and scale factor

The Hearth window plugin shall store the window size in physical pixels and report the logical size as physical size divided by the scale factor, using the override scale factor in place of the backend scale factor wherever an override is set.

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:939`, `crates/bevy_window/src/window.rs:985`, `crates/bevy_window/src/window.rs:976`, `crates/bevy_window/src/window.rs:993`.

Bridge ops: none (host-free); bridge gaps: `window-device-pixel-ratio`.

#### Scenario: Acceptance

- **GIVEN** a resolution of 1600 by 1200 with backend scale factor 2
- **WHEN** the logical width is read
- **THEN** it is 800; with an override of 1 it is 1600

#### Scenario: Edge case

- **GIVEN** a resolution of 1600 by 1200 with backend scale factor 2 and an override of 4
- **WHEN** the logical width and the base scale factor are read
- **THEN** the logical width is 400 and the base scale factor is 2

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

#### Scenario: Edge case

- **GIVEN** constraints with minimum width 0, minimum height -5 and infinite maximums
- **WHEN** check_constraints runs
- **THEN** the minimum width and height are both 1, the maximums stay infinite and no warning is logged

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-162 fails

### Requirement: HRN-163 Window position

When the host creates a window in Windowed mode, the Hearth window plugin shall leave an Automatic position to the window manager, place an At position at that physical point, and place a Centered position at the selected monitor position plus half of the difference between the monitor physical size and the window physical size (the logical size times the override scale factor or else the monitor scale factor), each difference saturating at zero and ignoring decorations, leaving the position to the window manager with a warning for a monitor selection that matches no monitor.

Source: Bevy v0.20.1 `crates/bevy_winit/src/winit_windows.rs:94`, `crates/bevy_winit/src/winit_windows.rs:469`, `crates/bevy_winit/src/winit_windows.rs:492`, `crates/bevy_winit/src/winit_windows.rs:505`, `crates/bevy_winit/src/winit_windows.rs:514`, `crates/bevy_winit/src/winit_windows.rs:518`.

Bridge ops: none (host-free); bridge gaps: `native-window-host`.

#### Scenario: Acceptance

- **GIVEN** a 1280 by 720 window with scale factor override 1 centred on a primary monitor of 1920 by 1080 at position 0, 0
- **WHEN** the host creates the window
- **THEN** the window top-left corner is placed at 320, 180

#### Scenario: Edge case

- **GIVEN** a 2000 by 720 window with scale factor override 1 centred on a primary monitor of 1920 by 1080 at position 100, 0
- **WHEN** the host creates the window
- **THEN** the window top-left corner is placed at 100, 180

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-163 fails

### Requirement: HRN-164 Cursor options

The Hearth window plugin shall default cursor options to visible, grab mode None and hit test enabled, and apply the grab mode through the host on every cursor options change, falling back from Locked to Confined and from Confined to None, treating a wasm-gc document without pointer lock support as a refused grab, and on a refused grab restoring the previously applied grab mode with a warning.

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:781`, `crates/bevy_winit/src/system.rs:617`, `crates/bevy_winit/src/system.rs:624`, `crates/bevy_winit/src/winit_windows.rs:421`, `crates/bevy_winit/src/winit_windows.rs:433`, `crates/bevy_winit/src/winit_windows.rs:443`.

Bridge ops: `canvas_request_pointer_lock`, `canvas_exit_pointer_lock`, `canvas_pointer_lock_active`.

#### Scenario: Acceptance

- **GIVEN** a window whose cursor grab mode is set to Locked
- **WHEN** the host applies the options
- **THEN** pointer lock is active

#### Scenario: Edge case

- **GIVEN** a wasm-gc window with grab mode None in a document without pointer lock support
- **WHEN** its grab mode is set to Locked and the host applies the options
- **THEN** pointer lock is not active, the grab mode reads None again and one warning is logged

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

#### Scenario: Edge case

- **GIVEN** a primary window with scale factor 2 and a host resize to 640 by 480 physical pixels
- **WHEN** the next update runs
- **THEN** one WindowResized message with logical width 320 and height 240 is readable

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-165 fails

### Requirement: HRN-166 App lifecycle activity

The Hearth window plugin shall report the app lifecycle states Running, WillSuspend and WillResume as active and Idle and Suspended as inactive.

Source: Bevy v0.20.1 `crates/bevy_window/src/event.rs:479`, `crates/bevy_winit/src/state.rs:788`.

Bridge ops: none (host-free); bridge gaps: `page-visibility-listener`.

#### Scenario: Acceptance

- **GIVEN** each app lifecycle state
- **WHEN** is_active is queried
- **THEN** it is true only for Running, WillSuspend and WillResume

#### Scenario: Edge case

- **GIVEN** the Idle and Suspended app lifecycle states
- **WHEN** is_active is queried
- **THEN** it is false for both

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

#### Scenario: Edge case

- **GIVEN** the default exit condition and one window
- **WHEN** the Last schedule runs while the window exists
- **THEN** no AppExit is written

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

#### Scenario: Edge case

- **GIVEN** a close request for a window entity that was despawned earlier in the same update
- **WHEN** the Last schedule runs
- **THEN** no ClosingWindow is inserted and the update completes without error

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-168 fails

### Requirement: HRN-169 Monitors

The Hearth window plugin shall spawn one entity per newly reported host monitor holding its name, physical size, position, refresh rate, scale factor and video modes, mark the host primary monitor with PrimaryMonitor, and despawn monitors no longer reported.

Source: Bevy v0.20.1 `crates/bevy_winit/src/system.rs:185`, `crates/bevy_winit/src/system.rs:203`, `crates/bevy_winit/src/system.rs:226`, `crates/bevy_winit/src/system.rs:234`.

Bridge ops: none (host-free); bridge gaps: `screen-details`.

#### Scenario: Acceptance

- **GIVEN** a host with two monitors
- **WHEN** the host backend reports them
- **THEN** two monitor entities exist and one holds PrimaryMonitor

#### Scenario: Edge case

- **GIVEN** a host with two tracked monitors that then reports only the first
- **WHEN** the host backend reports monitors again
- **THEN** the second monitor entity is despawned and the first remains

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

#### Scenario: Edge case

- **GIVEN** a window whose host handles cannot be acquired
- **WHEN** window creation completes
- **THEN** the entity holds no raw handle wrapper, its holder stays empty and WindowCreated is still sent

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-170 fails

### Requirement: HRN-171 Cursor icons

When a window CursorIcon is added, changed or removed, the Hearth window plugin shall queue that cursor for the host, queuing the Default system icon for a removed or default CursorIcon, where custom_cursor is enabled accepting image cursors, retried each frame until loaded, and URL cursors on wasm-gc only, falling back to Default with one error log for URL cursors elsewhere.

Source: Bevy v0.20.1 `crates/bevy_winit/src/cursor/mod.rs:111`, `crates/bevy_winit/src/cursor/mod.rs:148`, `crates/bevy_winit/src/cursor/mod.rs:191`, `crates/bevy_winit/src/cursor/mod.rs:210`, `crates/bevy_winit/src/cursor/mod.rs:214`, `crates/bevy_winit/src/cursor/mod.rs:226`, `crates/bevy_window/src/cursor/mod.rs:53`.

Bridge ops: none (host-free); bridge gaps: `canvas-set-cursor`.

#### Scenario: Acceptance

- **GIVEN** a window with the system cursor icon Pointer
- **WHEN** the cursor systems run
- **THEN** the host cursor is the pointer cursor

#### Scenario: Edge case

- **GIVEN** a window with the system cursor icon Pointer
- **WHEN** its CursorIcon component is removed and the cursor systems run
- **THEN** the host cursor is the default cursor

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

#### Scenario: Edge case

- **GIVEN** the OnPrimaryClosed exit condition and a primary window
- **WHEN** the Last schedule runs while the primary window exists
- **THEN** no AppExit is written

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

#### Scenario: Edge case

- **GIVEN** a window with scale factor 2 on an 800 by 600 physical window and physical cursor 900, 300
- **WHEN** the cursor position is read
- **THEN** it is none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-173 fails

### Requirement: HRN-271 Window monitor link

When a Window component changes, the Hearth window plugin shall link that window with OnMonitor to the Monitor entity of its current host monitor, replacing a link to a different monitor, and remove the link from a window for which the host reports no current monitor.

Source: Bevy v0.20.1 `crates/bevy_winit/src/system.rs:472`, `crates/bevy_winit/src/system.rs:477`, `crates/bevy_winit/src/system.rs:480`, `crates/bevy_winit/src/system.rs:483`.

Bridge ops: none (host-free); bridge gaps: `screen-details`.

#### Scenario: Acceptance

- **GIVEN** a window without OnMonitor whose host window is on tracked monitor entity 5
- **WHEN** the window title changes and the Last schedule runs
- **THEN** the window holds OnMonitor naming entity 5

#### Scenario: Edge case

- **GIVEN** a window linked with OnMonitor to a monitor and a host that reports no current monitor for it
- **WHEN** the window title changes and the Last schedule runs
- **THEN** the window no longer holds OnMonitor

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-271 fails
