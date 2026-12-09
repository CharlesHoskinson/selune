# Hearth native host windows, cursor and monitors

## ADDED Requirements

### Requirement: HNH-007 Window creation

When the host window backend asks for a window, the Hearth native host shall create an SDL3 window with the requested title, logical size, position, decorations, resizability, transparency, visibility and window mode, with the Vulkan and high pixel density flags set, and return its SDL3 window id.

Source: SDL3 release-3.4.22 `SDL_video.h` (SDL_CreateWindow, SDL_WINDOW_VULKAN, SDL_WINDOW_HIGH_PIXEL_DENSITY); Bevy v0.20.1 `crates/bevy_winit/src/winit_windows.rs:56`.

Serves: HRN-177, HRN-163, HRN-157.

#### Scenario: Acceptance

- **GIVEN** a Window component titled "probe", 800 by 600 logical, Centered on the primary monitor
- **WHEN** the backend asks for the window
- **THEN** an SDL3 window with that title and a logical size of 800 by 600 exists and its id is returned

#### Scenario: Edge case

- **GIVEN** a Window with visible false
- **WHEN** the backend asks for the window
- **THEN** the SDL3 window is created hidden

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-007 fails

### Requirement: HNH-008 Raw window and display handles

When an SDL3 window is created, the Hearth native host shall read the platform window and display handles (X11 window number and display, Wayland surface and display, or Win32 window and instance handles) from the SDL3 window properties and return them as the raw handle pair of that window.

Source: SDL3 release-3.4.22 `SDL_video.h` (SDL_GetWindowProperties, SDL_PROP_WINDOW_X11_WINDOW_NUMBER, SDL_PROP_WINDOW_WAYLAND_SURFACE_POINTER, SDL_PROP_WINDOW_WIN32_HWND_POINTER).

Serves: HRN-170, HRN-128.

#### Scenario: Acceptance

- **GIVEN** a window created under a Wayland session
- **WHEN** the host reads its handles
- **THEN** the raw handle pair holds the Wayland surface and display pointers and wgpu-native creates a surface from them

#### Scenario: Edge case

- **GIVEN** a window under an X11 session
- **WHEN** the host reads its handles
- **THEN** the pair holds the X11 window number and display pointer

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-008 fails

### Requirement: HNH-009 Physical size and scale factor reports

When SDL3 reports a pixel size change or a display scale change for a window, the Hearth native host shall report to the host window backend the physical size read from the SDL3 window size in pixels and the backend scale factor read from the SDL3 window display scale.

Source: SDL3 release-3.4.22 `SDL_video.h` (SDL_GetWindowSizeInPixels, SDL_GetWindowDisplayScale), `SDL_events.h` (SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED, SDL_EVENT_WINDOW_DISPLAY_SCALE_CHANGED).

Serves: HRN-160, HRN-179.

#### Scenario: Acceptance

- **GIVEN** an 800 by 600 logical window moved to a monitor with display scale 2
- **WHEN** SDL3 reports the scale change and the pixel size change
- **THEN** the backend receives physical size 1600 by 1200 and backend scale factor 2

#### Scenario: Edge case

- **GIVEN** a resize to 0 by 0 pixels while minimised
- **WHEN** SDL3 reports the size
- **THEN** the host reports 0 by 0 and the surface rule of HRN-128 clamps it to 1 by 1

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-009 fails

### Requirement: HNH-010 Window changes applied through SDL3

When the host window backend applies a changed window field, the Hearth native host shall make the matching SDL3 call for title, size, position, minimum and maximum size, decorations, window level, visibility, minimise, maximise and focus, and report whether SDL3 applied the change at once.

Source: SDL3 release-3.4.22 `SDL_video.h` (SDL_SetWindowTitle, SDL_SetWindowSize, SDL_SetWindowPosition, SDL_SetWindowMinimumSize, SDL_SetWindowMaximumSize, SDL_SetWindowBordered, SDL_SetWindowAlwaysOnTop, SDL_ShowWindow, SDL_MinimizeWindow, SDL_MaximizeWindow, SDL_RaiseWindow, SDL_SyncWindow).

Serves: HRN-178, HRN-162, HRN-163.

#### Scenario: Acceptance

- **GIVEN** a window whose title changes to "two"
- **WHEN** the backend applies the change
- **THEN** SDL3 reports the title "two" and the host reports the change applied at once

#### Scenario: Edge case

- **GIVEN** a size change that the window manager applies later
- **WHEN** the backend applies it
- **THEN** the host reports the change as deferred and the new size arrives through a later SDL3 pixel size event

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-010 fails

### Requirement: HNH-011 Window modes and fullscreen

When the window mode changes, the Hearth native host shall map Windowed to SDL3 windowed mode, BorderlessFullscreen to SDL3 desktop fullscreen on the selected monitor, and Fullscreen to SDL3 exclusive fullscreen with the current display mode for the Current selection or the display mode matching the specified physical size, refresh rate and bit depth for a Specific selection.

Source: SDL3 release-3.4.22 `SDL_video.h` (SDL_SetWindowFullscreen, SDL_SetWindowFullscreenMode, SDL_GetCurrentDisplayMode, SDL_GetFullscreenDisplayModes); Bevy v0.20.1 `crates/bevy_winit/src/winit_windows.rs:362`, `crates/bevy_winit/src/winit_windows.rs:381`.

Serves: HRN-178, HRN-169.

#### Scenario: Acceptance

- **GIVEN** a windowed window on the primary monitor
- **WHEN** the mode becomes BorderlessFullscreen
- **THEN** SDL3 reports the window fullscreen with a null fullscreen mode, which is desktop fullscreen

#### Scenario: Edge case

- **GIVEN** a Fullscreen request with the Current selection on a monitor running 2560 by 1440 at 144 hertz
- **WHEN** the mode is applied
- **THEN** the window enters exclusive fullscreen at 2560 by 1440 and 144 hertz

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-011 fails

### Requirement: HNH-012 Cursor visibility grab and icons

When cursor options or the cursor icon of a window change, the Hearth native host shall set cursor visibility, apply grab mode Confined as SDL3 mouse grab and Locked as SDL3 relative mouse mode, set system icons through SDL3 system cursors and image icons through SDL3 color cursors with the given hotspot, and report a grab that SDL3 refuses to the window plugin.

Source: SDL3 release-3.4.22 `SDL_mouse.h` (SDL_ShowCursor, SDL_HideCursor, SDL_SetWindowMouseGrab, SDL_SetWindowRelativeMouseMode, SDL_CreateSystemCursor, SDL_CreateColorCursor, SDL_SetCursor).

Serves: HRN-164, HRN-171, HRN-183.

#### Scenario: Acceptance

- **GIVEN** a window whose grab mode becomes Locked
- **WHEN** the change is applied
- **THEN** SDL3 relative mouse mode is on for that window

#### Scenario: Edge case

- **GIVEN** a platform where SDL3 refuses relative mouse mode
- **WHEN** grab mode Locked is applied
- **THEN** the host reports the refusal so the window plugin falls back to Confined as HRN-164 states

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-012 fails

### Requirement: HNH-013 Monitor reports

When the host window backend asks for monitors, the Hearth native host shall return every SDL3 display with its name, physical size, position, refresh rate in millihertz, content scale and fullscreen video modes, flag the SDL3 primary display, and on each SDL3 display added, removed or moved event send a monitor change notice.

Source: SDL3 release-3.4.22 `SDL_video.h` (SDL_GetDisplays, SDL_GetPrimaryDisplay, SDL_GetDisplayName, SDL_GetDisplayBounds, SDL_GetCurrentDisplayMode, SDL_GetDisplayContentScale, SDL_GetFullscreenDisplayModes), `SDL_events.h` (SDL_EVENT_DISPLAY_ADDED).

Serves: HRN-169, HRN-182, HRN-163.

#### Scenario: Acceptance

- **GIVEN** two displays, the primary at 60 hertz
- **WHEN** the backend asks for monitors
- **THEN** two records are returned, exactly one flagged primary, with refresh rate 60000 millihertz for the primary

#### Scenario: Edge case

- **GIVEN** a display unplugged at run time
- **WHEN** SDL3 reports the removal
- **THEN** a monitor change notice is sent and the next report omits that display

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-013 fails

### Requirement: HNH-043 Exclusive fullscreen fallback

If a Fullscreen window mode names no monitor that SDL3 reports or a video mode that the monitor does not offer, then the Hearth native host shall put the window in SDL3 desktop fullscreen and log a warning that names the monitor or video mode selection.

Source: SDL3 release-3.4.22 `SDL_video.h` (SDL_SetWindowFullscreenMode with a null mode); Bevy v0.20.1 `crates/bevy_winit/src/winit_windows.rs:381`.

Serves: HRN-178, HRN-169.

#### Scenario: Acceptance

- **GIVEN** a Fullscreen request for a 7680 by 4320 mode that the monitor does not offer
- **WHEN** the mode is applied
- **THEN** the window enters desktop fullscreen and one warning names the video mode selection

#### Scenario: Edge case

- **GIVEN** a Fullscreen request naming a monitor index that SDL3 does not report
- **WHEN** the mode is applied
- **THEN** the window enters desktop fullscreen and the warning names the monitor selection

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-043 fails
