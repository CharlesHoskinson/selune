# Hearth keyboard, mouse, touch and gesture input (bevy_input)

## ADDED Requirements

### Requirement: HFD-140 Keyboard input to button state

When keyboard input or keyboard focus lost messages arrive, the Hearth keyboard system shall press or release the physical key code and the logical key in their button inputs for each input message, and release all keys for a focus lost message so that no key stays stuck.

#### Scenario: Acceptance

- **GIVEN** the key code KeyA pressed and then a keyboard focus lost message
- **WHEN** the keyboard system runs for each
- **THEN** KeyA is just pressed after the first run and released with no pressed keys after the second

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps keys pressed after focus is lost
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-140 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/keyboard.rs:111`, `crates/bevy_input/src/keyboard.rs:160`, `crates/bevy_input/src/keyboard.rs:170`.

Bridge ops: canvas_add_key_listener (KeyboardEvent code, key, repeat and text), canvas_remove_listener; window blur for focus lost is a bridge gap (design.md).

### Requirement: HFD-141 Key codes and logical keys

The Hearth keyboard model shall provide the physical key code set of the W3C UI Events code values with an unidentified variant carrying a native code, and the logical key set of the W3C key values with character keys, dead keys and an unidentified variant carrying a native key, mapping browser code and key strings one to one on wasm-gc.

#### Scenario: Acceptance

- **GIVEN** the browser key event with code "KeyQ" and key "a" on a French layout
- **WHEN** it is converted
- **THEN** the key code is KeyQ and the logical key is the character "a"

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that derives the key code from the key string
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-141 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/keyboard.rs:228`, `crates/bevy_input/src/keyboard.rs:275`, `crates/bevy_input/src/keyboard.rs:766`, `crates/bevy_input/src/keyboard.rs:816`.

Bridge ops: canvas_add_key_listener (KeyboardEvent code and key strings).

### Requirement: HFD-142 Mouse buttons motion and wheel

The Hearth mouse model shall provide mouse button messages for left, right, middle, back, forward and other buttons, feed them into the mouse button input, deliver raw motion deltas and wheel messages with line or pixel units, and convert scroll between lines and pixels with a default of 100 pixels per line.

#### Scenario: Acceptance

- **GIVEN** a wheel message of 2 lines and the default pixels per line
- **WHEN** the accumulated scroll is converted with to_pixels
- **THEN** the result is 200 pixels

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses 10 pixels per line by default
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-142 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/mouse.rs:46`, `crates/bevy_input/src/mouse.rs:76`, `crates/bevy_input/src/mouse.rs:111`, `crates/bevy_input/src/mouse.rs:135`, `crates/bevy_input/src/mouse.rs:165`, `crates/bevy_input/src/mouse.rs:214`.

Bridge ops: canvas_add_pointer_listener (PointerEvent button, movementX and movementY), canvas_request_pointer_lock, canvas_exit_pointer_lock, canvas_pointer_lock_active; wheel events are a bridge gap (design.md).

### Requirement: HFD-143 Accumulated mouse motion and scroll

When mouse motion or wheel messages arrive in a frame, the Hearth mouse systems shall store their summed delta in the accumulated motion and accumulated scroll resources with the unit of the last wheel message, and reset the sums to zero in a frame without messages.

#### Scenario: Acceptance

- **GIVEN** two motion messages (1, 2) and (3, 4) in one frame and none in the next
- **WHEN** the accumulation systems run in both frames
- **THEN** the accumulated motion is (4, 6) and then (0, 0)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the last frame sum when no message arrives
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-143 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/mouse.rs:264`, `crates/bevy_input/src/mouse.rs:285`, `crates/bevy_input/src/mouse.rs:330`, `crates/bevy_input/src/mouse.rs:343`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-144 Touch records

The Hearth touch model shall store per touch the id, start position and force, previous position and force, and current position and force, report the delta from the previous position and the distance from the start position, and carry in the touch input message the phase, position, optional calibrated or normalized force, id and window.

#### Scenario: Acceptance

- **GIVEN** a touch started at (0, 0) and moved to (3, 4) then (6, 8)
- **WHEN** delta and distance are read
- **THEN** the delta is (3, 4) and the distance is (6, 8)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that computes the delta from the start position
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-144 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/touch.rs:53`, `crates/bevy_input/src/touch.rs:81`, `crates/bevy_input/src/touch.rs:131`, `crates/bevy_input/src/touch.rs:153`, `crates/bevy_input/src/touch.rs:172`, `crates/bevy_input/src/touch.rs:177`.

Bridge ops: canvas_add_pointer_listener (PointerEvent pointerType touch, pointerId, pressure).

### Requirement: HFD-145 Touches resource state

When touch input messages arrive, the Hearth touches resource shall track pressed touches by id, record just pressed for started touches, update moved touches, move ended touches to just released and canceled touches to just canceled, clear the just states at the next frame, and offer queries, iterators, release, release all, clear and reset all.

#### Scenario: Acceptance

- **GIVEN** a touch with id 4 started in frame 1 and ended in frame 2
- **WHEN** the touch system runs in both frames
- **THEN** frame 1 shows id 4 just pressed, frame 2 shows it just released and not pressed, and first_pressed_position is none after frame 2

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves ended touches in the pressed set
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-145 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/touch.rs:249`, `crates/bevy_input/src/touch.rs:262`, `crates/bevy_input/src/touch.rs:267`, `crates/bevy_input/src/touch.rs:272`, `crates/bevy_input/src/touch.rs:277`, `crates/bevy_input/src/touch.rs:284`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-146 Gesture messages

The Hearth input model shall define pinch, rotation, double tap and pan gesture messages with their scalar or vector deltas, emitted for host gesture reports and never synthesized from touches.

#### Scenario: Acceptance

- **GIVEN** a host pinch gesture of 0.1
- **WHEN** the gesture is forwarded
- **THEN** one pinch message with value 0.1 is read

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that emits a pinch message for every touch move
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-146 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/gestures.rs:33`, `crates/bevy_input/src/gestures.rs:55`, `crates/bevy_input/src/gestures.rs:74`, `crates/bevy_input/src/gestures.rs:92`.

Bridge ops: none in ABI v3: gesture events are a bridge gap (design.md); wasm-gc emits no gesture messages, as Bevy on the web.
