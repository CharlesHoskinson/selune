# Hearth native host lifecycle and main-thread event loop

## ADDED Requirements

### Requirement: HNH-001 Host start and shutdown

When a Hearth app starts on the native target, the Hearth native host shall initialise the SDL3 video, events and gamepad subsystems on the process main thread before any window or GPU call, and on app exit release every window, surface, device and gamepad handle it created and shut SDL3 down once.

Source: SDL3 release-3.4.22 `SDL_init.h` (SDL_Init, SDL_Quit); Bevy v0.20.1 `crates/bevy_winit/src/state.rs:1031`.

Serves: HRN-174, HRN-177, HFD-155.

#### Scenario: Acceptance

- **GIVEN** a native app with one primary window and one connected gamepad
- **WHEN** the app runs three updates and sends AppExit Success
- **THEN** SDL3 was initialised once on the main thread before the window was created, and at exit the window, surface, device and gamepad handles were released before the single SDL3 shutdown

#### Scenario: Edge case

- **GIVEN** a native app whose window creation fails after SDL3 initialised
- **WHEN** the app exits with an error
- **THEN** SDL3 is still shut down exactly once and no handle is released twice

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-001 fails

### Requirement: HNH-002 Main thread confinement

While a native Hearth app runs, the Hearth native host shall make every SDL3 video, window, event, cursor and clipboard call on the thread that initialised SDL3.

Source: SDL3 release-3.4.22 `SDL_init.h` (SDL_IsMainThread, SDL_RunOnMainThread); Bevy v0.20.1 `crates/bevy_winit/src/state.rs:760`.

Serves: HRN-174, HRN-177, HRN-178, HRN-182.

#### Scenario: Acceptance

- **GIVEN** a native app with pipelined rendering on a separate render thread
- **WHEN** the render thread needs a window resize applied
- **THEN** the SDL3 window call runs on the main thread, and a probe hook calling SDL_IsMainThread inside every host SDL3 wrapper records true for each call

#### Scenario: Edge case

- **GIVEN** a task pool thread that asks the host for the clipboard text
- **WHEN** the request is made
- **THEN** the host forwards it to the main thread and the task thread makes no SDL3 call itself

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-002 fails

### Requirement: HNH-003 Event pump order

When the host event loop wakes, the Hearth native host shall drain the SDL3 event queue and pass each event, translated to Hearth window, input, monitor and lifecycle messages, to the host window backend in the order SDL3 reported it before the backend makes its update decision.

Source: SDL3 release-3.4.22 `SDL_events.h` (SDL_PollEvent); Bevy v0.20.1 `crates/bevy_winit/src/state.rs:760`, `crates/bevy_winit/src/state.rs:767`.

Serves: HRN-174, HRN-175, HRN-165.

#### Scenario: Acceptance

- **GIVEN** an SDL3 queue holding a key down, a mouse motion and a window resize in that order
- **WHEN** the loop wakes
- **THEN** the backend receives KeyboardInput, CursorMoved and WindowResized in that order and then evaluates the update decision once

#### Scenario: Edge case

- **GIVEN** an empty SDL3 queue after a timer wake
- **WHEN** the loop wakes
- **THEN** no message is sent and the update decision still runs once

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-003 fails

### Requirement: HNH-004 Reactive wait

While the host window backend is in a reactive update mode, the Hearth native host shall block in SDL3 event waiting for at most the remaining wait duration and return as soon as any SDL3 event or a Hearth user wake-up event arrives.

Source: SDL3 release-3.4.22 `SDL_events.h` (SDL_WaitEventTimeout, SDL_PushEvent); Bevy v0.20.1 `crates/bevy_winit/src/state.rs:545`, `crates/bevy_winit/src/winit_config.rs:127`.

Serves: HRN-175, HRN-176.

#### Scenario: Acceptance

- **GIVEN** a reactive mode with a 5 second wait and no input
- **WHEN** the loop waits
- **THEN** the wait returns after 5 seconds, measured on the monotonic clock with no earlier return

#### Scenario: Edge case

- **GIVEN** the same mode with a Hearth user wake-up pushed from another thread after 100 milliseconds
- **WHEN** the loop waits
- **THEN** the wait returns before the 5 second wait ends

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-004 fails

### Requirement: HNH-005 Quit and close requests

When SDL3 reports a quit request or a window close request, the Hearth native host shall send a WindowCloseRequested message for each affected window and leave the closing of windows and the app exit to the window plugin systems.

Source: SDL3 release-3.4.22 `SDL_events.h` (SDL_EVENT_QUIT, SDL_EVENT_WINDOW_CLOSE_REQUESTED); Hearth HRN-168.

Serves: HRN-165, HRN-167, HRN-168, HRN-172.

#### Scenario: Acceptance

- **GIVEN** two open windows and an SDL3 quit event
- **WHEN** the event is pumped
- **THEN** one WindowCloseRequested message per window is sent and neither window is destroyed by the host

#### Scenario: Edge case

- **GIVEN** a window whose close_when_requested setting is false
- **WHEN** its SDL3 close request is pumped
- **THEN** the window stays open

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-005 fails

### Requirement: HNH-006 App lifecycle events

When SDL3 reports that the app will enter or has entered the background, or will enter or has entered the foreground, the Hearth native host shall send the matching app lifecycle message WillSuspend, Suspended, WillResume or Running in the order SDL3 reported the events.

Source: SDL3 release-3.4.22 `SDL_events.h` (SDL_EVENT_WILL_ENTER_BACKGROUND, SDL_EVENT_DID_ENTER_BACKGROUND, SDL_EVENT_WILL_ENTER_FOREGROUND, SDL_EVENT_DID_ENTER_FOREGROUND); Bevy v0.20.1 `crates/bevy_winit/src/state.rs:166`.

Serves: HRN-166, HRN-175.

#### Scenario: Acceptance

- **GIVEN** a running app
- **WHEN** SDL3 reports will-enter-background then did-enter-background
- **THEN** the app lifecycle messages are WillSuspend then Suspended

#### Scenario: Edge case

- **GIVEN** a desktop platform where SDL3 never reports background events
- **WHEN** the app runs
- **THEN** the lifecycle stays Running

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-006 fails
