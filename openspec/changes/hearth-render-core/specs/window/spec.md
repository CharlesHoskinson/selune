# Hearth windows, monitors, cursors and window messages

## ADDED Requirements

### Requirement: HRN-157 Window defaults

The Hearth window plugin shall create a default window with physical resolution 1280 by 720, no scale factor override, present mode Fifo, mode Windowed, position Automatic, level Normal and resizable set, titled with the executable file stem or App for an unknown stem.

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:164`, `crates/bevy_window/src/window.rs:480`, `crates/bevy_window/src/window.rs:910`, `crates/bevy_window/src/window.rs:28`.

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

When the window plugin builds with a primary window, the Hearth window plugin shall spawn one entity holding that window and the PrimaryWindow marker.

Source: Bevy v0.20.1 `crates/bevy_window/src/lib.rs:64`, `crates/bevy_window/src/window.rs:56`.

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

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:72`, `crates/bevy_window/src/window.rs:88`, `crates/bevy_window/src/window.rs:113`.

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

If a physical cursor position outside the window bounds is set, then the Hearth window plugin shall store no cursor position for that window.

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:620`, `crates/bevy_window/src/window.rs:651`, `crates/bevy_window/src/window.rs:1505`, `crates/bevy_window/src/window.rs:1533`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** a 800 by 600 physical window
- **WHEN** the physical cursor position is set to 800, 300
- **THEN** the cursor position reads as none

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-161 fails

### Requirement: HRN-162 Window resize constraints

The Hearth window plugin shall clamp resize constraint minimums to at least 1 and replace a maximum below its minimum with that minimum, logging a warning for each replaced maximum.

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:683`, `crates/bevy_window/src/window.rs:710`.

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

The Hearth window plugin shall default the window position to Automatic and let it be set to an explicit physical position or centred on a selected monitor.

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:802`, `crates/bevy_window/src/window.rs:823`, `crates/bevy_window/src/window.rs:833`.

Bridge ops: none (host-free); bridge gaps: `native-window-host`.

#### Scenario: Acceptance

- **GIVEN** a window position set with center on the primary monitor
- **WHEN** the host creates the window
- **THEN** the window centre equals the monitor centre

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-163 fails

### Requirement: HRN-164 Cursor options

The Hearth window plugin shall default cursor options to visible, grab mode None and hit test enabled and apply the grab modes None, Confined and Locked through the host.

Source: Bevy v0.20.1 `crates/bevy_window/src/window.rs:752`, `crates/bevy_window/src/window.rs:780`, `crates/bevy_window/src/window.rs:1080`.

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

The Hearth window plugin shall register and deliver window messages for resize, redraw requests, creation, close requests, closing, closed, destruction, cursor movement, entry and exit, IME, focus, occlusion, scale factor changes, file drag and drop, moves, theme changes and app lifecycle.

Source: Bevy v0.20.1 `crates/bevy_window/src/event.rs:39`, `crates/bevy_window/src/event.rs:103`, `crates/bevy_window/src/event.rs:192`, `crates/bevy_window/src/event.rs:255`, `crates/bevy_window/src/event.rs:504`.

Bridge ops: `canvas_add_pointer_listener`, `canvas_add_key_listener`; bridge gaps: `window-resize-listener`, `window-focus-listener`, `ime-composition-listener`, `drag-drop-listener`.

#### Scenario: Acceptance

- **GIVEN** a host resize of the primary window to 640 by 480
- **WHEN** the next update runs
- **THEN** one WindowResized message with width 640 and height 480 is readable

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

Source: Bevy v0.20.1 `crates/bevy_window/src/lib.rs:160`, `crates/bevy_window/src/system.rs:18`.

Bridge ops: none (host-free).

#### Scenario: Acceptance

- **GIVEN** the default exit condition and two windows
- **WHEN** both windows close
- **THEN** AppExit is sent once after the second closes

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-167 fails

### Requirement: HRN-168 Close when requested

Where close_when_requested is enabled, the Hearth window plugin shall mark a window as closing in the update in which its close request arrives and despawn it in the next update.

Source: Bevy v0.20.1 `crates/bevy_window/src/lib.rs:149`, `crates/bevy_window/src/system.rs:50`, `crates/bevy_window/src/window.rs:1470`.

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

The Hearth window plugin shall represent each host monitor as an entity holding its name, physical size, position, refresh rate, scale factor and video modes, mark the primary monitor, and link each window to its monitor.

Source: Bevy v0.20.1 `crates/bevy_window/src/monitor.rs:32`, `crates/bevy_window/src/monitor.rs:56`, `crates/bevy_window/src/monitor.rs:65`, `crates/bevy_window/src/window.rs:1560`.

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

The Hearth window plugin shall attach to each created window a raw handle wrapper holding the host window and display handles so that the renderer can create a surface for it.

Source: Bevy v0.20.1 `crates/bevy_window/src/raw_handle.rs:23`, `crates/bevy_window/src/raw_handle.rs:52`, `crates/bevy_window/src/raw_handle.rs:166`.

Bridge ops: `canvas_get_context_webgl2`; bridge gaps: `native-window-host`.

#### Scenario: Acceptance

- **GIVEN** a window created by the host backend
- **WHEN** the renderer prepares windows
- **THEN** the window entity holds a raw handle wrapper and a surface exists

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HRN-170 fails

### Requirement: HRN-171 Cursor icons

The Hearth window plugin shall set the cursor of a window from its CursorIcon component, using a system cursor icon, a custom image cursor or a URL cursor, and default the system cursor to Default.

Source: Bevy v0.20.1 `crates/bevy_window/src/cursor/mod.rs:45`, `crates/bevy_window/src/cursor/custom_cursor.rs:74`, `crates/bevy_window/src/cursor/system_cursor.rs:97`.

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

Source: Bevy v0.20.1 `crates/bevy_window/src/system.rs:33`, `crates/bevy_window/src/lib.rs:139`.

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
