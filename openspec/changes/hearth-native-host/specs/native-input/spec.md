# Hearth native host input, gamepads and clipboard

## ADDED Requirements

### Requirement: HNH-014 Keyboard events

When SDL3 reports a key down or key up event, the Hearth native host shall emit one keyboard input message with the physical key code mapped from the SDL3 scancode, the logical key mapped from the SDL3 key code and text, the pressed or released state, the repeat flag and the window, mapping scancodes it does not list to an unidentified key code carrying the native scancode.

Source: SDL3 release-3.4.22 `SDL_events.h` (SDL_EVENT_KEY_DOWN, SDL_KeyboardEvent), `SDL_keyboard.h` (SDL_Scancode); Bevy v0.20.1 bevy_winit converter (HRN-180).

Serves: HRN-180, HFD-140, HFD-141, HUI-312.

#### Scenario: Acceptance

- **GIVEN** a US layout and a press of the physical A key
- **WHEN** SDL3 reports the key down
- **THEN** one KeyboardInput message carries KeyA, logical character "a", Pressed, repeat false and the window

#### Scenario: Edge case

- **GIVEN** a scancode with no Hearth key code
- **WHEN** SDL3 reports it
- **THEN** the message carries the unidentified key code with that scancode

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-014 fails

### Requirement: HNH-015 Text input and IME

When SDL3 reports text editing or text input for a window, the Hearth native host shall emit an IME preedit message with the composition text and cursor range or an IME commit message with the committed text, for that window.

Source: SDL3 release-3.4.22 `SDL_events.h` (SDL_EVENT_TEXT_EDITING, SDL_EVENT_TEXT_INPUT), `SDL_keyboard.h` (SDL_StartTextInput).

Serves: HRN-165, HUI-312.

#### Scenario: Acceptance

- **GIVEN** an IME session composing a two-character word
- **WHEN** SDL3 reports text editing then text input
- **THEN** one preedit message with the composition and one commit message with the final text are emitted in that order

#### Scenario: Edge case

- **GIVEN** a window with IME disabled
- **WHEN** keys are typed
- **THEN** no IME message is emitted

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-015 fails

### Requirement: HNH-016 Mouse events

When SDL3 reports mouse motion, button or wheel events, the Hearth native host shall emit cursor moved messages with the position in physical pixels, raw mouse motion deltas, mouse button messages for left, right, middle, back, forward and other numbered buttons, and mouse wheel messages in line units.

Source: SDL3 release-3.4.22 `SDL_events.h` (SDL_EVENT_MOUSE_MOTION, SDL_EVENT_MOUSE_BUTTON_DOWN, SDL_EVENT_MOUSE_WHEEL).

Serves: HRN-180, HFD-142, HUI-411.

#### Scenario: Acceptance

- **GIVEN** a window with display scale 2
- **WHEN** the mouse moves to logical point 10, 20
- **THEN** a CursorMoved message carries physical position 20, 40 and a raw motion message carries the SDL3 relative delta

#### Scenario: Edge case

- **GIVEN** a mouse with button number 6
- **WHEN** that button is pressed
- **THEN** a mouse button message with Other(6) is emitted

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-016 fails

### Requirement: HNH-017 Touch events

When SDL3 reports finger down, motion, up or cancel events, the Hearth native host shall emit touch input messages with phase Started, Moved, Ended or Canceled, the finger id, the position in window physical pixels and the normalized pressure as force.

Source: SDL3 release-3.4.22 `SDL_events.h` (SDL_EVENT_FINGER_DOWN, SDL_EVENT_FINGER_MOTION, SDL_EVENT_FINGER_UP, SDL_EVENT_FINGER_CANCELED, SDL_TouchFingerEvent).

Serves: HRN-180, HFD-144, HUI-412.

#### Scenario: Acceptance

- **GIVEN** a 1000 by 500 physical window and a finger down at normalized 0.5, 0.5
- **WHEN** SDL3 reports it
- **THEN** a Started touch at physical 500, 250 is emitted with the finger id

#### Scenario: Edge case

- **GIVEN** a touch canceled by the platform
- **WHEN** SDL3 reports the cancel
- **THEN** a Canceled touch is emitted and no Ended touch

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-017 fails

### Requirement: HNH-018 Keyboard focus reports

When SDL3 reports that a window gained or lost keyboard focus, the Hearth native host shall emit a window focused message with the new focus state before any later keyboard message for that window.

Source: SDL3 release-3.4.22 `SDL_events.h` (SDL_EVENT_WINDOW_FOCUS_GAINED, SDL_EVENT_WINDOW_FOCUS_LOST).

Serves: HRN-181, HFD-140.

#### Scenario: Acceptance

- **GIVEN** a focused window with W held
- **WHEN** the window loses focus
- **THEN** a WindowFocused false message is emitted, after which HRN-181 releases W

#### Scenario: Edge case

- **GIVEN** focus moving from window A to window B in one SDL3 batch
- **WHEN** the batch is pumped
- **THEN** focus lost for A and focus gained for B are both emitted in SDL3 order

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-018 fails

### Requirement: HNH-019 Gamepad events

When SDL3 reports a gamepad added, removed, button or axis event, the Hearth native host shall report to the gamepad backend, keyed by the SDL3 joystick instance id, a connection with name, vendor id and product id, a disconnection, a button value of 0 or 1, or an axis value equal to the SDL3 value divided by 32767 and clamped to the range -1 to 1.

Source: SDL3 release-3.4.22 `SDL_gamepad.h` (SDL_OpenGamepad, SDL_GetGamepadName, SDL_GetGamepadVendor, SDL_GetGamepadProduct, SDL_GAMEPAD_AXIS_MAX), `SDL_events.h` (SDL_EVENT_GAMEPAD_ADDED).

Serves: HFD-155, HFD-148, HFD-149.

#### Scenario: Acceptance

- **GIVEN** a connected pad pushing its left stick fully right
- **WHEN** SDL3 reports axis value 32767
- **THEN** the backend receives left stick x equal to 1

#### Scenario: Edge case

- **GIVEN** the stick pushed fully left
- **WHEN** SDL3 reports -32768
- **THEN** the backend receives -1 after clamping

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-019 fails

### Requirement: HNH-020 Gamepad rumble

When the gamepad backend plays a rumble effect, the Hearth native host shall call SDL3 gamepad rumble with the strong and weak motor intensities in the 0 to 65535 range and the duration in milliseconds, and report a pad for which SDL3 rumble fails as lacking force feedback.

Source: SDL3 release-3.4.22 `SDL_gamepad.h` (SDL_RumbleGamepad); Bevy v0.20.1 `crates/bevy_gilrs/src/rumble.rs:47`.

Serves: HFD-157, HFD-154.

#### Scenario: Acceptance

- **GIVEN** a pad with rumble motors and a request of strong 65535, weak 0 for 500 milliseconds
- **WHEN** the effect plays
- **THEN** SDL_RumbleGamepad is called with 65535, 0 and 500

#### Scenario: Edge case

- **GIVEN** a pad without rumble motors
- **WHEN** an effect plays
- **THEN** the host reports no force feedback and HFD-157 logs its debug message

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-020 fails

### Requirement: HNH-021 System clipboard

Where the system clipboard is enabled, when Hearth requests a clipboard read or write, the Hearth native host shall read or replace the SDL3 clipboard text as UTF-8 on the main thread and complete the read handle in the frame of the request.

Source: SDL3 release-3.4.22 `SDL_clipboard.h` (SDL_GetClipboardText, SDL_SetClipboardText); Hearth hearth-2d-ui-text design.md (clipboard bridge gap).

Serves: HUI-083, HUI-312.

#### Scenario: Acceptance

- **GIVEN** the system clipboard holding "abc"
- **WHEN** a text input pastes
- **THEN** the read handle completes in the same frame with "abc"

#### Scenario: Edge case

- **GIVEN** an empty system clipboard
- **WHEN** a paste runs
- **THEN** the read handle completes with an empty string

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth native host build that drops or alters this behaviour
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HNH-021 fails
