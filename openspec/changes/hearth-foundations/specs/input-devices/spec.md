# Hearth keyboard, mouse, touch and gesture input (bevy_input)

## ADDED Requirements

### Requirement: HFD-140 Keyboard input to button state

When the keyboard system runs, the Hearth keyboard system shall clear the just states of the key code and logical key button inputs, press or release the physical key code and the logical key for each keyboard input message in order, and release all pressed physical key codes after any keyboard focus lost message, leaving the logical key button input unchanged.

#### Scenario: Acceptance

- **GIVEN** the key code KeyA with logical key a pressed in one frame and a keyboard focus lost message in the next
- **WHEN** the keyboard system runs in each frame
- **THEN** KeyA is just pressed after the first run, and after the second run KeyA is just released with no pressed key codes while the logical key a is still pressed

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps key codes pressed after focus is lost
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-140 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/keyboard.rs:111`, `crates/bevy_input/src/keyboard.rs:160`, `crates/bevy_input/src/keyboard.rs:170`, `crates/bevy_input/src/keyboard.rs:177`, `crates/bevy_input/src/keyboard.rs:187`, `crates/bevy_input/src/keyboard.rs:200`.

Bridge ops: canvas_add_key_listener (KeyboardEvent code, key, repeat and text), canvas_remove_listener; window blur for focus lost is a bridge gap (design.md).

### Requirement: HFD-141 Key codes and logical keys

The Hearth keyboard model shall provide the physical key code set following the W3C UI Events code values, with MetaLeft and MetaRight named SuperLeft and SuperRight and an unidentified variant carrying a native code, and the logical key set of the W3C key values with character keys, dead keys carrying an optional character and an unidentified variant carrying a native key, and convert a host key event that the host layer has already parsed into a keyboard input message by mapping its physical key and logical key to the variants of the same name, an unidentified host key to an unidentified variant with the converted native code, any other unmapped host key code to an unidentified key code with an unidentified native code, any other unmapped host logical key to an unidentified key with an unidentified native key, and copying its state, text and repeat flag.

#### Scenario: Acceptance

- **GIVEN** a parsed host key event with physical key KeyQ, logical key the character "a", state pressed and repeat false
- **WHEN** it is converted
- **THEN** the key code is KeyQ and the logical key is the character "a"

#### Scenario: Unidentified physical key

- **GIVEN** a parsed host key event whose physical key is unidentified with the Windows native code 91
- **WHEN** it is converted
- **THEN** the key code is Unidentified carrying the Windows native code 91

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that derives the key code from the key string
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-141 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/keyboard.rs:228`, `crates/bevy_input/src/keyboard.rs:275`, `crates/bevy_input/src/keyboard.rs:766`, `crates/bevy_input/src/keyboard.rs:816`, `crates/bevy_winit/src/converters.rs:18`, `crates/bevy_winit/src/converters.rs:101`, `crates/bevy_winit/src/converters.rs:307`.

Deviation from Bevy v0.20.1: an unmapped host logical key becomes an unidentified key, because Bevy ends its logical key conversion with a todo!() arm that terminates the process, citing crates/bevy_winit/src/converters.rs:634.

Bridge ops: canvas_add_key_listener (KeyboardEvent code and key strings).

### Requirement: HFD-142 Mouse buttons motion and wheel

The Hearth mouse model shall provide mouse button messages for left, right, middle, back, forward and other numbered buttons and feed them into the mouse button input after clearing its just states each run, deliver raw motion deltas and wheel messages in line or pixel units, and convert accumulated scroll between lines and pixels by the pixels per line resource with a default of 100, leaving a value already in the target unit unchanged.

#### Scenario: Acceptance

- **GIVEN** an accumulated scroll of 2 lines and the default pixels per line
- **WHEN** it is converted with to_pixels and the result is converted with to_pixels again
- **THEN** both results are 200 pixels

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that uses 10 pixels per line by default
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-142 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/mouse.rs:46`, `crates/bevy_input/src/mouse.rs:76`, `crates/bevy_input/src/mouse.rs:111`, `crates/bevy_input/src/mouse.rs:135`, `crates/bevy_input/src/mouse.rs:167`, `crates/bevy_input/src/mouse.rs:214`, `crates/bevy_input/src/mouse.rs:235`, `crates/bevy_input/src/mouse.rs:305`, `crates/bevy_input/src/mouse.rs:316`.

Bridge ops: canvas_add_pointer_listener (PointerEvent button, movementX and movementY), canvas_request_pointer_lock, canvas_exit_pointer_lock, canvas_pointer_lock_active; wheel events are a bridge gap (design.md).

### Requirement: HFD-143 Accumulated mouse motion and scroll

When the mouse accumulation systems run, the Hearth mouse systems shall set the accumulated motion to the sum of the motion deltas read in that run and the accumulated scroll to the sum of the wheel deltas read in that run with the unit of the last wheel message, giving a zero delta and the line unit in a run without messages.

#### Scenario: Acceptance

- **GIVEN** two motion messages (1, 2) and (3, 4) in one frame and none in the next
- **WHEN** the accumulation systems run in both frames
- **THEN** the accumulated motion is (4, 6) and then (0, 0)

#### Scenario: Scroll unit

- **GIVEN** a pixel wheel message (0, 5) in one frame and none in the next
- **WHEN** the accumulation systems run in both frames
- **THEN** the accumulated scroll is (0, 5) in pixels and then (0, 0) in lines

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that keeps the last frame sum when no message arrives
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-143 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/mouse.rs:264`, `crates/bevy_input/src/mouse.rs:285`, `crates/bevy_input/src/mouse.rs:294`, `crates/bevy_input/src/mouse.rs:330`, `crates/bevy_input/src/mouse.rs:343`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-144 Touch records

The Hearth touch model shall store per touch the id, start position and force, previous position and force, and current position and force, all set from the starting message, report the delta from the previous position and the distance from the start position, copy the current position and force to the previous ones once per frame that has touch messages, and carry in the touch input message the phase, position, optional calibrated or normalized force, id and window.

#### Scenario: Acceptance

- **GIVEN** a touch started at (0, 0) in frame 1, moved to (3, 4) in frame 2 and moved to (6, 8) in frame 3
- **WHEN** delta and distance are read after frame 3
- **THEN** the delta is (3, 4) and the distance is (6, 8)

#### Scenario: Moves in one frame

- **GIVEN** a touch started at (0, 0) in frame 1 and moved to (3, 4) and then (6, 8) in frame 2
- **WHEN** delta is read after frame 2
- **THEN** the delta is (6, 8)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that computes the delta from the start position
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-144 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/touch.rs:53`, `crates/bevy_input/src/touch.rs:81`, `crates/bevy_input/src/touch.rs:131`, `crates/bevy_input/src/touch.rs:153`, `crates/bevy_input/src/touch.rs:172`, `crates/bevy_input/src/touch.rs:177`, `crates/bevy_input/src/touch.rs:224`, `crates/bevy_input/src/touch.rs:449`.

Bridge ops: canvas_add_pointer_listener (PointerEvent pointerType touch, pointerId, pressure).

### Requirement: HFD-145 Touches resource state

When the touch system runs, the Hearth touches resource shall clear its just states, then per touch message add a started touch to pressed and just pressed, update a moved touch only if pressed, and move an ended or canceled touch to just released or just canceled, built from the message for an unpressed id, and offer per id queries, iterators, release, release all, clear, reset all and a first pressed position falling back to just pressed touches.

#### Scenario: Acceptance

- **GIVEN** a touch with id 4 started in frame 1 and ended in frame 2
- **WHEN** the touch system runs in both frames
- **THEN** frame 1 shows id 4 just pressed, frame 2 shows it just released and not pressed, and first_pressed_position is none after frame 2

#### Scenario: Start and end in one frame

- **GIVEN** a touch with id 5 started at (1, 1) and ended in the same frame
- **WHEN** the touch system runs
- **THEN** id 5 is just pressed and just released but not pressed, and first_pressed_position is (1, 1)

#### Scenario: Negative control

- **GIVEN** a fault-injected Hearth build that leaves ended touches in the pressed set
- **WHEN** the acceptance scenario runs against it
- **THEN** the requirement check for HFD-145 fails

Source: Bevy v0.20.1 `crates/bevy_input/src/touch.rs:249`, `crates/bevy_input/src/touch.rs:262`, `crates/bevy_input/src/touch.rs:267`, `crates/bevy_input/src/touch.rs:272`, `crates/bevy_input/src/touch.rs:277`, `crates/bevy_input/src/touch.rs:284`, `crates/bevy_input/src/touch.rs:355`, `crates/bevy_input/src/touch.rs:368`, `crates/bevy_input/src/touch.rs:377`, `crates/bevy_input/src/touch.rs:386`, `crates/bevy_input/src/touch.rs:435`.

Bridge ops: none (host-free behaviour, native and wasm-gc).

### Requirement: HFD-146 Gesture messages

The Hearth input model shall define pinch and rotation gesture messages carrying a scalar delta, a double tap gesture message with no data and a pan gesture message carrying a vector delta, emitted only for host gesture reports and never synthesized from touches.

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
